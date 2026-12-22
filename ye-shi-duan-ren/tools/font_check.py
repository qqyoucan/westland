#!/usr/bin/env python3
"""字体缺字检查: 脚本全部字符 ⊆ assets/font_sc.otf cmap。
新增文案后跑: python3 tools/font_check.py
缺字时重建子集(现子集 ∪ 脚本字符 ∪ GB2312一级3755 ∪ ASCII/符号):
  见 README 字体条。游戏内回归: godot --headless --path . -- --fonttest
"""
import pathlib
import sys

from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
cmap = set(TTFont(ROOT / "assets/font_sc.otf").getBestCmap())
used = {}
for fp in (list((ROOT / "scripts").glob("*.gd"))
           + list((ROOT / "narrative").rglob("*.json"))
           + [ROOT / "main.tscn", ROOT / "project.godot"]):
    for ch in fp.read_text(errors="ignore"):
        if ord(ch) >= 32:
            used.setdefault(ch, set()).add(str(fp.relative_to(ROOT)))
missing = {c: v for c, v in used.items() if ord(c) not in cmap}
print(f"font chars={len(cmap)} used={len(used)} missing={len(missing)}")
for c in sorted(missing, key=ord):
    print(c, hex(ord(c)), sorted(missing[c]))
print("FONT_CHECK", "PASS" if not missing else "FAIL")
sys.exit(0 if not missing else 1)
