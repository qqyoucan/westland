#!/usr/bin/env python3
"""Character V3 Polish (locked body, local increment only).

Operates on the accepted Body_v3male.glb (9258 tri / 45 bones) WITHOUT
rebuilding the body: skeleton, inverse bind matrices, skin weights and
body UVs are preserved byte-for-byte in meaning. Local edits only:
 1. smooth normals (area-weighted, coincident-welded, crease threshold
    per part) + light Taubin position smoothing on skin/garment to cut
    the low-poly facet look;
 2. shoulder shells shrunk/lowered (no shrug / inflated deltoid);
 3. garment collar/shoulder/elbow pulled in, chest plate top lowered,
    vambrace elbow tapered, covered skin shrunk a few mm more at
    neck/shoulder/elbow/back-waist -> less cloth/armor interpenetration
    in combat poses;
 4. thumb verts rotated into opposition (tip down-forward along index);
 5. wasteland-survivor detail meshes added (scarf, diagonal chest
    strap + buckle, belt pouches, bedroll, forearm/shin wraps, wrist
    cuffs, knee pads), rigid-weighted to single bones, total <=10000 tri;
 6. real CC0-derived textures: skin from Poly Haven fabric_leather_01
    (processed assets/pbr/leather_*), strap/wrap detail textures from
    leather/fabric with drawn stitching/stripes. No procedural noise.
Regenerate base with make_character_v3.py first, then run this.
"""
import json, math, os, struct
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
GLB = os.path.join(ROOT, "assets", "models", "Body_v3male.glb")
JOINTS = ['root', 'pelvis', 'spine', 'chest', 'head', 'upper_arm-1',
          'lower_arm-1', 'hand-1', 'upper_arm1', 'lower_arm1', 'hand1',
          'thigh-1', 'shin-1', 'foot-1', 'thigh1', 'shin1', 'foot1',
          'index1-1', 'index2-1', 'index3-1', 'middle1-1', 'middle2-1',
          'middle3-1', 'ring1-1', 'ring2-1', 'ring3-1', 'pinky1-1',
          'pinky2-1', 'pinky3-1', 'thumb1-1', 'thumb2-1', 'index11',
          'index21', 'index31', 'middle11', 'middle21', 'middle31',
          'ring11', 'ring21', 'ring31', 'pinky11', 'pinky21', 'pinky31',
          'thumb11', 'thumb21']
JI = {n: i for i, n in enumerate(JOINTS)}
JPOS = {"pelvis": (0, .92, 0), "spine": (0, 1.06, 0), "chest": (0, 1.30, 0),
        "head": (0, 1.52, 0)}
for s, sg in (("1", 1), ("-1", -1)):
    JPOS["upper_arm" + s] = (sg * .215, 1.46, 0)
    JPOS["lower_arm" + s] = (sg * .26, 1.16, 0)
    JPOS["hand" + s] = (sg * .29, .89, 0)
    JPOS["thumb1" + s] = (sg * .26, .845, .03)
    JPOS["thigh" + s] = (sg * .105, .92, 0)
    JPOS["shin" + s] = (sg * .115, .50, 0)
    JPOS["foot" + s] = (sg * .115, .08, 0)

# ---------- GLB io ----------
def load_glb(path):
    d = open(path, "rb").read()
    ln = struct.unpack("<I", d[12:16])[0]
    g = json.loads(d[20:20 + ln])
    off = 20 + ln
    bln = struct.unpack("<I", d[off:off + 4])[0]
    return g, bytearray(d[off + 8:off + 8 + bln])

def acc_data(g, buf, i):
    a = g["accessors"][i]
    v = g["bufferViews"][a["bufferView"]]
    dt = {5126: "f4", 5125: "u4", 5123: "u2", 5121: "u1"}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(bytes(buf), dtype="<" + dt,
                         count=a["count"] * n, offset=o).reshape(a["count"], n).copy()

g, buf = load_glb(GLB)
meshes = {}
for m in g["meshes"]:
    p = m["primitives"][0]
    meshes[m["name"]] = {
        "P": acc_data(g, buf, p["attributes"]["POSITION"]).astype(np.float64),
        "F": acc_data(g, buf, p["indices"]).reshape(-1, 3).astype(np.int64),
        "UV": acc_data(g, buf, p["attributes"]["TEXCOORD_0"]).astype(np.float64),
        "COL": acc_data(g, buf, p["attributes"]["COLOR_0"]).astype(np.float64),
        "J": acc_data(g, buf, p["attributes"]["JOINTS_0"]).astype(np.int64),
        "W": acc_data(g, buf, p["attributes"]["WEIGHTS_0"]).astype(np.float64),
    }
assert "Scarf wrap" not in meshes, "already polished; restore backup GLB first"
print("loaded", {k: len(v["F"]) for k, v in meshes.items()},
      "total", sum(len(v["F"]) for v in meshes.values()))

def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def face_normals(P, F):
    fn = np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]])
    area = np.linalg.norm(fn, axis=1)
    return fn / np.maximum(area, 1e-14)[:, None], area

def smooth_normals(P, F, crease_deg):
    """Area-weighted smooth normals; coincident verts welded; faces
    whose normal deviates > crease from the corner face stay hard."""
    fn, area = face_normals(P, F)
    key = {}
    for i, p in enumerate(np.round(P, 5)):
        key.setdefault(tuple(p), []).append(i)
    weld = np.zeros(len(P), int)
    for grp in key.values():
        for i in grp:
            weld[i] = grp[0]
    # incident faces per welded vertex
    inc = {}
    for fi, f in enumerate(F):
        for v in f:
            inc.setdefault(weld[v], []).append(fi)
    cos_lim = math.cos(math.radians(crease_deg))
    N = np.zeros_like(P)
    for fi, f in enumerate(F):
        for v in f:
            if N[v].any():
                continue
            acc = np.zeros(3)
            for fj in inc[weld[v]]:
                if fn[fj] @ fn[fi] >= cos_lim:
                    acc += fn[fj] * area[fj]
            N[v] = acc
    # verts sharing position but different crease groups already handled
    # per first-corner; fill any zeros
    z = np.linalg.norm(N, axis=1) < 1e-12
    if z.any():
        N[z] = [0, 1, 0]
    return N / np.linalg.norm(N, axis=1, keepdims=True)

def taubin(P, F, mask, iters=3, lam=0.32, mu=-0.34):
    """Volume-preserving smoothing; coincident verts re-welded each step
    so UV seams never crack."""
    key = {}
    for i, p in enumerate(np.round(P, 5)):
        key.setdefault(tuple(p), []).append(i)
    groups = [grp for grp in key.values() if len(grp) > 1]
    adj = [set() for _ in range(len(P))]
    for f in F:
        for i in range(3):
            adj[f[i]].add(f[(i + 1) % 3]); adj[f[i]].add(f[(i + 2) % 3])
    P = P.copy()
    for _ in range(iters):
        for step in (lam, mu):
            Q = P.copy()
            for i in range(len(P)):
                if mask[i] and adj[i]:
                    Q[i] = P[i] + step * (P[list(adj[i])].mean(0) - P[i])
            P = Q
            for grp in groups:
                P[grp] = P[grp].mean(0)
    return P

# ---------- 1+3: skin / garment smoothing + interpenetration pull-ins ----------
skin = meshes["Skin body"]
P, F = skin["P"], skin["F"]
mask = np.ones(len(P), bool)
mask[(P[:, 1] > 1.42)] = False                       # face/head locked
mask[(P[:, 1] < 0.95) & (np.abs(P[:, 0]) > 0.19)] = False  # hands locked
mask[P[:, 1] < 0.13] = False                         # feet locked
skin["P"] = taubin(P, F, mask, iters=2, lam=0.28, mu=-0.30)
P = skin["P"]
N = smooth_normals(P, F, 180)
shrink = np.zeros(len(P))
shrink += 0.007 * sstep(1.34, 1.44, P[:, 1]) * (1 - sstep(1.50, 1.56, P[:, 1])) \
    * sstep(0.05, 0.13, np.abs(P[:, 0]))                       # neck/shoulder
for s in ("1", "-1"):
    d = np.linalg.norm(P - np.array(JPOS["lower_arm" + s]), axis=1)
    shrink += 0.006 * (1 - sstep(0.07, 0.15, d))               # elbow
shrink += 0.008 * sstep(0.80, 0.92, P[:, 1]) * (1 - sstep(1.22, 1.34, P[:, 1])) \
    * sstep(-0.01, -0.05, P[:, 2])                             # back waist
shrink += 0.004 * sstep(1.08, 1.18, P[:, 1]) * (1 - sstep(1.40, 1.47, P[:, 1])) \
    * sstep(0.04, 0.09, P[:, 2])                               # chest front
shrink[P[:, 1] > 1.42] = 0
shrink[(P[:, 1] < 0.95) & (np.abs(P[:, 0]) > 0.19)] = 0
skin["P"] = P - N * shrink[:, None]
print("skin extra shrink max mm", round(float(shrink.max()) * 1000, 1))

# thumb opposition: rotate thumb-weighted verts about thumb base
P = skin["P"]
for s, sg in (("1", 1.0), ("-1", -1.0)):
    tw = np.zeros(len(P))
    for k in range(4):
        tw += np.where(np.isin(skin["J"][:, k],
                               [JI["thumb1" + s], JI["thumb2" + s]]),
                       skin["W"][:, k], 0)
    sel = tw > 0.45
    base = np.array(JPOS["thumb1" + s])
    tip = P[sel][np.argmin(P[sel][:, 1])]
    cur = tip - base; cur /= np.linalg.norm(cur)
    des = np.array([-sg * 0.10, -0.88, 0.46]); des /= np.linalg.norm(des)
    ax = np.cross(cur, des); ang = math.asin(min(1.0, np.linalg.norm(ax)))
    ax /= max(np.linalg.norm(ax), 1e-9)
    w = np.clip(tw * 1.6, 0, 1) ** 1.5
    rel = P - base
    rot = (rel * math.cos(ang) + np.cross(ax, rel) * math.sin(ang) +
           ax * (rel @ ax)[:, None] * (1 - math.cos(ang)))
    P = P * (1 - w[:, None]) + (base + rot) * w[:, None]
    tip2 = P[sel][np.argmin(P[sel][:, 1])]
    print("thumb", s, "tip before", tip.round(3), "after", tip2.round(3))
skin["P"] = P

gar = meshes["Continuous garment"]
P, F = gar["P"], gar["F"]
gar["P"] = taubin(P, F, np.ones(len(P), bool), iters=3)
P = gar["P"]
N = smooth_normals(P, F, 180)
P = P + N * 0.002                                    # smoothing offset back
# shoulder cap deflate (garment, not just shell): pull toward torso
w = sstep(1.32, 1.44, P[:, 1]) * sstep(0.09, 0.19, np.abs(P[:, 0]))
tgt = np.stack([np.sign(P[:, 0]) * 0.155,
                np.minimum(P[:, 1], 1.44), P[:, 2] * 0.82], 1)
P = P * (1 - 0.20 * w[:, None]) + tgt * (0.20 * w[:, None])
# collar lower + pull to neck axis
w = sstep(1.455, 1.52, P[:, 1])
P[:, 0] *= (1 - 0.30 * w); P[:, 2] = P[:, 2] * (1 - 0.30 * w) + 0.008 * w
P[:, 1] -= 0.010 * w
# elbow sleeve shrink toward elbow joint
for s in ("1", "-1"):
    c = np.array(JPOS["lower_arm" + s])
    d = np.linalg.norm(P - c, axis=1)
    w = 0.16 * (1 - sstep(0.06, 0.16, d))
    P = P * (1 - w[:, None]) + c * w[:, None]
gar["P"] = P
print("garment bbox y max", round(float(P[:, 1].max()), 3),
      "x max", round(float(np.abs(P[:, 0]).max()), 3))

# ---------- 2+3: armor pieces ----------
for s, sg in (("1", 1), ("-1", -1)):
    sh = meshes["Shoulder shell " + s]
    C = np.array([sg * 0.215, 1.455, 0.01])
    sh["P"] = C + (sh["P"] - C) * np.array([0.80, 0.70, 0.82])
    sh["P"][:, 1] -= 0.014
    sh["P"][:, 0] -= sg * 0.008
    print("shoulder", s, "top", round(float(sh["P"][:, 1].max()), 3),
          "outer", round(float(np.abs(sh["P"][:, 0]).max()), 3))
    cp = meshes["Chest plate " + s]
    P = cp["P"]
    P[:, 0] *= 0.97
    P[:, 1] -= 0.012 * sstep(1.36, 1.44, P[:, 1])    # top edge off neck
    P[:, 2] += 0.003
    cp["P"] = P
    va = meshes["Forearm vambrace " + s]
    P = va["P"]
    a = np.array(JPOS["lower_arm" + s]); b = np.array(JPOS["hand" + s])
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    axis_pt = a + np.outer(t, ab)
    radial = 0.93 - 0.10 * (1 - sstep(0.0, 0.35, t))  # elbow end tighter
    va["P"] = axis_pt + (P - axis_pt) * radial[:, None]

# ---------- 5: survivor detail meshes ----------
def rigid(P, F, UV, bone):
    n = len(P)
    return {"P": np.array(P, float), "F": np.array(F, np.int64),
            "UV": np.array(UV, float), "COL": np.ones((n, 3)),
            "J": np.tile([JI[bone], 0, 0, 0], (n, 1)),
            "W": np.tile([1.0, 0, 0, 0], (n, 1))}

def box(center, size, bone, rot=(0, 0, 0)):
    cx, cy, cz = center; sx, sy, sz = [v / 2 for v in size]
    vs = [(x, y, z) for z in (-sz, sz) for y in (-sy, sy) for x in (-sx, sx)]
    fs = [[0, 1, 3], [0, 3, 2], [4, 6, 7], [4, 7, 5], [0, 4, 5], [0, 5, 1],
          [2, 3, 7], [2, 7, 6], [0, 2, 6], [0, 6, 4], [1, 5, 7], [1, 7, 3]]
    R = np.eye(3)
    for ang, ax in zip(rot, range(3)):
        c, sn = math.cos(ang), math.sin(ang)
        M = np.eye(3); i, j = [(1, 2), (2, 0), (0, 1)][ax]
        M[i, i], M[j, j], M[i, j], M[j, i] = c, c, -sn, sn
        R = M @ R
    P = np.array(vs) @ R.T + np.array(center)
    UV = np.array([(v[0] / size[0] + .5, v[1] / size[1] + .5) for v in vs])
    return rigid(P, fs, UV, bone)

def merge(parts):
    P, F, UV, COL, J, W = [], [], [], [], [], []
    off = 0
    for p in parts:
        P.append(p["P"]); F.append(p["F"] + off); UV.append(p["UV"])
        COL.append(p["COL"]); J.append(p["J"]); W.append(p["W"])
        off += len(p["P"])
    return {"P": np.concatenate(P), "F": np.concatenate(F),
            "UV": np.concatenate(UV), "COL": np.concatenate(COL),
            "J": np.concatenate(J), "W": np.concatenate(W)}

def band(center, axis, radius, width, bone, seg=10, squash=1.0):
    """Open cylinder band (cloth wrap); material double-sided."""
    axis = np.array(axis, float); axis /= np.linalg.norm(axis)
    u = np.cross(axis, [0, 0, 1])
    if np.linalg.norm(u) < 0.1:
        u = np.cross(axis, [1, 0, 0])
    u /= np.linalg.norm(u); v = np.cross(axis, u)
    P, UV, F = [], [], []
    for k, h in enumerate((-width / 2, width / 2)):
        for i in range(seg + 1):
            th = 2 * math.pi * i / seg
            P.append(np.array(center) + axis * h +
                     radius * (math.cos(th) * u + squash * math.sin(th) * v))
            UV.append((i / seg * 2, k))
    for i in range(seg):
        a, b = i, i + 1
        F += [[a, b, a + seg + 1], [b, b + seg + 1, a + seg + 1]]
    return rigid(P, F, UV, bone)

def torus(center, axis, R, r, bone, seg=12, tube=5, squash_y=1.0):
    axis = np.array(axis, float); axis /= np.linalg.norm(axis)
    u = np.cross(axis, [0, 0, 1])
    if np.linalg.norm(u) < 0.1:
        u = np.cross(axis, [1, 0, 0])
    u /= np.linalg.norm(u); v = np.cross(axis, u)
    P, UV, F = [], [], []
    for i in range(seg + 1):
        th = 2 * math.pi * i / seg
        c = np.array(center) + R * (math.cos(th) * u + squash_y * math.sin(th) * v)
        radial = math.cos(th) * u + math.sin(th) * v
        for j in range(tube + 1):
            ph = 2 * math.pi * j / tube
            P.append(c + r * (math.cos(ph) * radial + math.sin(ph) * axis))
            UV.append((i / seg * 3, j / tube))
    for i in range(seg):
        for j in range(tube):
            a = i * (tube + 1) + j; b = a + tube + 1
            F += [[a, b, a + 1], [b, b + 1, a + 1]]
    return rigid(P, F, UV, bone)

def cyl_between(a, b, radius, bone, seg=10):
    a, b = np.array(a, float), np.array(b, float)
    axis = b - a; L = np.linalg.norm(axis); axis /= L
    u = np.cross(axis, [0, 0, 1])
    if np.linalg.norm(u) < 0.1:
        u = np.cross(axis, [1, 0, 0])
    u /= np.linalg.norm(u); v = np.cross(axis, u)
    P, UV, F = [], [], []
    for k, c in enumerate((a, b)):
        for i in range(seg + 1):
            th = 2 * math.pi * i / seg
            P.append(c + radius * (math.cos(th) * u + math.sin(th) * v))
            UV.append((i / seg * 2, k * L * 3))
    for i in range(seg):
        F += [[i, i + 1, i + seg + 1], [i + 1, i + seg + 2, i + seg + 1]]
    for k, c in enumerate((a, b)):
        ci = len(P); P.append(c); UV.append((0.5, k))
        for i in range(seg):
            F.append([ci, k * (seg + 1) + i + 1, k * (seg + 1) + i] if k == 0
                     else [ci, k * (seg + 1) + i, k * (seg + 1) + i + 1])
    return rigid(P, F, UV, bone)

details = {}
# scarf ring at neck (survivor, hides collar/neck junction)
details["Scarf wrap"] = torus((0, 1.475, 0.012), (0, 1, 0.12), 0.082, 0.030,
                              "chest", seg=11, tube=5, squash_y=0.92)
# diagonal chest strap front+back (segments follow torso ellipse)
strap_parts = []
for i in range(7):
    t = i / 6
    x = -0.155 + 0.32 * t; y = 1.425 - 0.335 * t
    z = 0.168 + 0.045 * math.sin(math.pi * t)
    strap_parts.append(box((x, y, z), (0.085, 0.052, 0.016), "chest",
                           rot=(0.10, -0.25 * (t - .5), -0.81)))
for i in range(6):
    t = i / 5
    x = 0.155 - 0.32 * t; y = 1.425 - 0.335 * t
    z = -0.152 - 0.035 * math.sin(math.pi * t)
    strap_parts.append(box((x, y, z), (0.085, 0.052, 0.016), "chest",
                           rot=(-0.10, 0.25 * (t - .5), 0.81)))
details["Strap chest"] = merge(strap_parts)
details["Buckle steel"] = merge([
    box((0.005, 1.255, 0.222), (0.062, 0.072, 0.018), "chest", rot=(0.08, 0, -0.81)),
    box((0, 1.015, 0.175), (0.070, 0.052, 0.020), "pelvis"),
    torus((-0.175, 1.06, 0.10), (0.3, 0.2, 1), 0.030, 0.007, "pelvis", seg=7, tube=4),
])
details["Pouch leather"] = merge([
    box((-0.155, 0.965, 0.115), (0.105, 0.125, 0.055), "pelvis", rot=(0, 0.35, 0.05)),
    box((0.165, 0.975, 0.085), (0.095, 0.115, 0.050), "pelvis", rot=(0, -0.45, -0.04)),
    box((-0.155, 1.035, 0.125), (0.110, 0.035, 0.060), "pelvis", rot=(0, 0.35, 0.05)),
])
# bedroll on back + two straps
details["Bedroll wrap"] = merge([
    cyl_between((-0.17, 1.335, -0.185), (0.17, 1.335, -0.185), 0.062, "chest", seg=10),
    band((-0.10, 1.335, -0.185), (1, 0, 0), 0.066, 0.028, "chest", seg=10),
    band((0.10, 1.335, -0.185), (1, 0, 0), 0.066, 0.028, "chest", seg=10),
])
for s, sg in (("1", 1), ("-1", -1)):
    el = np.array(JPOS["lower_arm" + s]); wr = np.array(JPOS["hand" + s])
    axis = wr - el
    wraps = []
    for t, r in ((0.30, 0.052), (0.52, 0.049), (0.74, 0.046)):
        wraps.append(band(el + axis * t, axis, r, 0.052,
                          "lower_arm" + s, seg=10))
    details["Wrap forearm" + s] = merge(wraps)
    details["Wrap wrist" + s] = band(el + axis * 0.94, axis, 0.042, 0.050,
                                     "lower_arm" + s, seg=10)
    kn = np.array(JPOS["shin" + s]); ft = np.array(JPOS["foot" + s])
    saxis = ft - kn
    details["Wrap shin" + s] = merge([
        band(kn + saxis * t, saxis, r, 0.058, "shin" + s, seg=10)
        for t, r in ((0.42, 0.066), (0.66, 0.059))])
    details["Pad knee" + s] = box((sg * 0.115, 0.505, 0.085),
                                  (0.105, 0.125, 0.030), "shin" + s,
                                  rot=(0.12, 0, 0))
details["Patch thigh"] = box((0.145, 0.72, 0.105), (0.095, 0.120, 0.014),
                             "thigh1", rot=(0.05, -0.30, 0.08))
for k, v in details.items():
    print("detail", k, "tri", len(v["F"]))
meshes.update(details)
total = sum(len(v["F"]) for v in meshes.values())
print("TOTAL tri", total)
assert total <= 10000, total

# ---------- write GLB (skeleton/IBM/nodes preserved, meshes appended) ----------
CREASE = {"Skin body": 180, "Continuous garment": 180, "Hair": 180,
          "Eyes": 180, "Scarf wrap": 180, "Bedroll wrap": 120}
buf2 = bytearray(); views = []; accessors = []
def add_acc(data, comp, typ, count, minv=None, maxv=None):
    while len(buf2) % 4:
        buf2.append(0)
    off = len(buf2); buf2.extend(data)
    views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data)})
    a = {"bufferView": len(views) - 1, "componentType": comp,
         "count": count, "type": typ}
    if minv is not None:
        a["min"] = minv; a["max"] = maxv
    accessors.append(a)
    return len(accessors) - 1

# IBM accessor copied verbatim from original
ibm_i = g["skins"][0]["inverseBindMatrices"]
ibm = acc_data(g, buf, ibm_i)
ibm_acc = add_acc(ibm.astype("<f4").tobytes(), 5126, "MAT4", len(ibm))
new_meshes = []
for name, m in meshes.items():
    P, F = m["P"], m["F"]
    N = smooth_normals(P, F, CREASE.get(name, 55))
    attrs = {
        "POSITION": add_acc(P.astype("<f4").tobytes(), 5126, "VEC3", len(P),
                            P.min(0).tolist(), P.max(0).tolist()),
        "NORMAL": add_acc(N.astype("<f4").tobytes(), 5126, "VEC3", len(P)),
        "TEXCOORD_0": add_acc(m["UV"].astype("<f4").tobytes(), 5126, "VEC2", len(P)),
        "COLOR_0": add_acc(m["COL"].astype("<f4").tobytes(), 5126, "VEC3", len(P)),
        "JOINTS_0": add_acc(m["J"].astype(np.uint8).tobytes(), 5121, "VEC4", len(P)),
        "WEIGHTS_0": add_acc(m["W"].astype("<f4").tobytes(), 5126, "VEC4", len(P)),
    }
    idx = add_acc(F.astype("<u4").tobytes(), 5125, "SCALAR", F.size)
    new_meshes.append({"name": name, "primitives": [
        {"attributes": attrs, "indices": idx, "material": 0}]})
nodes = g["nodes"]
# rebuild mesh nodes: keep joint nodes (first 45) + rig root, re-add meshes
joint_nodes = nodes[:45]
mesh_nodes = []
all_nodes = list(joint_nodes)
for i, name in enumerate(meshes):
    all_nodes.append({"name": name, "mesh": i, "skin": 0})
    mesh_nodes.append(len(all_nodes) - 1)
all_nodes.append({"name": "BodyRig_v3male", "children": mesh_nodes + [0]})
g2 = {"asset": {"version": "2.0",
                "generator": "make_character_v3.py + polish_character_v3.py"},
      "scene": 0, "scenes": [{"name": "Scene", "nodes": [len(all_nodes) - 1]}],
      "nodes": all_nodes, "meshes": new_meshes,
      "materials": g["materials"],
      "skins": [{"name": "BodyRig_v3male", "inverseBindMatrices": ibm_acc,
                 "joints": list(range(45)), "skeleton": 0}],
      "accessors": accessors, "bufferViews": views,
      "buffers": [{"byteLength": len(buf2)}]}
js = json.dumps(g2).encode()
while len(js) % 4:
    js += b" "
while len(buf2) % 4:
    buf2.append(0)
with open(GLB, "wb") as fh:
    fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(buf2)))
    fh.write(struct.pack("<II", len(js), 0x4E4F534A)); fh.write(js)
    fh.write(struct.pack("<II", len(buf2), 0x004E4942)); fh.write(buf2)
print("wrote", GLB, os.path.getsize(GLB))

# ---------- 6: real CC0-derived textures ----------
def load_tex(name):
    return Image.open(os.path.join(ROOT, "assets", "pbr", name)).convert("RGB")

def flatten_normal(img, k):
    a = np.asarray(img).astype(np.float32)
    a = a * k + np.array([128, 128, 255], np.float32) * (1 - k)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))

# skin: leather pore structure, near-white so vertex colour carries tone
ld = load_tex("leather_diffuse.jpg").resize((1024, 1024))
ld = ld.filter(ImageFilter.GaussianBlur(1.2))
a = np.asarray(ld).astype(np.float32)
lum = a.mean(2, keepdims=True)
a = 248 + (lum - lum.mean()) * 0.30          # real pore variation, low contrast
a = np.repeat(a, 3, axis=2)
a *= np.array([1.0, 0.985, 0.965], np.float32)
skin_diff = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
skin_norm = flatten_normal(load_tex("leather_normal.jpg").resize((1024, 1024))
                           .filter(ImageFilter.GaussianBlur(1.0)), 0.38)
lr = np.asarray(load_tex("leather_rough.jpg").resize((1024, 1024)))[:, :, 0]
orm = np.stack([np.full_like(lr, 242),
                np.clip(118 + (lr.astype(np.float32) - 128) * 0.35, 90, 175),
                np.zeros_like(lr)], -1)
skin_orm = Image.fromarray(orm.astype(np.uint8))
for suffix, img in (("diffuse", skin_diff), ("normal", skin_norm),
                    ("orm", skin_orm)):
    p = os.path.join(ROOT, "assets", "pbr", "skin", f"skin_v3male_{suffix}.png")
    img.save(p); print("wrote", p)

os.makedirs(os.path.join(ROOT, "assets", "pbr", "charv3"), exist_ok=True)
# strap: leather + stitch rows + worn edge darkening
sd = load_tex("leather_diffuse.jpg").resize((512, 512))
sd = ImageEnhance.Color(sd).enhance(0.75)
sd = ImageEnhance.Brightness(sd).enhance(0.82)
dr = ImageDraw.Draw(sd)
for yy in (26, 512 - 34):
    for xx in range(8, 512, 34):
        dr.line([(xx, yy), (xx + 19, yy)], fill=(196, 172, 128), width=5)
        dr.line([(xx, yy + 3), (xx + 19, yy + 3)], fill=(90, 70, 48), width=2)
for yy in (0, 512 - 10):
    dr.rectangle([0, yy, 512, yy + 10], fill=(52, 40, 30))
sn = flatten_normal(load_tex("leather_normal.jpg").resize((512, 512)), 0.75)
so = load_tex("leather_orm.png").resize((512, 512)) \
    if os.path.exists(os.path.join(ROOT, "assets/pbr/leather_orm.png")) else None
for suffix, img in (("diffuse", sd), ("normal", sn), ("orm", so)):
    if img is None:
        continue
    ext = "png" if suffix == "orm" else "jpg"  # ORM 无损通道, 其余 JPG 控包体
    p = os.path.join(ROOT, "assets", "pbr", "charv3", f"strap_{suffix}.{ext}")
    img.save(p, quality=88) if ext == "jpg" else img.save(p)
    print("wrote", p)
# wrap cloth: denim fabric + fray stripes + patch band
wd = load_tex("fabric_diffuse.jpg").resize((512, 512))
wd = ImageEnhance.Color(wd).enhance(0.55)
wd = ImageEnhance.Brightness(wd).enhance(0.9)
dr = ImageDraw.Draw(wd)
for yy in range(0, 512, 128):
    dr.rectangle([0, yy, 512, yy + 7], fill=(86, 80, 66))
    for xx in range(4, 512, 26):
        dr.line([(xx, yy + 12), (xx + 14, yy + 12)], fill=(140, 128, 102), width=3)
dr.rectangle([300, 150, 470, 330], fill=(96, 82, 60))
for xx in range(306, 466, 24):
    dr.line([(xx, 158), (xx + 13, 158)], fill=(190, 170, 128), width=3)
    dr.line([(xx, 320), (xx + 13, 320)], fill=(190, 170, 128), width=3)
wn = flatten_normal(load_tex("fabric_normal.jpg").resize((512, 512)), 0.6)
wo = load_tex("fabric_orm.png").resize((512, 512))
for suffix, img in (("diffuse", wd), ("normal", wn), ("orm", wo)):
    ext = "png" if suffix == "orm" else "jpg"
    p = os.path.join(ROOT, "assets", "pbr", "charv3", f"wrap_{suffix}.{ext}")
    img.save(p, quality=88) if ext == "jpg" else img.save(p)
    print("wrote", p)
print("polish done")
