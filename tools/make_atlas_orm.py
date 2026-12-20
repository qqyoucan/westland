#!/usr/bin/env python3
"""ORM 打包 + 角色 atlas 生成 (任务B, 2026-12-20).

1) assets/pbr/<cat>_orm.png: R=AO G=rough B=metal, 无损 PNG (512)。
   源 ao/rough/metal 为 512 灰度 JPG; PNG 只保证此后不再有损,
   不能恢复 JPG 已丢的信息 (如实标注)。金属掩膜从此不走 JPG。
2) assets/pbr/atlas/atlas_<role>_diffuse.png (1024, player/enemy/npc):
   用现有 CC0 素材按部位区域拼, 势力 tint 烘进 diffuse。
   atlas_normal.png / atlas_orm.png 三角色共用同一布局 (tint 不影响
   normal/ORM, 不重复存三份)。
3) scripts/atlas_layout.gd: 每部位 uv1_scale/uv1_offset 常量表。
   部位原始 UV 有界 (norm 投影) -> 映射进 atlas 子区域; 子区域像素
   尺寸 = 部位世界尺寸 * TARGET_TEX_PER_M, 故各部位 texel 密度
   统一且各向异性 (uv/m x 与 y 差数倍) 被子区域宽高比纠正。
   连续服装 (Continuous) 是世界尺度平铺 UV (u -1.38..3.72,
   v 0.29..3.72, 2.4/m), 进 atlas 区域会毁掉 repeat 且密度崩塌,
   故保留 fabric 平铺材质 + fabric_orm.png, uv1_scale 按同一目标
   密度换算 (见 visual_adapter.gd)。
"""
import json
import os
import struct

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PBR = os.path.join(ROOT, "assets", "pbr")
ATLAS_DIR = os.path.join(PBR, "atlas")
CATS = ["painted_metal", "bare_steel", "leather", "fabric", "concrete",
        "concrete_layers", "rusty_metal", "shutter_rust", "worn_asphalt",
        "wood", "rubber"]
TARGET = 1500.0  # texels / metre, atlas 部位统一目标密度
ATLAS = 1024
GUTTER = 8  # 采样内缩, 防 mip 跨区域渗色 (接缝)

# 区域: name -> (x, y, w, h, source_cat)
REGIONS = {
    "paint":   (0,   0,   448, 512, "painted_metal"),
    "helm":    (448, 0,   288, 512, "painted_metal"),
    "steel":   (736, 0,   288, 512, "bare_steel"),
    "leather": (0,   512, 256, 256, "leather"),
    "rubber":  (256, 512, 256, 512, "rubber"),
    "cloth":   (512, 512, 320, 320, "fabric"),
    "visor":   (832, 512, 192, 192, "bare_steel"),
    "spare":   (512, 832, 512, 192, "fabric"),  # 未采样, 填 fabric 防黑边渗入
}
# 势力 tint (与 visual_adapter.gd ROLE_TINT 一致, 烘进 atlas diffuse)
ROLE_TINT = {
    "player": {"paint": (0.55, 0.66, 0.84), "cloth": (0.52, 0.58, 0.66),
               "leather": (0.52, 0.45, 0.40)},
    "npc":    {"paint": (0.78, 0.56, 0.38), "cloth": (0.66, 0.62, 0.48),
               "leather": (0.66, 0.54, 0.42)},
    "enemy":  {"paint": (0.72, 0.40, 0.32), "cloth": (0.64, 0.48, 0.40),
               "leather": (0.56, 0.40, 0.34)},
}


def region_tint(role, region):
    t = ROLE_TINT[role]
    if region == "paint":
        return t["paint"]
    if region == "helm":
        return tuple(c * 0.82 for c in t["paint"])  # darkened(0.18) 近似
    if region == "steel":
        return tuple(p + (w - p) * 0.72
                     for p, w in zip(t["paint"], (0.95, 0.96, 0.98)))
    if region in ("leather",):
        return t["leather"]
    if region in ("cloth", "spare"):
        # 配件布 tint (visual_adapter _add_role_accessories)
        return (0.80, 0.72, 0.55) if role == "npc" else \
            (0.62, 0.42, 0.36) if role == "enemy" else t["cloth"]
    if region == "rubber":
        return (0.30, 0.30, 0.29)
    if region == "visor":
        return (0.16, 0.17, 0.19)
    return (1, 1, 1)


def crop_wrap(img, x, y, w, h):
    """从可平铺源图按 (x,y) 环绕裁剪 w*h (原生分辨率, 不缩放)。"""
    sw, sh = img.size
    out = Image.new(img.mode, (w, h))
    for dy in range(0, h, sh):
        for dx in range(0, w, sw):
            tile = Image.new(img.mode, (sw, sh))
            tile.paste(img, (0, 0))
            # 环绕偏移: 把源图滚动到裁剪起点
            rolled = Image.new(img.mode, (sw, sh))
            rolled.paste(img, (-x % sw, -y % sh))
            rolled.paste(img, (-x % sw - sw, -y % sh))
            rolled.paste(img, (-x % sw, -y % sh - sh))
            rolled.paste(img, (-x % sw - sw, -y % sh - sh))
            out.paste(rolled, (dx, dy))
    return out


def tint_img(img, tint):
    lut = []
    for c in tint:
        lut += [min(255, round(i * c)) for i in range(256)]
    return img.point(lut)


def make_orm():
    os.makedirs(ATLAS_DIR, exist_ok=True)
    for cat in CATS:
        ao = Image.open(os.path.join(PBR, cat + "_ao.jpg")).convert("L")
        rough = Image.open(os.path.join(PBR, cat + "_rough.jpg")).convert("L")
        metal = Image.open(os.path.join(PBR, cat + "_metal.jpg")).convert("L")
        assert ao.size == rough.size == metal.size == (512, 512), cat
        orm = Image.merge("RGB", (ao, rough, metal))  # R=AO G=rough B=metal
        path = os.path.join(PBR, cat + "_orm.png")
        orm.save(path, optimize=True)
        # 无损校验: 读回逐通道比对
        back = Image.open(path).convert("RGB")
        assert list(back.getdata()) == list(orm.getdata()), cat
        print("orm", cat, os.path.getsize(path), "bytes, lossless verified")


def make_atlas():
    for role in ROLE_TINT:
        atlas = Image.new("RGB", (ATLAS, ATLAS), (24, 24, 24))
        for name, (x, y, w, h, cat) in REGIONS.items():
            src = Image.open(os.path.join(PBR, cat + "_diffuse.jpg")).convert("RGB")
            # 区域含 gutter 外扩绘制 (环绕裁剪), 采样内缩 GUTTER
            piece = crop_wrap(src, x, y, w, h)
            atlas.paste(tint_img(piece, region_tint(role, name)), (x, y))
        path = os.path.join(ATLAS_DIR, "atlas_%s_diffuse.png" % role)
        atlas.save(path, optimize=True)
        print("atlas diffuse", role, os.path.getsize(path))
    # normal / ORM 共用布局
    normal = Image.new("RGB", (ATLAS, ATLAS), (128, 128, 255))
    orm_atlas = Image.new("RGB", (ATLAS, ATLAS), (255, 255, 0))
    for name, (x, y, w, h, cat) in REGIONS.items():
        nsrc = Image.open(os.path.join(PBR, cat + "_normal.jpg")).convert("RGB")
        normal.paste(crop_wrap(nsrc, x, y, w, h), (x, y))
        osrc = Image.open(os.path.join(PBR, cat + "_orm.png")).convert("RGB")
        # ORM 源 512, 区域坐标/2 环绕裁剪后放大 2x (数据图, 有效密度减半)
        piece = crop_wrap(osrc, x // 2, y // 2, w // 2, h // 2)
        orm_atlas.paste(piece.resize((w, h), Image.BILINEAR), (x, y))
    normal.save(os.path.join(ATLAS_DIR, "atlas_normal.png"), optimize=True)
    orm_atlas.save(os.path.join(ATLAS_DIR, "atlas_orm.png"), optimize=True)
    print("atlas normal/orm", os.path.getsize(os.path.join(ATLAS_DIR, "atlas_normal.png")),
          os.path.getsize(os.path.join(ATLAS_DIR, "atlas_orm.png")))


def glb_parts():
    """读 WastelandWarrior_uv.glb 每部位世界尺寸与 UV 范围。"""
    fn = os.path.join(ROOT, "assets", "models", "WastelandWarrior_uv.glb")
    data = open(fn, "rb").read()
    clen = struct.unpack("<I", data[12:16])[0]
    js = json.loads(data[20:20 + clen])
    parts = {}
    for node in js["nodes"]:
        if "mesh" not in node:
            continue
        prim = js["meshes"][node["mesh"]]["primitives"][0]
        pos = js["accessors"][prim["attributes"]["POSITION"]]
        uv = js["accessors"][prim["attributes"]["TEXCOORD_0"]]
        # 保留每个节点名: 左右件 UV 范围不同 (如 Chest plate -1/1),
        # 共用一份 transform 会把右件映射出区域, 必须逐件算。
        parts[node["name"]] = {
            "world": [pos["max"][i] - pos["min"][i] for i in range(3)],
            "uv_min": uv["min"], "uv_max": uv["max"],
        }
    return parts


# 部位 -> (atlas 区域, metallic 标量) ; metallic 与旧 _equip_material 一致
PART_REGION = {
    "Chest plate": ("paint", 0.9),
    "Abdominal segment": ("paint", 0.9),
    "Shoulder shell": ("paint", 0.9),
    "Shin guard": ("paint", 0.9),
    "Thigh armor": ("paint", 0.9),
    "Fitted helmet shell": ("helm", 0.9),
    "Forearm vambrace": ("steel", 0.85),
    "Chest trim": ("steel", 0.85),
    "Shin marking": ("steel", 0.85),
    "Belt buckle": ("steel", 0.85),
    "Angular mask": ("leather", 0.0),
    "Utility belt": ("leather", 0.0),
    "Hip pouch": ("leather", 0.0),
    "Boot ankle": ("rubber", 0.0),
    "Recessed visor": ("visor", 0.6),
}


def make_layout():
    parts = glb_parts()
    rows = {}
    for part, p in parts.items():
        base = part.replace(" -1", "").replace(" 1", "").split(".")[0].strip()
        if base not in PART_REGION:
            continue
        region, metallic = PART_REGION[base]
        rx, ry, rw, rh, _cat = REGIONS[region]
        # 子区域: 世界宽高 * TARGET, 钳制在区域内缩 GUTTER 内, 居中
        sw = min(p["world"][0] * TARGET, rw - 2 * GUTTER)
        sh = min(p["world"][1] * TARGET, rh - 2 * GUTTER)
        sx = rx + (rw - sw) / 2.0
        sy = ry + (rh - sh) / 2.0
        umin, vmin = p["uv_min"]
        uspan = p["uv_max"][0] - umin
        vspan = p["uv_max"][1] - vmin
        # transformed = uv * scale + offset, 把 [umin,umax] 映射到子区域
        scale_u = (sw / ATLAS) / uspan
        scale_v = (sh / ATLAS) / vspan
        off_u = sx / ATLAS - umin * scale_u
        off_v = sy / ATLAS - vmin * scale_v
        rows[part] = {
            "region": region, "metallic": metallic,
            "world": [round(v, 3) for v in p["world"]],
            "uv_min": [round(v, 3) for v in p["uv_min"]],
            "uv_max": [round(v, 3) for v in p["uv_max"]],
            "subrect_px": [round(sx), round(sy), round(sw), round(sh)],
            "uv1_scale": [round(scale_u, 5), round(scale_v, 5)],
            "uv1_offset": [round(off_u, 5), round(off_v, 5)],
            "tex_per_m": [round(sw / p["world"][0]), round(sh / p["world"][1])],
            "raw_uv_per_m": [round(uspan / p["world"][0], 2),
                             round(vspan / p["world"][1], 2)],
        }
        print(part, rows[part])
    # 服装平铺: uv/m=2.4, fabric 1024, 目标密度 -> uv1_scale
    garment_scale = TARGET / (2.4 * 1024)
    layout = {"target_tex_per_m": TARGET, "regions": REGIONS,
              "parts": rows, "garment_uv1_scale": round(garment_scale, 4),
              "garment_raw_uv": parts["Continuous skinned garment mesh"]}
    with open(os.path.join(ATLAS_DIR, "atlas_layout.json"), "w") as f:
        json.dump(layout, f, indent=1, ensure_ascii=False)
    # 生成 GDScript 常量表 (单一数据源, 勿手改)
    lines = ["# 由 tools/make_atlas_orm.py 生成, 勿手改。",
             "# 部位 -> [uv1_scale.x, uv1_scale.y, uv1_offset.x, uv1_offset.y, metallic]",
             "# 子区域尺寸 = 世界尺寸 * %d tex/m (钳制于区域内), 密度统一。" % TARGET,
             "const PART_UV := {"]
    for part, r in rows.items():
        lines.append('\t"%s": [%s, %s, %s, %s, %s],' % (
            part, r["uv1_scale"][0], r["uv1_scale"][1],
            r["uv1_offset"][0], r["uv1_offset"][1], r["metallic"]))
    lines.append("}")
    lines.append("# 连续服装平铺 uv1_scale (目标密度 %d / (2.4 uv/m * 1024))" % TARGET)
    lines.append("const GARMENT_UV1_SCALE := %s" % round(garment_scale, 4))
    lines.append("# 配件布/暗钢区域变换 (Box/Cylinder 原始 UV 0..1 -> 区域内缩)")
    for acc, region, sub in (("cloth", "cloth", 304), ("steel", "steel", 192)):
        rx, ry, rw, rh, _c = REGIONS[region]
        # 布配件取近整区子块: 图案特征尺度接近旧平铺, 不粗粒化
        s = sub / ATLAS
        lines.append('const ACC_%s := [%s, %s, %s, %s]' % (
            acc.upper(), round(s, 5), round(s, 5),
            round((rx + (rw - sub) / 2) / ATLAS, 5),
            round((ry + (rh - sub) / 2) / ATLAS, 5)))
    with open(os.path.join(ROOT, "scripts", "atlas_layout.gd"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("garment uv1_scale", garment_scale)


if __name__ == "__main__":
    make_orm()
    make_atlas()
    make_layout()
