#!/usr/bin/env python3
"""建置介面用的圓體字型 i18n/fonts/ui_rounded.woff2（第七階段：可愛風介面）。

來源：jf open 粉圓（jf-openhuninn）2.1，justfont 以 SIL Open Font License 1.1 釋出，可商用、可內嵌在遊戲裡。
    https://github.com/justfont/open-huninn-font/releases/download/v2.1/jf-openhuninn-2.1.ttf
    （漢字部分源自 Kosugi Maru，Apache-2.0；拉丁字母源自 Varela Round，OFL）

依授權第 3 條：修改過的版本（我們裁切了字集）不能使用保留字型名稱（open huninn、huninn、Varela、Varela Round），
所以裁切後把字型名稱改成「EarthDefense Rounded」，並保留原本的版權與授權說明；授權全文放在 i18n/fonts/OFL-huninn.txt。

收的字：Big5 常用國字（5401 字）＋翻譯表繁中用到的字＋ASCII、全形標點。翻譯表新增字時重跑這支程式。

    python3 tools/fonts/build_ui_font.py [來源 ttf]
"""
from __future__ import annotations

import csv
import hashlib
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC_URL = "https://github.com/justfont/open-huninn-font/releases/download/v2.1/jf-openhuninn-2.1.ttf"
SRC_SHA256 = None  # 第一次下載後印出，寫進 docs/FONTS.md
CACHE = ROOT / ".cache" / "fonts" / "jf-openhuninn-2.1.ttf"
OUT = ROOT / "i18n" / "fonts" / "ui_rounded.woff2"
NEW_NAME = "EarthDefense Rounded"


def big5_level1() -> set[int]:
    out = set()
    trails = list(range(0x40, 0x7F)) + list(range(0xA1, 0xFF))
    for lead in range(0xA1, 0xC7):
        for t in trails:
            try:
                out.update(ord(c) for c in bytes([lead, t]).decode("big5"))
            except UnicodeDecodeError:
                pass
    return out


def main() -> None:
    from fontTools import subset as fts
    from fontTools.ttLib import TTFont

    src = Path(sys.argv[1]) if len(sys.argv) > 1 else CACHE
    if not src.exists():
        CACHE.parent.mkdir(parents=True, exist_ok=True)
        print("下載", SRC_URL)
        with urllib.request.urlopen(SRC_URL, timeout=300) as r:
            CACHE.write_bytes(r.read())
        src = CACHE
    print("來源 SHA-256", hashlib.sha256(src.read_bytes()).hexdigest())
    rows = list(csv.reader((ROOT / "i18n" / "strings.csv").open(encoding="utf-8")))
    zh = rows[0].index("zh_TW")
    used = {ord(c) for r in rows[1:] for c in r[zh]}
    want = big5_level1() | used | set(range(0x20, 0x7F)) | set(range(0x3000, 0x3040)) | set(range(0xFF00, 0xFFF0)) | set(range(0x2000, 0x2070))
    font = TTFont(src)
    have = set(font.getBestCmap().keys())
    missing = sorted(c for c in used if c not in have and c > 0x7F)
    if missing:
        print("圓體缺字（會退回黑體）：", "".join(chr(c) for c in missing))
    opts = fts.Options()
    opts.flavor = "woff2"
    opts.hinting = False
    opts.desubroutinize = True
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    sub = fts.Subsetter(opts)
    sub.populate(unicodes=sorted(want & have))
    sub.subset(font)
    # 改名（OFL 保留名稱），版權（ID 0）與授權（ID 13、14）保留
    for rec in font["name"].names:
        if rec.nameID in (1, 4, 16, 21):
            rec.string = NEW_NAME
        elif rec.nameID == 6:
            rec.string = NEW_NAME.replace(" ", "") + "-Regular"
        elif rec.nameID == 3:
            rec.string = NEW_NAME + ";Regular;2.1-subset"
    OUT.parent.mkdir(parents=True, exist_ok=True)
    font.save(OUT)
    print(f"{OUT.relative_to(ROOT)}：{len(want & have)} 字，{OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
