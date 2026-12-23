#!/usr/bin/env python3
"""建置標題、按鈕用的粗體字型 i18n/fonts/ui_title.woff2（0.11.2：REN 要字體有特色）。

來源：M PLUS Rounded 1c Black（900），The Rounded M+ Project Authors，SIL Open Font License 1.1（可商用、可內嵌）。
    粗、圓、卡通感，最接近 REN 給的參考素材的標題字。從 npm 的 @fontsource/m-plus-rounded-1c 下載（驗證 SHA-512），
    把拆開的小檔合回一個字型。這套是日文字型，少數繁體字沒有（例如 寶、獎、價），遊戲裡缺的字會退回加粗的粉圓
    （同樣是圓體，見 scripts/core/i18n.gd），build 時會印出缺字。
收的字：翻譯表繁中用到的字＋ASCII、全形標點（只給標題、按鈕用；其他字退回圓體）。翻譯表新增字時重跑：

    python3 tools/fonts/build_title_font.py

依 OFL，修改版（裁切）改名為「EarthDefense Title」，保留版權與授權；授權全文在 i18n/fonts/OFL-mplus-rounded.txt。
"""
from __future__ import annotations

import csv
import json
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "fonts"))
sys.path.insert(0, str(ROOT / "tools" / "i18n"))
import build_fonts as bf  # noqa: E402

NAME = "m-plus-rounded-1c"
VERSION = "5.3.1"
INTEGRITY = "sha512-G6Ta2plpcS/OD2h2djA3kpxeuyhd36b8WEdNpb1poyhKF7PMTFC2jTuWGb250Ds6QeIZm7hB0ztlVITgZ5E/Pw=="  # 前綴，完整值在下載時從 npm 取得並驗證
OUT = ROOT / "i18n" / "fonts" / "ui_title.woff2"
NEW_NAME = "EarthDefense Title"


def main() -> None:
    from fontTools.ttLib import TTFont

    meta = json.load(urllib.request.urlopen(f"https://registry.npmjs.org/@fontsource/{NAME}/{VERSION}", timeout=60))
    integrity = meta["dist"]["integrity"]
    if not integrity.startswith(INTEGRITY):
        sys.exit("npm 套件檢查碼和記錄的不同，停止")
    spec = {"version": VERSION, "integrity": integrity, "files": "numbered"}
    src = bf.merged_font(NAME, spec, 900)
    rows = list(csv.reader((ROOT / "i18n" / "strings.csv").open(encoding="utf-8")))
    zh = rows[0].index("zh_TW")
    want = {ord(c) for r in rows[1:] for c in r[zh]}
    want |= set(range(0x20, 0x7F)) | set(range(0x3000, 0x3040)) | set(range(0xFF00, 0xFF60)) | set(range(0x2000, 0x2070)) | {0x00D7, 0x2605, 0x25B2, 0x25BC, ord("萬"), ord("億")}  # 血量、傷害數字的單位
    got = bf.subset(src, want, OUT)
    missing = sorted(c for c in want if c > 0x2E80 and c not in got)
    print(f"缺 {len(missing)} 字（退回加粗粉圓）：", "".join(chr(c) for c in missing))
    font = TTFont(OUT)
    for rec in font["name"].names:
        if rec.nameID in (1, 4, 16, 21):
            rec.string = NEW_NAME
        elif rec.nameID == 6:
            rec.string = NEW_NAME.replace(" ", "") + "-Black"
        elif rec.nameID == 3:
            rec.string = NEW_NAME + ";Black;subset"
    font.flavor = "woff2"
    font.recalcTimestamp = False
    font.save(OUT)
    print(f"{OUT.name}: {len(got)} 字、{OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
