#!/usr/bin/env python3
"""Issue #9: idle 演示 GIF + 接触表 + 夜晚对比拼图 (PIL)."""
import glob
import os
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..", "screenshots")


def gif():
    frames = sorted(glob.glob(os.path.join(ROOT, "frames_idle", "frame_*.png")))
    if not frames:
        print("no frames")
        return
    imgs = [Image.open(f).convert("RGB").resize((560, 315)).quantize(colors=128) for f in frames]
    # 录制间隔 0.135s 游戏时间 -> GIF 帧延时 135ms 近真实速度
    imgs[0].save(os.path.join(ROOT, "idle-demo.gif"), save_all=True,
                 append_images=imgs[1:], duration=190, loop=0, optimize=True)
    print("gif frames", len(imgs))


def sheet(out, items, cols, cell_w=480):
    """items: [(file, label)]"""
    cells = []
    for name, label in items:
        p = os.path.join(ROOT, name)
        if not os.path.exists(p):
            print("missing", name)
            continue
        im = Image.open(p).convert("RGB")
        h = int(im.height * cell_w / im.width)
        im = im.resize((cell_w, h))
        canvas = Image.new("RGB", (cell_w, h + 26), (18, 20, 26))
        canvas.paste(im, (0, 26))
        ImageDraw.Draw(canvas).text((8, 6), label, fill=(235, 230, 215))
        cells.append(canvas)
    if not cells:
        return
    rows = (len(cells) + cols - 1) // cols
    ch = max(c.height for c in cells)
    sheet_im = Image.new("RGB", (cols * cell_w, rows * ch), (18, 20, 26))
    for i, c in enumerate(cells):
        sheet_im.paste(c, ((i % cols) * cell_w, (i // cols) * ch))
    sheet_im.save(os.path.join(ROOT, out))
    print(out, sheet_im.size)


if __name__ == "__main__":
    gif()
    sheet("idle-contact.png", [
        ("idle_front.png", "IDLE front (4 chars, arms outside thighs)"),
        ("idle_side.png", "IDLE side"),
        ("idle_top.png", "IDLE top"),
        ("idle_back.png", "IDLE back (hair/armor/sheathed)"),
        ("occlusion_stall.png", "Occlusion fade (stall behind)"),
        ("ground_boundary.png", "Ground boundary softened"),
        ("night_deep.png", "Night deep blue + neon haze"),
    ], cols=3)
    sheet("night-compare.png", [
        ("night_dusk.png", "Dusk 19:05 same camera"),
        ("night_deep.png", "Deep night 00:00 blue + neon haze"),
    ], cols=2, cell_w=720)
