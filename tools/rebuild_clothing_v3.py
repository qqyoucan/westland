#!/usr/bin/env python3
"""Character V3 Clothing Rebuild (Hao 2026-12-20细则).

Independent MakeHuman official CC0 meshes only (system asset pack
makehuman_system_assets_cc0.zip sha256 b542127a...):
  clothes/male_casualsuit02 (long-sleeve top + long pants)
  clothes/shoes03          (complete black boots with shaft)
  hair/short04             (short hair)
  skins/young_asian_male   (skin diffuse)
Each asset .mhclo/.mhmat header states CC0 (Sep 2020 release).

Method: garment vertex position = barycentric blend of the ORIGINAL
hm08 human vertices named in the .mhclo (morphed asian/caucasian-male-
young 0.5/0.5, same as locked body) + mhclo offset scaled by the
x/y/z_scale reference distances. Skin weights = same barycentric blend
of the original human weights mapped to the existing 45 game bones.
Then the same per-bone rest-pose retarget blend as make_character_v3.py
puts garments into game rest pose. NO body-surface extrusion, NO
thickening, NO body shrinking: locked skeleton/IBM/skin positions kept;
body faces under suit+boots (mhclo delete_verts transferred to the
decimated skin) move to a separate "Skin masked" mesh that the adapter
hides while equipped and can restore (--show-masked-body).
No armor/backpack/scarf/straps this round: hair+top+pants+boots only.

Inputs: MH_DIR (default /tmp/mh: base.obj, default_weights.mhw,
*-male-young.target), MH_SYS (default /tmp/mhassets/sys extracted pack).
Output: assets/models/Body_v3male.glb (backup first), textures in
assets/pbr/charv3/{suit,boots,hair,skin}_* 1024.
"""
import json, math, os, struct, sys, heapq, shutil
import numpy as np
from PIL import Image, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
sys.path.insert(0, HERE)
from make_bodies import JOINTS, BODIES, joints as body_joints
JI = {n: i for i, n in enumerate(JOINTS)}
MH = os.environ.get("MH_DIR", "/tmp/mh")
SYS = os.environ.get("MH_SYS", "/tmp/mhassets/sys")
GLB = os.path.join(ROOT, "assets", "models", "Body_v3male.glb")
TEX = os.path.join(ROOT, "assets", "pbr", "charv3")
os.makedirs(TEX, exist_ok=True)

# ---------- original human (hm08 + targets), metres, ground 0 ----------
V, groups, cur = [], {}, None
for line in open(os.path.join(MH, "base.obj")):
    p = line.split()
    if not p: continue
    if p[0] == "v": V.append(list(map(float, p[1:4])))
    elif p[0] == "g": cur = p[1]; groups.setdefault(cur, [])
    elif p[0] == "f" and cur:
        groups[cur].append([int(c.split("/")[0]) - 1 for c in p[1:]])
V = np.array(V, float)  # dm
for tname in ("asian-male-young", "caucasian-male-young"):
    for line in open(os.path.join(MH, tname + ".target")):
        p = line.split()
        if len(p) == 4 and p[0].isdigit():
            V[int(p[0])] += 0.5 * np.array(list(map(float, p[1:])))
Vm = np.stack([V[:, 0] / 10, (V[:, 1] + 8.183) / 10, V[:, 2] / 10], 1)

def joint_pos(name):
    vs = sorted({c for f in groups[name] for c in f})
    return Vm[vs].mean(0)

# ---------- weights: MH bone -> game bone (same map as locked body) ----------
def map_bone(b):
    side = ""
    if b.endswith(".L"): side, b = "1", b[:-2]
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

W = np.zeros((len(V), len(JOINTS)))
for b, lst in json.load(open(os.path.join(MH, "default_weights.mhw")))["weights"].items():
    j = JI[map_bone(b)]
    for vi, w in lst:
        if vi < len(V): W[vi, j] += w
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)

# ---------- retarget transforms (identical SPEC to make_character_v3) ----------
TJ = {k: np.array(v, float) for k, v in body_joints(BODIES["male"]).items()}
def nrm(a): return a / max(np.linalg.norm(a), 1e-9)
def frame(d, axis2):
    a1 = nrm(d); a2 = nrm(axis2 - a1 * (axis2 @ a1)); a3 = np.cross(a1, a2)
    return np.stack([a1, a2, a3], 1)
MP = {"pelvis": joint_pos("joint-pelvis"), "spine": joint_pos("joint-spine-3"),
      "chest": joint_pos("joint-spine-1"), "head": joint_pos("joint-neck"),
      "root": np.array([0, 0.9, 0.0])}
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
    back_mh = -(d2 - nrm(d1) * (d2 @ nrm(d1)))
    mid = MP["middle1" + s]; idxb = MP["index1" + s]; pkb = MP["pinky1" + s]
    fdir, spread = mid - wr, idxb - pkb
    palm_mh = np.cross(nrm(fdir), nrm(spread - nrm(fdir) * (spread @ nrm(fdir))))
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
                          TJ["thumb2" + s] - TJ["thumb1" + s] + np.array([-sg * 0.010, -0.020, -0.016]),
                          np.array([0, 0, 1.]), 1.45, 0.95)
    SPEC["thumb2" + s] = (fdir, spread,
                          TJ["thumb2" + s] - TJ["thumb1" + s] + np.array([-sg * 0.006, -0.052, -0.004]),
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

def retarget(P, Wfull):
    """MH-space points -> game rest, blended by full bone weights."""
    idx4 = np.argsort(-Wfull, 1)[:, :4]
    w4 = np.take_along_axis(Wfull, idx4, 1); w4 /= w4.sum(1, keepdims=True)
    Q = np.zeros_like(P)
    for bone, (A, pm, pt) in TRANS.items():
        w = np.where(idx4 == JI[bone], w4, 0).sum(1)[:, None]
        if w.max() > 0:
            Q += w * ((P - pm) @ A.T + pt)
    return Q, idx4, w4

# ---------- mhclo garment fitting ----------
def parse_mhclo(path):
    refs, delete, scales, mode = [], [], {}, None
    for line in open(path):
        s = line.split()
        if not s or line.startswith("#"): continue
        if s[0] == "verts": mode = "v"; continue
        if s[0] == "delete_verts": mode = "d"; continue
        if s[0].endswith("_scale"):
            scales[s[0]] = (int(s[1]), int(s[2]), float(s[3])); continue
        if mode == "v" and len(s) == 9:
            refs.append([float(x) for x in s])
        elif mode == "d":
            i = 0
            while i < len(s):
                if i + 2 < len(s) and s[i + 1] == "-":
                    delete += list(range(int(s[i]), int(s[i + 2]) + 1)); i += 3
                else:
                    delete.append(int(s[i])); i += 1
    return np.array(refs), delete, scales

def parse_obj(path):
    P, VT, F, FUV = [], [], [], []
    for line in open(path):
        p = line.split()
        if not p: continue
        if p[0] == "v": P.append([float(x) for x in p[1:4]])
        elif p[0] == "vt": VT.append([float(x) for x in p[1:3]])
        elif p[0] == "f":
            vs = [int(c.split("/")[0]) - 1 for c in p[1:]]
            us = [int(c.split("/")[1]) - 1 if "/" in c and c.split("/")[1] else 0
                  for c in p[1:]]
            for k in range(1, len(vs) - 1):
                F.append([vs[0], vs[k], vs[k + 1]])
                FUV.append([us[0], us[k], us[k + 1]])
    return np.array(P), np.array(VT), np.array(F), np.array(FUV)

def fit_garment(rel):
    """Return game-rest positions, faces, uvs, full weights, delete set."""
    base = os.path.join(SYS, rel)
    name = os.path.basename(rel)
    _, VT, F, FUV = parse_obj(os.path.join(base, name + ".obj"))
    R, delete, scales = parse_mhclo(os.path.join(base, name + ".mhclo"))
    idx = R[:, :3].astype(int); bw = R[:, 3:6]; off = R[:, 6:9] / 10.0
    s = np.ones(3)
    for ax, key in enumerate(("x_scale", "y_scale", "z_scale")):
        if key in scales:
            a, b, f = scales[key]
            s[ax] = abs(Vm[a, ax] - Vm[b, ax]) / (f / 10.0)
    P = np.einsum("ij,ijk->ik", bw, Vm[idx]) + off * s
    Wg = np.einsum("ij,ijk->ik", bw, W[idx])
    Wg /= np.maximum(Wg.sum(1, keepdims=True), 1e-9)
    # split render verts per (pos, uv) so UV seams survive decimation
    key2i, src, uv = {}, [], []
    F2 = []
    for f, fu in zip(F, FUV):
        row = []
        for c in range(3):
            k = (int(f[c]), int(fu[c]))
            if k not in key2i:
                key2i[k] = len(src); src.append(f[c]); uv.append(VT[fu[c]])
            row.append(key2i[k])
        F2.append(row)
    src = np.array(src); uv = np.array(uv); uv[:, 1] = 1.0 - uv[:, 1]
    return P[src], np.array(F2), uv, Wg[src], set(delete), s

# ---------- QEM simplify (seam/boundary aware, from make_character_v3) ----------
def simplify(P, F, attrs, target_verts, importance):
    n = len(P)
    quad = np.zeros((n, 4, 4))
    a, b, c = P[F[:, 0]], P[F[:, 1]], P[F[:, 2]]
    nrm_f = np.cross(b - a, c - a)
    area = np.linalg.norm(nrm_f, axis=1)
    ok = area > 1e-12
    nn = np.zeros_like(nrm_f); nn[ok] = nrm_f[ok] / area[ok, None]
    d = -np.einsum("ij,ij->i", nn, a)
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
    imp = importance.copy(); ver = np.zeros(n, int)
    def edge_cost(u, v):
        Qm = quad[u] + quad[v]
        A = Qm[:3, :3].copy(); A[2] += [0, 0, 1e-9]
        try:
            x = np.linalg.solve(A + np.eye(3) * 1e-9, -Qm[:3, 3])
        except np.linalg.LinAlgError:
            x = (pos[u] + pos[v]) / 2
        ab = pos[v] - pos[u]; L2 = ab @ ab
        t = 0.5 if L2 < 1e-14 else float(np.clip((x - pos[u]) @ ab / L2, 0, 1))
        x = pos[u] + ab * t
        xh = np.append(x, 1)
        cost = float(xh @ Qm @ xh) * (1 + 14 * max(imp[u], imp[v]))
        if "uv" in att:
            duv = float(np.linalg.norm(att["uv"][u] - att["uv"][v]))
            cost *= 1 + (duv * 26.0) ** 2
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
        bad = False
        for fi in vfaces[u] | vfaces[v]:
            f = faces[fi]
            if f is None or (u in f and v in f): continue
            pts = [x if w in (u, v) else pos[w] for w in f]
            old = [pos[w] for w in f]
            n_old = np.cross(old[1] - old[0], old[2] - old[0])
            n_new = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if np.linalg.norm(n_new) < 1e-10 or n_old @ n_new < 0:
                bad = True; break
        if bad: continue
        pos[u] = x
        for k in att: att[k][u] = att[k][u] * (1 - t) + att[k][v] * t
        imp[u] = max(imp[u], imp[v]); quad[u] += quad[v]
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

def boundary_importance(P, F):
    ec = {}
    for f in F:
        for i in range(3):
            e = (int(f[i]), int(f[(i + 1) % 3]))
            ec.setdefault(tuple(sorted(e)), []).append(e)
    imp = np.zeros(len(P))
    for e, lst in ec.items():
        if len(lst) == 1: imp[list(e)] = 1.7
    return imp

def smooth_normals(P, F, crease_deg):
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    area = np.linalg.norm(fn, axis=1)
    fnn = fn / np.maximum(area, 1e-14)[:, None]
    key = {}
    for i, p in enumerate(np.round(P, 5)):
        key.setdefault(tuple(p), []).append(i)
    weld = np.zeros(len(P), int)
    for grp in key.values():
        for i in grp: weld[i] = grp[0]
    inc = {}
    for fi, f in enumerate(F):
        for v in f: inc.setdefault(weld[v], []).append(fi)
    cos_lim = math.cos(math.radians(crease_deg))
    N = np.zeros_like(P)
    for fi, f in enumerate(F):
        for v in f:
            if N[v].any(): continue
            acc = np.zeros(3)
            for fj in inc[weld[v]]:
                if fnn[fj] @ fnn[fi] >= cos_lim:
                    acc += fnn[fj] * area[fj]
            N[v] = acc
    return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)

def top4(Wfull):
    idx4 = np.argsort(-Wfull, 1)[:, :4]
    w4 = np.take_along_axis(Wfull, idx4, 1); w4 /= w4.sum(1, keepdims=True)
    return idx4, w4

# ---------- build garments ----------
parts = {}   # name -> (P,F,UV,COL,J,W,crease)
delete_all = set()
for rel, part_name, target_v, head_to_chest, crease in (
        ("clothes/male_casualsuit02", "Garment suit", 1900, True, 62),
        ("clothes/shoes03", "Boots", 1250, False, 62),
        ("hair/short04", "Hair", 800, False, 180)):
    P, F, UV, Wg, delete, s = fit_garment(rel)
    delete_all |= delete
    if head_to_chest:
        Wg[:, JI["chest"]] += Wg[:, JI["head"]]; Wg[:, JI["head"]] = 0
        # shoulder yoke follows torso partly, else arm-down pose opens a
        # skin gap at the deltoid/trapezius seam
        _sh = np.clip((P[:, 1] - 1.34) / 0.16, 0, 1) * 0.55
        for _s in ("1", "-1"):
            _mv = Wg[:, JI["upper_arm" + _s]] * _sh
            Wg[:, JI["upper_arm" + _s]] -= _mv
            Wg[:, JI["chest"]] += _mv
    Q, _, _ = retarget(P, Wg)
    print(rel, "verts", len(P), "tris", len(F), "delete", len(delete),
          "offscale", s.round(3), "bbox y", round(Q[:, 1].min(), 3),
          round(Q[:, 1].max(), 3), "|x|", round(np.abs(Q[:, 0]).max(), 3))
    imp = boundary_importance(Q, F)
    Q2, F2, sa = simplify(Q, F, {"uv": UV, "w": Wg}, target_v, imp)
    jj, ww = top4(sa["w"] / np.maximum(sa["w"].sum(1, keepdims=True), 1e-9))
    parts[part_name] = (Q2, F2, sa["uv"], np.ones((len(Q2), 3)), jj, ww, crease)
    print("  decimated verts", len(Q2), "tris", len(F2))

# ---------- locked skin/eyes from current GLB + body masking ----------
def load_glb(path):
    d = open(path, "rb").read()
    ln = struct.unpack("<I", d[12:16])[0]
    g = json.loads(d[20:20 + ln])
    off = 20 + ln
    bln = struct.unpack("<I", d[off:off + 4])[0]
    return g, d[off + 8:off + 8 + bln]

def acc_data(g, buf, i):
    a = g["accessors"][i]; v = g["bufferViews"][a["bufferView"]]
    dt = {5126: "f4", 5125: "u4", 5123: "u2", 5121: "u1"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(buf, dtype="<" + dt, count=a["count"] * n,
                         offset=o).reshape(a["count"], n).copy()

g, buf = load_glb(GLB)
assert "Garment suit" not in [m["name"] for m in g["meshes"]], \
    "already rebuilt; restore backup GLB first"
old = {}
for m in g["meshes"]:
    p = m["primitives"][0]
    old[m["name"]] = {
        "P": acc_data(g, buf, p["attributes"]["POSITION"]).astype(np.float64),
        "F": acc_data(g, buf, p["indices"]).reshape(-1, 3).astype(np.int64),
        "UV": acc_data(g, buf, p["attributes"]["TEXCOORD_0"]).astype(np.float64),
        "COL": acc_data(g, buf, p["attributes"]["COLOR_0"]).astype(np.float64),
        "J": acc_data(g, buf, p["attributes"]["JOINTS_0"]).astype(np.int64),
        "W": acc_data(g, buf, p["attributes"]["WEIGHTS_0"]).astype(np.float64)}
skin = old["Skin body"]
# nearest original human vertex (retargeted) for each decimated skin vert
from scipy.spatial import cKDTree
Qbody, _, _ = retarget(Vm, W)
tree = cKDTree(Qbody)
dist, nearest = tree.query(skin["P"])
print("skin vert -> original human dist mm mean/max",
      round(dist.mean() * 1000, 1), round(dist.max() * 1000, 1))
vert_deleted = np.array([int(n) in delete_all for n in nearest])
fc = skin["P"][skin["F"]].mean(1)
hand_zone = (np.abs(fc[:, 0]) > 0.235) & (fc[:, 1] < 0.98)
face_masked = (vert_deleted[skin["F"]].sum(1) >= 2) | \
    ((vert_deleted[skin["F"]].sum(1) >= 1) & (fc[:, 1] < 1.44) & ~hand_zone)
# geometric supplement: skin within 22mm of suit/boots surface below the
# neck (shoulder seam gaps etc.) is covered skin -> masked, hands kept
from scipy.spatial import cKDTree as _T
_gd, _ = _T(np.concatenate([parts["Garment suit"][0],
                            parts["Boots"][0]])).query(fc)
face_masked |= (_gd < 0.022) & (fc[:, 1] < 1.44) & ~hand_zone
# deltoid seam skin between sleeve cap and torso yoke (pose gap)
face_masked |= (fc[:, 1] > 1.36) & (fc[:, 1] < 1.53) & (np.abs(fc[:, 0]) > 0.105)
print("skin tris", len(skin["F"]), "masked", int(face_masked.sum()),
      "visible", int((~face_masked).sum()))
for part_name, sel in (("Skin body", ~face_masked), ("Skin masked", face_masked)):
    F = skin["F"][sel]
    used = np.unique(F); rm = {int(v): i for i, v in enumerate(used)}
    F2 = np.vectorize(rm.get)(F)
    P2, UV2, COL2 = skin["P"][used], skin["UV"][used], skin["COL"][used]
    J2, W2 = skin["J"][used], skin["W"][used]
    if part_name == "Skin masked" and len(F2) > 1300:
        Wfull = np.zeros((len(P2), len(JOINTS)))
        np.put_along_axis(Wfull, J2, W2, 1)
        P2, F2, sa = simplify(P2, F2, {"uv": UV2, "col": COL2, "w": Wfull},
                              470, boundary_importance(P2, F2) * 0.5)
        UV2, COL2 = sa["uv"], sa["col"]
        J2, W2 = top4(sa["w"] / np.maximum(sa["w"].sum(1, keepdims=True), 1e-9))
        print("masked decimated tris", len(F2))
    parts[part_name] = (P2, F2, UV2, COL2, J2, W2, 180)
eyes = old["Eyes"]
parts["Eyes"] = (eyes["P"], eyes["F"], eyes["UV"], eyes["COL"],
                 eyes["J"], eyes["W"], 180)
order = ["Skin body", "Skin masked", "Garment suit", "Boots", "Hair", "Eyes"]
total = sum(len(parts[k][1]) for k in order)
print({k: len(parts[k][1]) for k in order}, "TOTAL tris", total)
assert total <= 10000, total

# ---------- textures 1024, low-saturation grey-brown ----------
def save_tex(src, dst, sat=1.0, bright=1.0, warm=0.0, keep_alpha=False):
    im = Image.open(src)
    alpha = im.getchannel("A") if keep_alpha and im.mode == "RGBA" else None
    im = im.convert("RGB").resize((1024, 1024), Image.LANCZOS)
    if sat != 1.0: im = ImageEnhance.Color(im).enhance(sat)
    if bright != 1.0: im = ImageEnhance.Brightness(im).enhance(bright)
    if warm:
        r, gg, b = im.split()
        im = Image.merge("RGB", (r.point(lambda x: min(255, int(x * (1 + warm)))),
                                 gg, b.point(lambda x: int(x * (1 - warm)))))
    if alpha is not None:
        im = im.convert("RGBA")
        im.putalpha(alpha.resize((1024, 1024), Image.LANCZOS))
        im.save(os.path.join(TEX, dst))
    else:
        im.save(os.path.join(TEX, dst), quality=88)
    print("tex", dst)

suit_dir = os.path.join(SYS, "clothes/male_casualsuit02")
# remove orange logo/stripes (author branding) -> shirt tone, then
# desaturate to grey-brown old cloth, darken faded denim highlights
_im = Image.open(os.path.join(suit_dir, "male_casualsuit02_diffuse.png")) \
    .convert("RGB").resize((1024, 1024), Image.LANCZOS)
_a = np.asarray(_im).astype(np.float64)
_orange = (_a[:, :, 0] > 140) & (_a[:, :, 0] - _a[:, :, 2] > 80) & (_a[:, :, 2] < 130)
_a[_orange] = [86, 94, 104]
# inpaint chest logo disc (front torso UV island) with mirrored back
# torso cloth so no branding ring remains
from PIL import ImageFilter as _F
_src = Image.fromarray(_a.astype(np.uint8)).crop((60, 60, 300, 300)) \
    .resize((250, 240)).filter(_F.GaussianBlur(2))
_tmp = Image.fromarray(_a.astype(np.uint8))
_tmp.paste(_src, (395, 70))
_a = np.asarray(_tmp).astype(np.float64)
_im = Image.fromarray(_a.astype(np.uint8))
_im = ImageEnhance.Color(_im).enhance(0.34)
_im = _im.point(lambda x: int(255 * (x / 255) ** 1.22))
_r, _g, _b = _im.split()
_im = Image.merge("RGB", (_r.point(lambda x: min(255, int(x * 1.07))), _g,
                          _b.point(lambda x: int(x * 0.92))))
_a2 = np.asarray(_im).astype(np.float64); _a2[500:] *= 0.76  # pants darker
_im = Image.fromarray(np.clip(_a2, 0, 255).astype(np.uint8))
_im.save(os.path.join(TEX, "suit_diffuse.jpg"), quality=88)
print("tex suit_diffuse.jpg (logo/orange removed)")
save_tex(os.path.join(suit_dir, "male_casualsuit02_normal.png"),
         "suit_normal.jpg")
ao = Image.open(os.path.join(suit_dir, "male_casualsuit02_ao.png")) \
    .convert("L").resize((1024, 1024), Image.LANCZOS) \
    .point(lambda x: int(150 + x * 0.41))  # soften baked AO
orm = Image.merge("RGB", (ao, Image.new("L", (1024, 1024), 222),
                          Image.new("L", (1024, 1024), 0)))
orm.save(os.path.join(TEX, "suit_orm.png"))
save_tex(os.path.join(SYS, "clothes/shoes03/shoes03_diffuse.png"),
         "boots_diffuse.jpg", sat=0.5, bright=0.96, warm=0.04)
save_tex(os.path.join(SYS, "hair/short04/short04_diffuse.png"),
         "hair_diffuse.png", sat=0.55, bright=0.8, keep_alpha=True)
save_tex(os.path.join(SYS, "skins/young_asian_male/young_lightskinned_male_diffuse3.png"),
         "skin_diffuse.jpg", sat=0.88, bright=0.97)

# ---------- write GLB: skeleton/IBM/bone nodes untouched ----------
backup = os.path.join(ROOT, "backup", "pre-clothing-rebuild-2026-12-20")
os.makedirs(backup, exist_ok=True)
shutil.copy(GLB, os.path.join(backup, "Body_v3male.glb"))
ibm = acc_data(g, buf, g["skins"][0]["inverseBindMatrices"])
bone_nodes = g["nodes"][:len(JOINTS)]
assert [n["name"] for n in bone_nodes] == JOINTS
buf2 = bytearray(); views = []; accessors = []
def add_acc(data, comp, typ, count, minv=None, maxv=None):
    while len(buf2) % 4: buf2.append(0)
    off = len(buf2); buf2.extend(data)
    views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data)})
    acc = {"bufferView": len(views) - 1, "componentType": comp,
           "count": count, "type": typ}
    if minv is not None: acc["min"] = minv; acc["max"] = maxv
    accessors.append(acc); return len(accessors) - 1

meshes = []
for name in order:
    P, F, UV, COL, J, W4, crease = parts[name]
    N = smooth_normals(P, F, crease)
    attrs = {
        "POSITION": add_acc(P.astype("<f4").tobytes(), 5126, "VEC3", len(P),
                            P.min(0).tolist(), P.max(0).tolist()),
        "NORMAL": add_acc(N.astype("<f4").tobytes(), 5126, "VEC3", len(P)),
        "TEXCOORD_0": add_acc(UV.astype("<f4").tobytes(), 5126, "VEC2", len(P)),
        "COLOR_0": add_acc(COL.astype("<f4").tobytes(), 5126, "VEC3", len(P)),
        "JOINTS_0": add_acc(J.astype("<u2").tobytes(), 5123, "VEC4", len(P)),
        "WEIGHTS_0": add_acc(W4.astype("<f4").tobytes(), 5126, "VEC4", len(P)),
    }
    idx_acc = add_acc(F.astype("<u4").tobytes(), 5125, "SCALAR", F.size)
    meshes.append({"name": name, "primitives": [
        {"attributes": attrs, "indices": idx_acc, "material": 0}]})
ibm_acc = add_acc(ibm.astype("<f4").tobytes(), 5126, "MAT4", len(ibm))
nodes = list(bone_nodes)
mesh_nodes = []
for i, name in enumerate(order):
    nodes.append({"name": name, "mesh": i, "skin": 0})
    mesh_nodes.append(len(nodes) - 1)
nodes.append({"name": "BodyRig_v3male", "children": mesh_nodes + [0]})
gltf = {"asset": {"version": "2.0",
                  "generator": "rebuild_clothing_v3.py MakeHuman CC0 mhclo"},
        "scene": 0, "scenes": [{"name": "Scene", "nodes": [len(nodes) - 1]}],
        "nodes": nodes, "meshes": meshes,
        "materials": [{"name": "body", "pbrMetallicRoughness": {
            "baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0,
            "roughnessFactor": 0.9}}],
        "skins": [{"name": "BodyRig_v3male", "inverseBindMatrices": ibm_acc,
                   "joints": list(range(len(JOINTS))), "skeleton": 0}],
        "accessors": accessors, "bufferViews": views,
        "buffers": [{"byteLength": len(buf2)}]}
js = json.dumps(gltf).encode()
while len(js) % 4: js += b" "
while len(buf2) % 4: buf2.append(0)
with open(GLB, "wb") as fh:
    fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf2)))
    fh.write(struct.pack("<II", len(js), 0x4E4F534A)); fh.write(js)
    fh.write(struct.pack("<II", len(buf2), 0x004E4942)); fh.write(buf2)
print("wrote", GLB, os.path.getsize(GLB), "total tris", total)
