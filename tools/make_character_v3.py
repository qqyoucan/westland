#!/usr/bin/env python3
"""Character V3 adult male sample from MakeHuman/MPFB CC0 data (no Blender).

Pipeline (pure Python/numpy equivalent): parse hm08 base.obj body group,
apply asian-male-young 0.5 + caucasian-male-young 0.5 targets, map
default_weights.mhw (CC0) onto the existing game skeleton (bone names /
rest positions / IBM identical to Body_male.glb), retarget the MH rest
pose (arms angled down-forward, wide stance) into the game rest pose
(arms hanging, palms to thighs) with per-bone frame transforms blended
by skin weights, QEM-simplify, then extrude light wasteland equipment
(cloth, chest/shoulder/vambrace/shin plates, boots, belt, hair, helmet)
from body regions with real thickness. Output Body_v3male.glb +
procedural skin PBR (assets/pbr/skin/skin_v3male_*.png, 1024).
Sources are CC0 (file headers in /tmp/mh); no third-party non-CC0 data.
"""
import json, math, os, struct, sys, heapq
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from make_bodies import JOINTS, PARENT, BODIES, joints as body_joints
JI = {n: i for i, n in enumerate(JOINTS)}
MH = os.environ.get("MH_DIR", "/tmp/mh")
OUT = os.path.join(HERE, "..", "assets", "models", "Body_v3male.glb")
SKIN = (0.66, 0.47, 0.35)

# ---------- parse MH ----------
def parse_obj():
    V, VT, groups, cur = [], [], {}, None
    for line in open(os.path.join(MH, "base.obj")):
        p = line.split()
        if not p: continue
        if p[0] == "v": V.append(list(map(float, p[1:4])))
        elif p[0] == "vt": VT.append(list(map(float, p[1:3])))
        elif p[0] == "g": cur = p[1]; groups.setdefault(cur, [])
        elif p[0] == "f" and cur:
            groups[cur].append([tuple(map(int, c.split("/"))) for c in p[1:]])
    return np.array(V), np.array(VT), groups

V, VT, groups = parse_obj()
for tname in ("asian-male-young", "caucasian-male-young"):
    for line in open(os.path.join(MH, tname + ".target")):
        p = line.split()
        if len(p) == 4 and p[0].isdigit():
            V[int(p[0])] += 0.5 * np.array(list(map(float, p[1:])))
# MH units dm, origin near pelvis, +z front, ground y=-8.183 -> metres, ground 0
V = np.stack([V[:, 0] / 10, (V[:, 1] + 8.183) / 10, V[:, 2] / 10], 1)

def joint_pos(name):
    vs = sorted({c[0] - 1 for f in groups[name] for c in f})
    return V[vs].mean(0)

body_faces = groups["body"]
# triangulate quads, keep per-corner uv index
tris, tri_uv = [], []
for f in body_faces:
    vs = [c[0] - 1 for c in f]; us = [c[1] - 1 for c in f]
    for k in range(1, len(vs) - 1):
        tris.append([vs[0], vs[k], vs[k + 1]])
        tri_uv.append([us[0], us[k], us[k + 1]])
tris = np.array(tris); tri_uv = np.array(tri_uv)
used = np.unique(tris)
remap = {int(v): i for i, v in enumerate(used)}
P = V[used]                                   # MH-space positions (m)
UVv = np.zeros((len(used), 2))
for t, tu in zip(tris, tri_uv):
    for c in range(3):
        UVv[remap[int(t[c])]] = VT[tu[c]]
F = np.vectorize(remap.get)(tris)
print("body verts", len(P), "tris", len(F), "height", P[:, 1].max())

# ---------- weights: MH bone -> game bone ----------
def map_bone(b):
    side = ""
    if b.endswith(".L"): side, b = "1", b[:-2]      # MH .L at +x == game side 1
    elif b.endswith(".R"): side, b = "-1", b[:-2]
    simple = {"root": "root", "pelvis": "pelvis", "breast": "chest",
              "clavicle": "chest", "shoulder01": "upper_arm",
              "upperarm01": "upper_arm", "upperarm02": "upper_arm",
              "lowerarm01": "lower_arm", "lowerarm02": "lower_arm",
              "wrist": "hand", "upperleg01": "thigh", "upperleg02": "thigh",
              "lowerleg01": "shin", "lowerleg02": "shin",
              "foot": "foot", "head": "head", "jaw": "head",
              "neck01": "head", "neck02": "head", "neck03": "head",
              "spine05": "pelvis", "spine04": "spine", "spine03": "spine",
              "spine02": "chest", "spine01": "chest",
              "special04": "head", "eye": "head"}
    if b in simple:
        r = simple[b]
        return r + side if r in ("upper_arm", "lower_arm", "hand",
                                  "thigh", "shin", "foot") else r
    if b.startswith(("levator", "oculi", "orbicularis", "oris", "risorius",
                     "special05", "tongue")): return "head"
    if b.startswith("metacarpal"):
        return ("thumb1" if b == "metacarpal1" else "hand") + side
    if b.startswith("toe"): return "foot" + side
    if b.startswith("finger"):
        n, seg = int(b[6]), int(b[8])
        if n == 1: return ("thumb1" if seg == 1 else "thumb2") + side
        return ["index", "middle", "ring", "pinky"][n - 2] + str(seg) + side
    raise KeyError(b)

W = np.zeros((len(P), len(JOINTS)))
eye_w = np.zeros(len(P)); tongue_w = np.zeros(len(P))
weights = json.load(open(os.path.join(MH, "default_weights.mhw")))["weights"]
for b, lst in weights.items():
    j = JI[map_bone(b)]
    for vi, w in lst:
        if vi in remap:
            W[remap[vi], j] += w
            if b.startswith("eye."): eye_w[remap[vi]] += w
            if b.startswith("tongue"): tongue_w[remap[vi]] += w
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)
# top-4
idx4 = np.argsort(-W, 1)[:, :4]
w4 = np.take_along_axis(W, idx4, 1); w4 /= w4.sum(1, keepdims=True)
W4 = np.zeros_like(W)
np.put_along_axis(W4, idx4, w4, 1)

# ---------- retarget transforms per game bone ----------
TJ = {k: np.array(v, float) for k, v in body_joints(BODIES["male"]).items()}
def nrm(a): return a / max(np.linalg.norm(a), 1e-9)
def frame(d, axis2):
    a1 = nrm(d); a2 = nrm(axis2 - a1 * (axis2 @ a1)); a3 = np.cross(a1, a2)
    return np.stack([a1, a2, a3], 1)          # columns

# MH pivots (m, ground 0)
MP = {"pelvis": joint_pos("joint-pelvis"), "spine": joint_pos("joint-spine-3"),
      "chest": joint_pos("joint-spine-1"), "head": joint_pos("joint-neck"),
      "root": np.array([0, 0.9, 0.0])}
# bind-pose target pivots (torso slightly offset from skinning joints to
# keep vertical stretch ~1.0; limbs/fingers exact for IK + grip)
TP = {"pelvis": np.array([0, .905, 0.]), "spine": np.array([0, 1.035, 0.]),
      "chest": np.array([0, 1.285, 0.]), "head": np.array([0, 1.455, 0.]),
      "root": np.array([0, 0.9, 0.])}
for mh_side, g_side in (("l", "1"), ("r", "-1")):
    MP["upper_arm" + g_side] = joint_pos(f"joint-{mh_side}-shoulder")
    MP["lower_arm" + g_side] = joint_pos(f"joint-{mh_side}-elbow")
    MP["hand" + g_side] = joint_pos(f"joint-{mh_side}-hand")
    MP["thigh" + g_side] = joint_pos(f"joint-{mh_side}-upper-leg")
    MP["shin" + g_side] = joint_pos(f"joint-{mh_side}-knee")
    MP["foot" + g_side] = joint_pos(f"joint-{mh_side}-ankle")
    for n, fname in ((2, "index"), (3, "middle"), (4, "ring"), (5, "pinky")):
        for seg in (1, 2, 3):
            MP[f"{fname}{seg}{g_side}"] = joint_pos(f"joint-{mh_side}-finger-{n}-{seg}")
    MP["thumb1" + g_side] = joint_pos(f"joint-{mh_side}-finger-1-1")
    MP["thumb2" + g_side] = joint_pos(f"joint-{mh_side}-finger-1-2")
for k in MP:
    if k not in TP: TP[k] = TJ[k]

# (mh_dir, mh_axis2, tgt_dir, tgt_axis2, len_scale or None=auto, width)
SPEC = {}
def torso(bone, child, width):
    SPEC[bone] = (MP[child] - MP[bone], np.array([0, 0, 1.]),
                  TP[child] - TP[bone], np.array([0, 0, 1.]), 1.03, width)
torso("pelvis", "spine", 1.05); torso("spine", "chest", 1.05)
torso("chest", "head", 1.07)
SPEC["head"] = (np.array([0, 1, 0.]), np.array([0, 0, 1.]),
                np.array([0, 1, 0.]), np.array([0, 0, 1.]), 1.10, 1.04)
SPEC["root"] = SPEC["pelvis"]
for s in ("1", "-1"):
    sg = 1.0 if s == "1" else -1.0
    sh, el, wr = MP["upper_arm" + s], MP["lower_arm" + s], MP["hand" + s]
    d1, d2 = el - sh, wr - el
    back_mh = -(d2 - nrm(d1) * (d2 @ nrm(d1)))          # elbow point dir
    mid = MP["middle1" + s]; idxb = MP["index1" + s]; pkb = MP["pinky1" + s]
    fdir, spread = mid - wr, idxb - pkb
    palm_mh = np.cross(nrm(fdir), nrm(spread - nrm(fdir) * (spread @ nrm(fdir))))
    thumb_off = MP["thumb1" + s] - wr
    print("side", s, "palm_mh", palm_mh.round(2), "thumb·palm", round(float(thumb_off @ palm_mh), 3))
    SPEC["upper_arm" + s] = (d1, back_mh, TJ["lower_arm" + s] - TJ["upper_arm" + s],
                             np.array([0, 0, -1.]), None, 1.10)
    SPEC["lower_arm" + s] = (d2, palm_mh, TJ["hand" + s] - TJ["lower_arm" + s],
                             np.array([-sg, 0, 0.]), None, 1.08)
    SPEC["hand" + s] = (fdir, spread, np.array([0, -1, 0.]), np.array([0, 0, 1.]),
                        np.linalg.norm(TJ["middle1" + s] - TJ["hand" + s]) / np.linalg.norm(fdir), 0.95)
    for fname in ("index", "middle", "ring", "pinky"):
        for seg in (1, 2, 3):
            b = f"{fname}{seg}{s}"
            if seg < 3:
                SPEC[b] = (MP[f"{fname}{seg+1}{s}"] - MP[b], spread,
                           TJ[f"{fname}{seg+1}{s}"] - TJ[b], np.array([0, 0, 1.]), None, 0.95)
            else:
                SPEC[b] = (fdir, spread, np.array([0, -1, 0.]), np.array([0, 0, 1.]), 0.85, 0.95)
    SPEC["thumb1" + s] = (MP["thumb2" + s] - MP["thumb1" + s], spread,
                          TJ["thumb2" + s] - TJ["thumb1" + s], np.array([0, 0, 1.]), None, 0.95)
    SPEC["thumb2" + s] = (fdir, spread,
                          TJ["thumb2" + s] - TJ["thumb1" + s] + np.array([0, -0.045, 0.012]),
                          np.array([0, 0, 1.]), 0.60, 0.98)
    hip, knee, ank = MP["thigh" + s], MP["shin" + s], MP["foot" + s]
    SPEC["thigh" + s] = (knee - hip, np.array([0, 0, 1.]),
                         TJ["shin" + s] - TJ["thigh" + s], np.array([0, 0, 1.]), None, 1.04)
    SPEC["shin" + s] = (ank - knee, np.array([0, 0, 1.]),
                        TJ["foot" + s] - TJ["shin" + s], np.array([0, 0, 1.]), None, 1.03)
    toe = joint_pos(f"joint-{'l' if s=='1' else 'r'}-foot-2")
    SPEC["foot" + s] = (toe - ank, np.array([0, 1, 0.]),
                        np.array([0, -0.06, 0.19]), np.array([0, 1, 0.]), None, 1.0)

TRANS = {}
for bone, (dm, a2m, dt, a2t, r, width) in SPEC.items():
    if r is None: r = np.linalg.norm(dt) / np.linalg.norm(dm)
    R = frame(dt, a2t) @ frame(dm, a2m).T
    d = nrm(dm)
    S = width * np.eye(3) + (r - width) * np.outer(d, d)
    TRANS[bone] = (R @ S, MP[bone], TP[bone])
    print(bone, "len_scale", round(float(r), 3), "width", width)

Q = np.zeros_like(P)
for bone, (A, pm, pt) in TRANS.items():
    w = W4[:, JI[bone]][:, None]
    if w.max() > 0:
        Q += w * ((P - pm) @ A.T + pt)
print("retarget bbox min", Q.min(0).round(3), "max", Q.max(0).round(3))

# ---------- vertex colours (skin / lips / eyes / brows) ----------
COL = np.tile(np.array(SKIN), (len(P), 1))
mouth = joint_pos("joint-mouth")
d_mouth = np.linalg.norm((P - mouth) * [1.6, 2.2, 1.0], axis=1)
lip = np.clip(1 - d_mouth / 0.055, 0, 1) * (P[:, 2] > 0.05)
COL = COL * (1 - lip[:, None]) + np.array([0.42, 0.20, 0.17]) * lip[:, None]
for s in ("l", "r"):
    eye = joint_pos(f"joint-{s}-eye")
    d = np.linalg.norm(P - eye, axis=1)
    ball = (eye_w > 0.08) & (P[:, 2] > eye[2] - 0.01)
    COL[ball] = [0.85, 0.83, 0.80]
    iris = ball & (np.linalg.norm(P - (eye + [0, 0, 0.018]), axis=1) < 0.0095)
    COL[iris] = [0.16, 0.10, 0.06]
    brow = (np.abs(P[:, 0] - eye[0]) < 0.028) & (P[:, 1] > eye[1] + 0.016) & \
           (P[:, 1] < eye[1] + 0.030) & (P[:, 2] > 0.10)
    COL[brow] = COL[brow] * 0.35 + np.array([0.08, 0.06, 0.05]) * 0.65
COL *= (0.96 + 0.07 * np.sin(P[:, 1] * 40 + P[:, 0] * 25))[:, None]  # subtle variation

# drop tongue-dominant faces (mouth interior)
keep = tongue_w[F].max(1) < 0.5
F = F[keep]
eye_face = eye_w[F].min(1) > 0.25

# ---------- QEM simplification ----------
def simplify(P, F, attrs, target_verts, importance):
    n = len(P)
    quad = np.zeros((n, 4, 4))
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    nrm_f = np.cross(b - a, c - a)
    area = np.linalg.norm(nrm_f, axis=1)
    ok = area > 1e-12
    nn = np.zeros_like(nrm_f); nn[ok] = nrm_f[ok] / area[ok, None]
    d = -np.einsum('ij,ij->i', nn, a)
    pl = np.concatenate([nn, d[:, None]], 1)
    Kp = pl[:, :, None] * pl[:, None, :] * area[:, None, None]
    for k in range(3):
        np.add.at(quad, F[:, k], Kp)
    alive = np.ones(n, bool)
    faces = [list(f) for f in F]
    vfaces = [set() for _ in range(n)]
    for fi, f in enumerate(faces):
        for v in f: vfaces[v].add(fi)
    pos = P.copy(); att = {k: v.copy() for k, v in attrs.items()}
    imp = importance.copy()
    ver = np.zeros(n, int)
    def edge_cost(u, v):
        Qm = quad[u] + quad[v]
        A = Qm[:3, :3].copy(); A[2] += [0, 0, 1e-9]
        try:
            x = np.linalg.solve(A + np.eye(3) * 1e-9, -Qm[:3, 3])
        except np.linalg.LinAlgError:
            x = (pos[u] + pos[v]) / 2
        # clamp to segment
        ab = pos[v] - pos[u]; L2 = ab @ ab
        t = 0.5 if L2 < 1e-14 else float(np.clip((x - pos[u]) @ ab / L2, 0, 1))
        x = pos[u] + ab * t
        xh = np.append(x, 1)
        cost = float(xh @ Qm @ xh) * (1 + 14 * max(imp[u], imp[v]))
        return cost, x, t
    heap = []
    def push(u, v):
        if u == v or not (alive[u] and alive[v]): return
        cost, x, t = edge_cost(u, v)
        heapq.heappush(heap, (cost, u, v, ver[u], ver[v], x, t))
    edges = set()
    for f in faces:
        for i in range(3):
            u, v = f[i], f[(i + 1) % 3]
            edges.add((min(u, v), max(u, v)))
    for u, v in edges: push(u, v)
    nverts = n
    while nverts > target_verts and heap:
        cost, u, v, vu, vv, x, t = heapq.heappop(heap)
        if not (alive[u] and alive[v]) or ver[u] != vu or ver[v] != vv: continue
        # fold-over guard: reject if any adjacent face flips badly
        bad = False
        for fi in vfaces[u] | vfaces[v]:
            f = faces[fi]
            if f is None or u not in f or v not in f and False: pass
            if f is None: continue
            if u in f and v in f: continue
            pts = [x if w in (u, v) else pos[w] for w in f]
            old = [pos[w] for w in f]
            n_old = np.cross(old[1] - old[0], old[2] - old[0])
            n_new = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if np.linalg.norm(n_new) < 1e-10 or n_old @ n_new < 0:
                bad = True; break
        if bad: continue
        # collapse v into u
        pos[u] = x
        for k in att: att[k][u] = att[k][u] * (1 - t) + att[k][v] * t
        imp[u] = max(imp[u], imp[v])
        quad[u] += quad[v]
        alive[v] = False; nverts -= 1; ver[u] += 1
        for fi in list(vfaces[v]):
            f = faces[fi]
            if f is None: continue
            if u in f:
                faces[fi] = None
                for w in f: vfaces[w].discard(fi)
            else:
                faces[fi] = [u if w == v else w for w in f]
                vfaces[u].add(fi)
        vfaces[v] = set()
        nbrs = set()
        for fi in vfaces[u]:
            if faces[fi]:
                for w in faces[fi]:
                    if w != u: nbrs.add(w)
        for w in nbrs: push(u, w)
    out_faces = [f for f in faces if f]
    used_v = sorted({v for f in out_faces for v in f})
    rm = {v: i for i, v in enumerate(used_v)}
    return (pos[used_v], np.array([[rm[v] for v in f] for f in out_faces]),
            {k: v[used_v] for k, v in att.items()})

importance = np.clip(W4[:, JI["head"]] * 1.2 +
                     sum(W4[:, JI[b]] for b in JOINTS if any(
                         b.startswith(x) for x in ("hand", "index", "middle", "ring", "pinky", "thumb"))), 0, 1)
attrs = {"uv": UVv, "col": COL, "w": W4, "eye": eye_w[:, None]}
SP, SF, SA = simplify(Q, F, attrs, 2400, importance)
print("simplified verts", len(SP), "tris", len(SF))
SW = SA["w"]; SW = SW / np.maximum(SW.sum(1, keepdims=True), 1e-9)
sidx = np.argsort(-SW, 1)[:, :4]
sw4 = np.take_along_axis(SW, sidx, 1); sw4 /= sw4.sum(1, keepdims=True)
dom = np.array([JOINTS[i] for i in np.argmax(SW, 1)])

def vnormals(P, F):
    n = np.zeros_like(P)
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    for k in range(3): np.add.at(n, F[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
SN = vnormals(SP, SF)
face_dom = dom[SF[:, 0]]
face_c = SP[SF].mean(1)
face_n = SN[SF].mean(1); face_n /= np.maximum(np.linalg.norm(face_n, axis=1, keepdims=True), 1e-12)

# ---------- equipment extrusion from body regions ----------
def shell(mask, offset, uv_scale=3.0, col=None, wrinkle=0.0, clamp_y=None, ratio=0.5):
    """Solidified shell over selected faces: outer+inner+rim, weights copied."""
    sel = np.where(mask)[0]
    if len(sel) == 0: return None
    faces = SF[sel]
    vs = np.unique(faces); rm = {int(v): i for i, v in enumerate(vs)}
    lf = np.vectorize(rm.get)(faces)
    base = SP[vs]; nrm_v = SN[vs]
    off = np.full(len(vs), offset)
    if wrinkle:
        off = off + wrinkle * np.sin(base[:, 1] * 55 + np.arctan2(base[:, 2], base[:, 0]) * 3)
    outer = base + nrm_v * off[:, None]
    inner = base + nrm_v * (off * 0.30)[:, None]
    if clamp_y is not None:
        outer[:, 1] = np.maximum(outer[:, 1], clamp_y)
        inner[:, 1] = np.maximum(inner[:, 1], clamp_y)
    P2 = np.concatenate([outer, inner])
    F2 = [lf, lf[:, ::-1] + len(vs)]
    # rim on boundary edges
    ec = {}
    for f in lf:
        for i in range(3):
            e = (int(f[i]), int(f[(i + 1) % 3]))
            ec.setdefault(tuple(sorted(e)), []).append(e)
    rim = []
    for e, lst in ec.items():
        if len(lst) == 1:
            a, b = lst[0]
            rim += [[a, b, b + len(vs)], [a, b + len(vs), a + len(vs)]]
    if rim: F2.append(np.array(rim))
    F2 = np.concatenate(F2)
    uv = np.concatenate([SA["uv"][vs] * uv_scale] * 2)
    cc = np.tile(np.array(col if col else (1, 1, 1), float), (len(P2), 1))
    if col is None: cc = np.concatenate([SA["col"][vs]] * 2)
    wf = np.concatenate([SW[vs]] * 2)
    if len(F2) > 220:  # decimate shell, thickness silhouette kept by QEM
        P2, F2, sa = simplify(P2, F2, {"uv": uv, "col": cc, "w": wf},
                              max(70, int(len(P2) * ratio)), np.zeros(len(P2)))
        uv, cc, wf = sa["uv"], sa["col"], sa["w"]
    wf = wf / np.maximum(wf.sum(1, keepdims=True), 1e-9)
    jj = np.argsort(-wf, 1)[:, :4]
    ww = np.take_along_axis(wf, jj, 1); ww = ww / ww.sum(1, keepdims=True)
    return P2, F2, uv, cc, jj, ww

y, x, z = face_c[:, 1], face_c[:, 0], face_c[:, 2]
nz = face_n[:, 2]
def dom_in(names): return np.isin(face_dom, names)
parts = {}
eye_mask = SA["eye"][SF].min(1)[:, 0] > 0.12
parts["Skin body"] = (SP, SF[~eye_mask], SA["uv"], SA["col"], sidx, sw4)
if eye_mask.any():
    parts["Eyes"] = (SP, SF[eye_mask], SA["uv"], SA["col"], sidx, sw4)
garment = ((dom_in(["spine", "chest", "pelvis"]) & (y > 0.86) & (y < 1.47)) |
           (dom_in(["upper_arm1", "upper_arm-1"]) & (y > 1.34)) |
           (dom_in(["pelvis", "thigh1", "thigh-1"]) & (y <= 1.0) & (y > 0.42)) |
           (dom_in(["shin1", "shin-1"]) & (y > 0.30) & (y <= 0.52)))
parts["Continuous garment"] = shell(garment, 0.023, uv_scale=7.0, wrinkle=0.0022, ratio=0.40)
parts["Boot belt"] = shell(dom_in(["pelvis", "spine"]) & (y > 0.99) & (y < 1.04),
                           0.020, uv_scale=3.0, ratio=0.75)
for s, sg in (("1", 1), ("-1", -1)):
    parts[f"Chest plate {s}"] = shell(
        dom_in(["chest", "spine"]) & (nz > 0.35) & (y > 1.16) & (y < 1.42) & (x * sg > -0.01),
        0.027, ratio=0.5)
    parts[f"Shoulder shell {s}"] = shell(
        dom_in(["upper_arm" + s, "chest"]) & (y > 1.42) & (x * sg > 0.15), 0.020, ratio=0.5)
    parts[f"Forearm vambrace {s}"] = shell(
        dom_in(["lower_arm" + s]) & (y > 0.94) & (y < 1.14), 0.020, ratio=0.5)
    parts[f"Shin guard {s}"] = shell(
        dom_in(["shin" + s]) & (nz > 0.05) & (y > 0.13) & (y < 0.47), 0.031, ratio=0.70)
    parts[f"Boot ankle {s}"] = shell(
        (dom_in(["foot" + s]) | (dom_in(["shin" + s]) & (y < 0.24))),
        0.018, clamp_y=0.002, ratio=0.36)
hair_mask = dom_in(["head"]) & (((y > 1.60) & (z < 0.105)) |
                                ((y > 1.645) & (z < 0.13)) |
                                ((z < -0.01) & (y > 1.49)) |
                                ((np.abs(x) > 0.058) & (y > 1.545) & (z < 0.045)))
hair = shell(hair_mask, 0.016, uv_scale=1.0, col=(0.10, 0.075, 0.06), wrinkle=0.002, ratio=0.42)
if hair:
    hp = hair[0]
    strand = 0.75 + 0.45 * np.abs(np.sin(np.arctan2(hp[:, 2], hp[:, 0]) * 22 + hp[:, 1] * 8))
    hair = (hp, hair[1], hair[2], hair[3] * strand[:, None], hair[4], hair[5])
parts["Hair"] = hair
parts["Fitted helmet shell"] = shell(dom_in(["head"]) & (y > 1.545) & (z < 0.09), 0.040, ratio=0.32)
# eyeballs: small spheres at MH eye joints through head transform
eye_parts = []
for s_ in ("l", "r"):
    A, pm, pt = TRANS["head"]
    cen = A @ (joint_pos(f"joint-{s_}-eye") - pm) + pt + np.array([0, 0.002, 0.006])
    seg, rings, rad = 12, 8, 0.0125
    vs, fs, cs = [], [], []
    for ri in range(rings + 1):
        phi = math.pi * ri / rings
        for si in range(seg):
            th = 2 * math.pi * si / seg
            d = np.array([math.sin(phi) * math.cos(th), math.cos(phi),
                          math.sin(phi) * math.sin(th)])
            vs.append(cen + d * rad)
            ang = math.acos(max(-1, min(1, d[2])))
            cs.append([0.05, 0.04, 0.03] if ang < 0.20 else
                      [0.20, 0.12, 0.07] if ang < 0.68 else [0.88, 0.86, 0.82])
    for ri in range(rings):
        for si in range(seg):
            a = ri * seg + si; b = ri * seg + (si + 1) % seg
            fs += [[a, b, a + seg], [b, b + seg, a + seg]]
    eye_parts.append((np.array(vs), np.array(fs), np.array(cs)))
EP = np.concatenate([e[0] for e in eye_parts])
EF = np.concatenate([eye_parts[0][1], eye_parts[1][1] + len(eye_parts[0][0])])
EC = np.concatenate([e[2] for e in eye_parts])
parts["Eyes"] = (EP, EF, np.zeros((len(EP), 2)), EC,
                 np.tile([JI["head"], 0, 0, 0], (len(EP), 1)),
                 np.tile([1.0, 0, 0, 0], (len(EP), 1)))
parts = {k: v for k, v in parts.items() if v}
total_tris = sum(len(v[1]) for v in parts.values())
for k, v in parts.items(): print(k, "verts", len(v[0]), "tris", len(v[1]))
print("TOTAL tris", total_tris)

# ---------- write GLB (skeleton identical to Body_male) ----------
buf = bytearray(); views = []; accessors = []; meshes = []; nodes = []
def add_acc(data, comp, typ, count, minv=None, maxv=None):
    while len(buf) % 4: buf.append(0)
    off = len(buf); buf.extend(data)
    views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data)})
    acc = {"bufferView": len(views) - 1, "componentType": comp, "count": count, "type": typ}
    if minv is not None: acc["min"] = minv; acc["max"] = maxv
    accessors.append(acc); return len(accessors) - 1
ibm = b""
for name in JOINTS:
    jx, jy, jz = TJ[name]
    ibm += struct.pack("<16f", 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -jx, -jy, -jz, 1)
ibm_acc = add_acc(ibm, 5126, "MAT4", len(JOINTS))
for name, (Pp, Ff, uv, cc, jj, ww) in parts.items():
    nor = vnormals(Pp, Ff)
    attrs = {
        "POSITION": add_acc(Pp.astype("<f4").tobytes(), 5126, "VEC3", len(Pp),
                            Pp.min(0).tolist(), Pp.max(0).tolist()),
        "NORMAL": add_acc(nor.astype("<f4").tobytes(), 5126, "VEC3", len(Pp)),
        "TEXCOORD_0": add_acc(uv.astype("<f4").tobytes(), 5126, "VEC2", len(Pp)),
        "COLOR_0": add_acc(cc.astype("<f4").tobytes(), 5126, "VEC3", len(Pp)),
        "JOINTS_0": add_acc(jj.astype(np.uint8).tobytes(), 5121, "VEC4", len(Pp)),
        "WEIGHTS_0": add_acc(ww.astype("<f4").tobytes(), 5126, "VEC4", len(Pp)),
    }
    idx_acc = add_acc(Ff.astype("<u4").tobytes(), 5125, "SCALAR", Ff.size)
    meshes.append({"name": name, "primitives": [{"attributes": attrs, "indices": idx_acc, "material": 0}]})
for name in JOINTS:
    par = PARENT[name]
    t = TJ[name].tolist() if par is None else (TJ[name] - TJ[par]).tolist()
    node = {"name": name, "translation": t}
    ch = [JOINTS.index(c) for c in JOINTS if PARENT[c] == name]
    if ch: node["children"] = ch
    nodes.append(node)
mesh_nodes = []
for i, name in enumerate(parts):
    nodes.append({"name": name, "mesh": i, "skin": 0}); mesh_nodes.append(len(nodes) - 1)
nodes.append({"name": "BodyRig_v3male", "children": mesh_nodes + [0]})
gltf = {"asset": {"version": "2.0", "generator": "make_character_v3.py MakeHuman CC0"},
        "scene": 0, "scenes": [{"name": "Scene", "nodes": [len(nodes) - 1]}],
        "nodes": nodes, "meshes": meshes,
        "materials": [{"name": "body", "pbrMetallicRoughness": {
            "baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0, "roughnessFactor": 0.8}}],
        "skins": [{"name": "BodyRig_v3male", "inverseBindMatrices": ibm_acc,
                   "joints": list(range(len(JOINTS))), "skeleton": 0}],
        "accessors": accessors, "bufferViews": views,
        "buffers": [{"byteLength": len(buf)}]}
js = json.dumps(gltf).encode()
while len(js) % 4: js += b" "
while len(buf) % 4: buf.append(0)
with open(OUT, "wb") as fh:
    fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf)))
    fh.write(struct.pack("<II", len(js), 0x4E4F534A)); fh.write(js)
    fh.write(struct.pack("<II", len(buf), 0x004E4942)); fh.write(buf)
print("wrote", OUT, os.path.getsize(OUT))

# ---------- procedural skin PBR 1024 ----------
from PIL import Image
rng = np.random.default_rng(11)
S = 1024
def noise(n):
    g = rng.random((n, n))
    ys, xs = np.mgrid[0:S, 0:S] / S * n
    x0, y0 = xs.astype(int) % n, ys.astype(int) % n
    fx, fy = xs - np.floor(xs), ys - np.floor(ys)
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    x1, y1 = (x0 + 1) % n, (y0 + 1) % n
    return (g[y0, x0] * (1 - fx) * (1 - fy) + g[y0, x1] * fx * (1 - fy) +
            g[y1, x0] * (1 - fx) * fy + g[y1, x1] * fx * fy)
h = 0.5 * noise(8) + 0.3 * noise(32) + 0.2 * noise(160)
pore = 0.93 + 0.12 * h
warm = 1 + 0.04 * (noise(16) - 0.5)
diff = np.stack([255 * pore * warm, 255 * pore * 0.99, 255 * pore * 0.97], -1)
dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.0
dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.0
inv = 1 / np.sqrt(dx * dx + dy * dy + 1)
norm = np.stack([(-dx * inv * .5 + .5) * 255, (dy * inv * .5 + .5) * 255,
                 (inv * .5 + .5) * 255], -1)
orm = np.stack([np.full_like(h, 235), 135 + 55 * h, np.zeros_like(h)], -1)
os.makedirs(os.path.join(HERE, "..", "assets", "pbr", "skin"), exist_ok=True)
for suffix, img in (("diffuse", diff), ("normal", norm), ("orm", orm)):
    path = os.path.join(HERE, "..", "assets", "pbr", "skin", f"skin_v3male_{suffix}.png")
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(path)
    print("wrote", path)
