#!/usr/bin/env python3
"""畫出 data/label_spots.json 的檢查圖：每張頭像／關主圖上標出血量數字的位置和大小。

    python3 tools/art/label_spots_sheet.py 輸出.jpg
"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
spots = json.load(open(ROOT / "data" / "label_spots.json"))
keys = [k for k in spots if not k.startswith("_")]
T = 256
S = Image.new("RGB", (7 * T, ((len(keys) + 6) // 7) * T), (90, 110, 90))
font_path = ROOT / "i18n" / "fonts" / "ui_title.woff2"
for i, k in enumerate(keys):
    im = Image.open(ROOT / "assets" / "art" / f"{k}.webp").convert("RGBA").resize((T, T))
    bg = Image.new("RGBA", (T, T), (90, 110, 90, 255))
    bg.alpha_composite(im)
    d = ImageDraw.Draw(bg)
    x, y = spots[k]
    cx, cy = (x + 0.5) * T, (y + 0.5) * T
    # 遊戲裡關主數字約 44～52 號字、圖寬 3.1R（R=92）≈ 285px：換算到 256 格約 40px 高、寬 120px
    d.rectangle((cx - 60, cy - 20, cx + 60, cy + 20), outline=(255, 0, 255), width=3)
    d.text((4, 4), k[-22:], fill=(255, 255, 255))
    S.paste(bg.convert("RGB"), ((i % 7) * T, (i // 7) * T))
S.save(sys.argv[1], quality=85)
