#!/usr/bin/env python3
"""Procedural muted textures for Neon Embers night-market sample.
Faded awning stripes / posters / graffiti / corrugated metal / stone slabs.
Kept desaturated so warm lantern light carries the scene."""
import os, random
from PIL import Image, ImageDraw, ImageFilter

random.seed(7)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "tex")
os.makedirs(OUT, exist_ok=True)

def grime(img, n=2600, dark=True, alpha=26):
    d = ImageDraw.Draw(img, "RGBA")
    w, h = img.size
    for _ in range(n):
        x, y = random.randrange(w), random.randrange(h)
        r = random.randint(1, 5)
        c = (10, 8, 6, alpha) if dark else (255, 244, 220, alpha // 2)
        d.ellipse([x, y, x + r, y + r], fill=c)
    # vertical streaks
    for _ in range(46):
        x = random.randrange(w); y = random.randrange(h // 2)
        ln = random.randint(30, h // 2)
        d.line([x, y, x + random.randint(-3, 3), y + ln], fill=(12, 10, 8, 20), width=random.randint(1, 3))
    return img

def awning(name, c1, c2):
    img = Image.new("RGB", (512, 256), c1)
    d = ImageDraw.Draw(img)
    for i in range(8):
        if i % 2:
            d.rectangle([i * 64, 0, i * 64 + 64, 256], fill=c2)
        d.line([i * 64, 0, i * 64, 256], fill=(30, 24, 20), width=2)
    for y in range(0, 256, 64):
        d.line([0, y, 512, y], fill=(0, 0, 0), width=1)
    img = grime(img, 3200)
    img.save(os.path.join(OUT, name))

awning("awn_red.png", (122, 52, 44), (168, 148, 122))
awning("awn_teal.png", (44, 92, 88), (150, 146, 128))
awning("awn_mustard.png", (146, 104, 48), (160, 140, 112))
awning("awn_blue.png", (52, 70, 102), (146, 142, 128))

def poster(name, bg, fg, accent):
    img = Image.new("RGB", (256, 384), bg)
    d = ImageDraw.Draw(img)
    d.rectangle([14, 14, 242, 370], outline=fg, width=4)
    d.ellipse([58, 46, 198, 186], fill=accent)
    d.rectangle([38, 214, 218, 244], fill=fg)
    for i, w in enumerate([170, 196, 140, 182]):
        d.rectangle([38, 262 + i * 26, 38 + w, 276 + i * 26], fill=fg)
    img = grime(img, 1800)
    img.save(os.path.join(OUT, name))

poster("poster_a.png", (150, 132, 104), (52, 44, 38), (140, 58, 48))
poster("poster_b.png", (96, 112, 116), (220, 212, 190), (196, 140, 52))
poster("poster_c.png", (128, 96, 92), (236, 226, 204), (64, 110, 108))

# graffiti wall decal (transparent-ish dark scrawl on concrete tone)
img = Image.new("RGB", (512, 256), (104, 98, 90))
d = ImageDraw.Draw(img)
cols = [(150, 70, 60), (70, 130, 128), (190, 150, 80), (90, 90, 120)]
for k in range(7):
    col = cols[k % len(cols)]
    x0, y0 = 30 + k * 62, 150 + random.randint(-40, 30)
    pts = [(x0 + i * 16, y0 + random.randint(-46, 10)) for i in range(6)]
    d.line(pts, fill=col, width=11, joint="curve")
    d.ellipse([x0 + 8, y0 - 66, x0 + 52, y0 - 26], outline=col, width=7)
img = grime(img, 3000)
img.save(os.path.join(OUT, "graffiti.png"))

# corrugated shutter
img = Image.new("RGB", (256, 256), (110, 108, 104))
d = ImageDraw.Draw(img)
for x in range(0, 256, 16):
    d.rectangle([x, 0, x + 7, 256], fill=(138, 136, 130))
    d.rectangle([x + 8, 0, x + 11, 256], fill=(76, 74, 70))
img = grime(img, 2200)
img.save(os.path.join(OUT, "shutter.png"))

# stone slabs
img = Image.new("RGB", (512, 512), (74, 68, 62))
d = ImageDraw.Draw(img)
for r in range(4):
    for c in range(4):
        v = random.randint(-9, 11)
        base = (116 + v, 106 + v, 94 + v)
        d.rectangle([c * 128 + 3, r * 128 + 3, c * 128 + 125, r * 128 + 125], fill=base)
        d.rectangle([c * 128 + 3, r * 128 + 3, c * 128 + 125, r * 128 + 9], fill=(140, 130, 114))
img = grime(img, 5200)
img.save(os.path.join(OUT, "slabs.png"))

# menu board
img = Image.new("RGB", (256, 192), (44, 42, 40))
d = ImageDraw.Draw(img)
for i in range(6):
    y = 24 + i * 26
    d.rectangle([22, y, 22 + random.randint(90, 140), y + 9], fill=(206, 196, 170))
    d.rectangle([196, y, 232, y + 9], fill=(196, 140, 70))
img.save(os.path.join(OUT, "menu.png"))
print("textures done:", sorted(os.listdir(OUT)))
