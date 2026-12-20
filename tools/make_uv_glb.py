#!/usr/bin/env python3
"""给 WastelandWarrior.glb 生成平面投影 UV -> WastelandWarrior_uv.glb
原模型无 TEXCOORD_0, 贴图只能采单像素。按网格部位做前投影 UV:
- 胸甲/腹甲: 映射到装备贴图中央甲片区 (左右两片拼成完整胸甲图)
- 肩甲/臂甲/胫甲/腿甲/头盔/面罩: 各自包围盒归一化映射贴图主体区
- 连续服装/靴/腰带: 世界尺度平铺 UV (统一纹素密度)
"""
import struct, json, copy

SRC = "assets/models/WastelandWarrior.glb"
DST = "assets/models/WastelandWarrior_uv.glb"

data = open(SRC, "rb").read()
jlen = struct.unpack("<I", data[12:16])[0]
g = json.loads(data[20:20+jlen])
off = 20 + jlen
blen = struct.unpack("<I", data[off:off+4])[0]
binbuf = bytearray(data[off+8:off+8+blen])

def acc_data(ai):
    a = g["accessors"][ai]
    bv = g["bufferViews"][a["bufferView"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    ncomp = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
    fmt = {5126:"f",5123:"H",5125:"I",5121:"B"}[a["componentType"]]
    stride = bv.get("byteStride", struct.calcsize(fmt)*ncomp)
    out = []
    for i in range(a["count"]):
        out.append(struct.unpack_from("<"+fmt*ncomp, binbuf, start+i*stride))
    return out

# 部位 UV 规则: name 前缀 -> (模式, u0,u1,v0,v1, 合并包围盒 or None)
# 模式 norm: 按包围盒归一化映射到贴图区; tile: 世界尺度平铺
RULES = [
    ("Chest plate",       ("norm", 0.20, 0.80, 0.24, 0.56, (-0.19,0.19,1.25,1.43))),
    ("Abdominal segment", ("norm", 0.30, 0.70, 0.56, 0.72, (-0.12,0.12,1.06,1.23))),
    ("Shoulder shell",    ("norm", 0.08, 0.92, 0.10, 0.62, None)),
    ("Forearm vambrace",  ("norm", 0.15, 0.85, 0.08, 0.92, None)),
    ("Shin guard",        ("norm", 0.20, 0.80, 0.15, 0.85, None)),
    ("Thigh armor",       ("norm", 0.20, 0.80, 0.15, 0.85, None)),
    ("Fitted helmet",     ("norm", 0.18, 0.82, 0.08, 0.80, None)),
    ("Angular mask",      ("norm", 0.20, 0.80, 0.25, 0.85, None)),
    ("Hip pouch",         ("norm", 0.25, 0.75, 0.25, 0.75, None)),
]
def rule_for(name):
    for pre, r in RULES:
        if name.startswith(pre):
            return r
    return ("tile", 2.4)  # 每米 2.4 次平铺

new_views = []
for node in g["nodes"]:
    if "mesh" not in node:
        continue
    name = node.get("name", "")
    rule = rule_for(name)
    for prim in g["meshes"][node["mesh"]]["primitives"]:
        pos = acc_data(prim["attributes"]["POSITION"])
        if rule[0] == "norm":
            _, u0, u1, v0, v1, bbox = rule
            if bbox is None:
                xs = [p[0] for p in pos]; ys = [p[1] for p in pos]
                bbox = (min(xs), max(xs), min(ys), max(ys))
            bx0, bx1, by0, by1 = bbox
            uvs = []
            for x, y, z in pos:
                tu = (x-bx0)/max(bx1-bx0, 1e-6)
                tv = (y-by0)/max(by1-by0, 1e-6)
                uvs.append((u0+(u1-u0)*tu, v1-(v1-v0)*tv))
        else:
            s = rule[1]
            uvs = [((p[0]+p[2]*0.35)*s, p[1]*s) for p in pos]
        raw = b"".join(struct.pack("<ff", u, v) for u, v in uvs)
        while len(binbuf) % 4:
            binbuf.append(0)
        view_off = len(binbuf)
        binbuf += raw
        g["bufferViews"].append({"buffer":0, "byteOffset":view_off, "byteLength":len(raw)})
        g["accessors"].append({
            "bufferView": len(g["bufferViews"])-1, "componentType": 5126,
            "count": len(uvs), "type": "VEC2",
            "min": [min(u for u,_ in uvs), min(v for _,v in uvs)],
            "max": [max(u for u,_ in uvs), max(v for _,v in uvs)],
        })
        prim["attributes"]["TEXCOORD_0"] = len(g["accessors"])-1

g["buffers"][0]["byteLength"] = len(binbuf)
js = json.dumps(g).encode()
js += b" " * ((4 - len(js) % 4) % 4)
binpad = bytes(binbuf) + b"\x00" * ((4 - len(binbuf) % 4) % 4)
out = b"glTF" + struct.pack("<II", 2, 12+8+len(js)+8+len(binpad))
out += struct.pack("<I", len(js)) + b"JSON" + js
out += struct.pack("<I", len(binpad)) + b"BIN\x00" + binpad
open(DST, "wb").write(out)
print("wrote", DST, len(out))
