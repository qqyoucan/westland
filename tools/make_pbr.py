#!/usr/bin/env python3
"""程序化生成 tileable 1K PBR 素材 (Issue #8, v2026.12.20-pbr1)。

来源说明: 本脚本为本地自有程序化生成 (numpy/PIL, 固定种子可复现),
不是外部下载素材, 也不是 CC0 下载。Issue #8 评论中的外部下载链接
本轮未执行下载 (链接需 Hao 确认), 故以同类程序化素材替代。

每类输出 assets/pbr/<name>_{diffuse,normal,rough,ao,metal}.jpg
 diffuse 1024 sRGB q80 / normal 1024 OpenGL q85 / rough,ao,metal 512 线性灰度 q80
另输出 checker.jpg (UV 检查棋盘)。
无缝: 所有噪声为周期 value-noise, 线条绘制做 9 向 wrap, 法线用 wrap Sobel。
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "pbr")
rng_global = np.random.default_rng(20261220)


def periodic_noise(rng, cells_x, cells_y=None):
    """周期 value noise: 低分辨率随机网格 wrap 双线性上采样到 SxS。"""
    cells_y = cells_y or cells_x
    grid = rng.random((cells_y, cells_x)).astype(np.float32)
    ys = np.linspace(0, cells_y, S, endpoint=False)
    xs = np.linspace(0, cells_x, S, endpoint=False)
    y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
    fy = (ys - y0)[:, None]; fx = (xs - x0)[None, :]
    # smoothstep
    fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    g = grid
    top = g[np.ix_(y0 % cells_y, x0 % cells_x)] * (1 - fx) + \
        g[np.ix_(y0 % cells_y, (x0 + 1) % cells_x)] * fx
    bot = g[np.ix_((y0 + 1) % cells_y, x0 % cells_x)] * (1 - fx) + \
        g[np.ix_((y0 + 1) % cells_y, (x0 + 1) % cells_x)] * fx
    return (top * (1 - fy) + bot * fy).astype(np.float32)


def fbm(rng, base=4, octaves=5, gain=0.55):
    out = np.zeros((S, S), np.float32); amp = 1.0; tot = 0.0; c = base
    for _ in range(octaves):
        out += amp * periodic_noise(rng, c)
        tot += amp; amp *= gain; c *= 2
    return out / tot


def streaks(rng, vertical=True, cells_fast=96, cells_slow=3):
    if vertical:  # 沿 y 拉长: x 高频, y 低频
        return periodic_noise(rng, cells_fast, cells_slow)
    return periodic_noise(rng, cells_slow, cells_fast)


def speckle(rng, density=0.02, size=1):
    n = (S + size - 1) // size
    m = (rng.random((n, n)) < density).astype(np.float32)
    return np.repeat(np.repeat(m, size, 0), size, 1)[:S, :S]


def lines_mask(rng, n=40, length=(40, 300), width=1, angle_jitter=0.6,
               base_angle=0.0, wander=6):
    """随机折线/划痕 mask, 9 向 wrap 保证 tileable。"""
    img = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(img)
    for _ in range(n):
        x, y = rng.random() * S, rng.random() * S
        ang = base_angle + rng.normal(0, angle_jitter)
        ln = rng.uniform(*length)
        steps = max(2, int(ln / 14))
        pts = [(x, y)]
        for i in range(steps):
            ang += rng.normal(0, 0.08)
            x += np.cos(ang) * ln / steps + rng.normal(0, wander / steps)
            y += np.sin(ang) * ln / steps + rng.normal(0, wander / steps)
            pts.append((x, y))
        for ox in (-S, 0, S):
            for oy in (-S, 0, S):
                d.line([(px + ox, py + oy) for px, py in pts],
                       fill=255, width=width)
    return np.asarray(img, np.float32) / 255.0


def blur(a, r):
    im = Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    # wrap blur: pad wrap 后裁剪
    p = int(r * 3) + 1
    big = Image.fromarray(np.pad(np.asarray(im), p, mode="wrap"))
    big = big.filter(ImageFilter.GaussianBlur(r))
    return np.asarray(big, np.float32)[p:-p, p:-p] / 255.0


def mix(c1, c2, m):
    m = np.clip(m, 0, 1)[..., None]
    return np.array(c1, np.float32) * (1 - m) + np.array(c2, np.float32) * m


def shade(rgb, factor):
    return rgb * np.clip(factor, 0, 2)[..., None]


def normal_from_height(h, strength=2.0):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    # OpenGL: green up. 图像 y 向下, 故 ny = +gy 使凸起朝上亮
    nx, ny, nz = -gx, gy, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.stack([nx / ln, ny / ln, nz / ln], -1)
    return n * 0.5 + 0.5


def ao_from_height(h, strength=1.6):
    cavity = blur(h, 6) - h  # 凹陷处为正
    return np.clip(1.0 - cavity * strength, 0.35, 1.0)


def save(name, diffuse, height, rough, metal, n_strength=2.0):
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray((np.clip(diffuse, 0, 1) * 255).astype(np.uint8)).save(
        os.path.join(OUT, name + "_diffuse.jpg"), quality=80)
    nrm = normal_from_height(height, n_strength)
    Image.fromarray((np.clip(nrm, 0, 1) * 255).astype(np.uint8)).save(
        os.path.join(OUT, name + "_normal.jpg"), quality=85)
    for suffix, arr in (("rough", rough), ("ao", ao_from_height(height)),
                        ("metal", metal)):
        im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8))
        im.resize((512, 512), Image.LANCZOS).save(
            os.path.join(OUT, f"{name}_{suffix}.jpg"), quality=80)
    print("made", name)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- 各材质
def painted_metal(rng):
    mottle = fbm(rng, 4, 5)
    fine = fbm(rng, 64, 3)
    paint = mix((0.52, 0.53, 0.54), (0.66, 0.66, 0.65), mottle)
    paint = shade(paint, 0.92 + fine * 0.16)
    chip = smoothstep(0.68, 0.75, fbm(rng, 24, 4))  # 剥落斑块
    scratch = blur(lines_mask(rng, 90, (30, 260), 1, 1.2), 0.6)
    exposed = np.clip(chip + scratch, 0, 1)
    steel = shade(mix((0.55, 0.57, 0.60), (0.78, 0.80, 0.82), fine),
                  0.9 + streaks(rng, False, 128, 4) * 0.2)
    rust = smoothstep(0.78, 0.9, fbm(rng, 32, 4)) * 0.7
    rgb = mix(paint, steel, exposed)
    rgb = mix(rgb, (0.36, 0.20, 0.11), rust)
    grime = smoothstep(0.62, 0.95, streaks(rng, True, 48, 3)) * 0.12
    rgb = shade(rgb, 1 - grime)
    height = 0.55 + mottle * 0.1 + fine * 0.08 - exposed * 0.22 - rust * 0.1
    rough = np.clip(0.58 - exposed * 0.25 + rust * 0.4 + (fine - 0.5) * 0.12,
                    0.2, 0.95)
    metal = exposed * (1 - rust)  # 涂漆非金属, 露钢处金属
    save("painted_metal", rgb, height, rough, metal, 1.6)


def bare_steel(rng):
    brush = streaks(rng, False, 4, 220)  # 横向拉丝
    fine = fbm(rng, 48, 4)
    rgb = mix((0.42, 0.45, 0.48), (0.72, 0.74, 0.76), brush * 0.7 + fine * 0.3)
    scratch = blur(lines_mask(rng, 70, (60, 380), 1, 0.25, 0.0), 0.5)
    rgb = mix(rgb, (0.85, 0.87, 0.88), scratch * 0.8)
    grime = smoothstep(0.6, 0.95, fbm(rng, 6, 4)) * 0.35
    rgb = shade(rgb, 1 - grime)
    rust = smoothstep(0.84, 0.95, fbm(rng, 28, 4))
    rgb = mix(rgb, (0.40, 0.23, 0.13), rust * 0.85)
    height = 0.5 + (brush - 0.5) * 0.12 + (fine - 0.5) * 0.1 - scratch * 0.1
    rough = np.clip(0.34 + (brush - 0.5) * 0.18 + grime * 0.3 + rust * 0.55,
                    0.15, 0.95)
    metal = np.clip(0.92 - rust * 0.9 - grime * 0.3, 0, 1)
    save("bare_steel", rgb, height, rough, metal, 1.2)


def leather(rng):
    cells = fbm(rng, 40, 4)
    ridge = 1 - np.abs(cells * 2 - 1)  # 皮纹颗粒脊
    mottle = fbm(rng, 4, 5)
    rgb = mix((0.30, 0.19, 0.11), (0.48, 0.32, 0.19), mottle)
    rgb = shade(rgb, 0.82 + ridge * 0.36)
    crease = blur(lines_mask(rng, 26, (80, 340), 2, 1.4), 1.2)
    rgb = shade(rgb, 1 - crease * 0.45)
    worn = smoothstep(0.62, 0.9, fbm(rng, 8, 4))
    rgb = mix(rgb, (0.58, 0.42, 0.26), worn * 0.45)  # 磨白
    pores = speckle(rng, 0.05, 1)
    rgb = shade(rgb, 1 - pores * 0.25)
    height = 0.45 + ridge * 0.22 - crease * 0.3 - pores * 0.08
    rough = np.clip(0.78 + (mottle - 0.5) * 0.15 - worn * 0.12, 0.5, 0.95)
    save("leather", rgb, height, rough, np.zeros_like(rough), 2.2)


def fabric(rng):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    period = 8.0
    weave_x = 0.5 + 0.5 * np.sin(xx / period * 2 * np.pi)
    weave_y = 0.5 + 0.5 * np.sin(yy / period * 2 * np.pi)
    checker = ((xx // period + yy // period) % 2)
    weave = np.where(checker > 0, weave_x, weave_y)  # 经纬交织
    mottle = fbm(rng, 4, 5)
    rgb = mix((0.30, 0.32, 0.24), (0.44, 0.46, 0.35), mottle)  # 灰橄榄
    rgb = shade(rgb, 0.78 + weave * 0.42)
    stain = smoothstep(0.58, 0.92, fbm(rng, 6, 4))
    rgb = shade(rgb, 1 - stain * 0.32)
    fade = smoothstep(0.6, 0.95, fbm(rng, 3, 3))
    rgb = mix(rgb, (0.52, 0.52, 0.44), fade * 0.35)
    fuzz = fbm(rng, 128, 2)
    rgb = shade(rgb, 0.95 + fuzz * 0.1)
    height = 0.4 + weave * 0.35 + (fuzz - 0.5) * 0.08
    rough = np.clip(0.94 + (mottle - 0.5) * 0.06, 0.85, 1.0)
    save("fabric", rgb, height, rough, np.zeros_like(rough), 2.6)


def concrete(rng, name="concrete", layered=False):
    mottle = fbm(rng, 4, 6)
    fine = fbm(rng, 72, 3)
    rgb = mix((0.40, 0.40, 0.39), (0.60, 0.59, 0.56), mottle)
    rgb = shade(rgb, 0.9 + fine * 0.2)
    agg = speckle(rng, 0.035, 2) + speckle(rng, 0.02, 1)
    rgb = shade(rgb, 1 - np.clip(agg, 0, 1) * 0.3)
    pores = speckle(rng, 0.012, 3)
    rgb = shade(rgb, 1 - pores * 0.45)
    crack = blur(lines_mask(rng, 14, (120, 520), 1, 1.2, 0, 18), 0.7)
    rgb = shade(rgb, 1 - crack * 0.55)
    stain = smoothstep(0.62, 0.95, streaks(rng, True, 36, 2))
    rgb = shade(rgb, 1 - stain * 0.14)  # 雨痕
    height = 0.5 + (mottle - 0.5) * 0.16 + (fine - 0.5) * 0.14 \
        - pores * 0.25 - crack * 0.3
    if layered:
        yy = np.mgrid[0:S, 0:S][0].astype(np.float32)
        warp = (fbm(rng, 3, 3) - 0.5) * 36
        band = 0.5 + 0.5 * np.sin((yy + warp) / 128 * 2 * np.pi)  # 分层浇筑带
        rgb = shade(rgb, 0.94 + band * 0.1)
        seam = smoothstep(0.92, 1.0, band)  # 层间接缝暗线
        rgb = shade(rgb, 1 - seam * 0.25)
        spall = smoothstep(0.66, 0.76, fbm(rng, 10, 4))  # 剥落露骨料
        exposed = shade(mix((0.34, 0.30, 0.26), (0.52, 0.46, 0.38), fine),
                        0.85 + agg * 0.3)
        rgb = mix(rgb, exposed, spall)
        rust_drip = smoothstep(0.72, 0.95, streaks(rng, True, 64, 2))
        rgb = mix(rgb, (0.42, 0.25, 0.14), rust_drip * 0.4)
        height = height + band * 0.08 - seam * 0.18 - spall * 0.3
    rough = np.clip(0.93 + (fine - 0.5) * 0.08, 0.8, 1.0)
    save(name, rgb, height, rough, np.zeros_like(rough), 2.0)


def rusty_metal(rng, name="rusty_metal", shutter=False):
    fine = fbm(rng, 56, 4)
    rust_n = fbm(rng, 9, 5) * 0.65 + fbm(rng, 40, 3) * 0.35
    rust = smoothstep(0.50, 0.68, rust_n)
    steel = mix((0.36, 0.38, 0.40), (0.55, 0.56, 0.57), fine)
    rust_c = mix((0.28, 0.17, 0.10), (0.52, 0.32, 0.18),
                 fbm(rng, 24, 4))
    rust_c = shade(rust_c, 0.8 + speckle(rng, 0.06, 2) * 0.45)
    rgb = mix(steel, rust_c, rust)
    pit = speckle(rng, 0.02, 2) * rust
    rgb = shade(rgb, 1 - pit * 0.5)
    height = 0.5 + (fine - 0.5) * 0.12 + rust * 0.14 - pit * 0.3
    rough = np.clip(0.5 + rust * 0.48 + (fine - 0.5) * 0.1, 0.3, 1.0)
    metal = np.clip((1 - rust) * 0.85, 0, 1)
    if shutter:
        yy = np.mgrid[0:S, 0:S][0].astype(np.float32)
        phase = (yy % 64) / 64.0  # 卷帘横条周期 64px (16 条/tile)
        profile = np.sin(phase * np.pi)  # 弧形板面
        groove = smoothstep(0.06, 0.0, np.minimum(phase, 1 - phase))
        paint = smoothstep(0.55, 0.75, fbm(rng, 5, 4))  # 残存灰绿漆
        rgb = mix(rgb, shade(mix((0.34, 0.40, 0.38), (0.48, 0.54, 0.50), fine),
                             0.9), paint * (1 - rust * 0.7))
        drip = smoothstep(0.6, 0.95, streaks(rng, True, 72, 2))
        rgb = mix(rgb, (0.42, 0.27, 0.16), drip * 0.3)
        rgb = shade(rgb, 0.72 + profile * 0.38 - groove * 0.35)
        height = 0.35 + profile * 0.45 - groove * 0.3 + (fine - 0.5) * 0.06
        rough = np.clip(rough - paint * 0.15, 0.35, 1.0)
        metal = np.clip(metal * (1 - paint * 0.8), 0, 1)
        save(name, rgb, height, rough, metal, 3.2)
    else:
        save(name, rgb, height, rough, metal, 2.4)


def worn_asphalt(rng):
    mottle = fbm(rng, 4, 5)
    agg = fbm(rng, 160, 2)
    rgb = mix((0.16, 0.16, 0.17), (0.30, 0.30, 0.30), mottle)
    stones = speckle(rng, 0.09, 2)
    rgb = mix(rgb, (0.48, 0.47, 0.45), stones * 0.55)  # 露骨料亮点
    rgb = shade(rgb, 0.88 + agg * 0.24)
    patch = smoothstep(0.6, 0.72, fbm(rng, 3, 3))
    rgb = shade(rgb, 1 - patch * 0.25)  # 修补沥青暗块
    crack = blur(lines_mask(rng, 18, (100, 480), 2, 1.3, 0, 22), 0.8)
    rgb = shade(rgb, 1 - crack * 0.6)
    oil = smoothstep(0.62, 0.92, fbm(rng, 5, 4))
    rgb = shade(rgb, 1 - oil * 0.35)
    dust = smoothstep(0.58, 0.9, fbm(rng, 7, 4))
    rgb = mix(rgb, (0.42, 0.38, 0.31), dust * 0.3)
    height = 0.5 + (agg - 0.5) * 0.16 + stones * 0.1 - crack * 0.3
    rough = np.clip(0.92 - oil * 0.35 + (agg - 0.5) * 0.08, 0.45, 1.0)
    save("worn_asphalt", rgb, height, rough, np.zeros_like(rough), 2.2)


def checker():
    n = 8
    img = Image.new("RGB", (512, 512))
    d = ImageDraw.Draw(img)
    hues = [(220, 60, 60), (60, 200, 90), (60, 110, 230), (235, 200, 60),
            (200, 70, 210), (60, 205, 210), (240, 130, 40), (150, 150, 160)]
    cell = 512 // n
    for j in range(n):
        for i in range(n):
            c = hues[(i + j * 3) % len(hues)] if (i + j) % 2 == 0 \
                else (235, 235, 235)
            d.rectangle([i * cell, j * cell, (i + 1) * cell, (j + 1) * cell],
                        fill=c, outline=(20, 20, 20), width=2)
            d.text((i * cell + 4, j * cell + 4), f"{i},{j}", fill=(0, 0, 0))
    img.save(os.path.join(OUT, "checker.jpg"), quality=88)
    print("made checker")


def main():
    painted_metal(np.random.default_rng(101))
    bare_steel(np.random.default_rng(102))
    leather(np.random.default_rng(103))
    fabric(np.random.default_rng(104))
    concrete(np.random.default_rng(105))
    concrete(np.random.default_rng(106), "concrete_layers", layered=True)
    rusty_metal(np.random.default_rng(107))
    rusty_metal(np.random.default_rng(108), "shutter_rust", shutter=True)
    worn_asphalt(np.random.default_rng(109))
    checker()
    total = 0
    for f in sorted(os.listdir(OUT)):
        sz = os.path.getsize(os.path.join(OUT, f))
        if not f.endswith(".import"):
            total += sz
            print(f"{f:36s} {sz/1024:7.1f} KB")
    print(f"TOTAL {total/1024/1024:.2f} MB")


if __name__ == "__main__":
    main()
