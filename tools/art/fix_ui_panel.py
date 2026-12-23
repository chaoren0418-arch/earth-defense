#!/usr/bin/env python3
"""修第十五批 ui_panel 的內角色塊。

Muse 交的 ui_panel.png（512×512、角 96px）四個內角各有一塊比中間亮的方塊，
九宮格拉開後會變成一格一格的接縫。這裡把內側圓角矩形（內縮 40px、半徑 30px）
整塊換成中間那一欄的直向漸層，再把左右外框在角和邊交界的地方淡接起來。

用法：python3 tools/art/fix_ui_panel.py 原檔.png 輸出.webp
"""
import sys

import numpy as np
from PIL import Image


def fix(src: str, dst: str) -> None:
    a = np.asarray(Image.open(src).convert("RGBA")).astype(float)
    h, w = a.shape[:2]
    col = a[:, w // 2, :].copy()
    yy, xx = np.mgrid[0:h, 0:w]
    ins, r = 40, 30
    x0, y0, x1, y1 = ins, ins, w - 1 - ins, h - 1 - ins
    cx = np.clip(xx, x0 + r, x1 - r)
    cy = np.clip(yy, y0 + r, y1 - r)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    inside = (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1) & (d <= r)
    wgt = np.clip((r - d) / 2.0, 0, 1) * inside
    out = a.copy()
    for c in range(4):
        out[:, :, c] = a[:, :, c] * (1 - wgt) + np.repeat(col[:, c][:, None], w, 1) * wgt
    a = out
    o = a.copy()
    for xs in (range(0, 96), range(w - 96, w)):
        for x in xs:
            ref_top, ref_bot = a[100, x], a[h - 101, x]
            for y in range(60, 96):
                k = (y - 60) / 36.0
                o[y, x] = a[y, x] * (1 - k) + ref_top * k
            for y in range(h - 96, h - 60):
                k = (h - 60 - y) / 36.0
                o[y, x] = a[y, x] * (1 - k) + ref_bot * k
    Image.fromarray(o.round().astype(np.uint8)).save(dst, "WEBP", lossless=True, method=6)


if __name__ == "__main__":
    fix(sys.argv[1], sys.argv[2])
