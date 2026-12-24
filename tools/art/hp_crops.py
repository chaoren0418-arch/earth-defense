#!/usr/bin/env python3
"""把 tools/hp_probe.gd 拍的戰鬥畫面做成血量數字檢查圖：每關一列，
左邊是整個畫面縮到手機大小（寬 390，約等於手機上眼睛看到的大小），右邊是鏈頭放大 3 倍。

    python3 tools/art/hp_crops.py 資料夾 輸出.jpg [標題]
"""
import json, sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
src = Path(sys.argv[1]); out = sys.argv[2]
title = sys.argv[3] if len(sys.argv) > 3 else ""
info = json.load(open(src / "heads.json"))
font = ImageFont.truetype(str(ROOT / "i18n" / "fonts" / "pack_hant.woff2"), 30)
PH = 390 * 1920 // 1080
R = 130  # 鏈頭附近裁 260×260（往下偏 30，數字常在肚子下半），放大 3 倍
Z = 3
rows = []
for s, v in info.items():
    im = Image.open(src / f"stage_{s}.png").convert("RGB")
    phone = im.resize((390, PH), Image.LANCZOS)
    heads = v["heads"][:2] or v["others"][:1]
    crops = []
    for x, y, _k in heads:
        x, y = int(x), int(y)
        crops.append(im.crop((x - R, y - R + 30, x + R, y + R + 30)).resize((R * 2 * Z, R * 2 * Z), Image.LANCZOS))
    rows.append((s, phone, crops))
W = 390 + 20 + 2 * (R * 2 * Z + 20)
H = 60 + sum(max(PH, R * 2 * Z) + 50 for _ in rows)
S = Image.new("RGB", (W, H), (24, 24, 28))
d = ImageDraw.Draw(S)
d.text((10, 12), title, font=font, fill="white")
y = 60
for s, phone, crops in rows:
    d.text((10, y), f"第 {s} 關　左：手機上看到的大小　右：鏈頭放大 3 倍", font=font, fill=(255, 220, 120))
    S.paste(phone, (0, y + 44))
    for i, c in enumerate(crops):
        S.paste(c, (410 + i * (R * 2 * Z + 20), y + 44))
    y += max(PH, R * 2 * Z) + 50
S.save(out, quality=85)
