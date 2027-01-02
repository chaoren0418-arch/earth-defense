#!/usr/bin/env python3
"""把 Muse 交的每關妖怪放進遊戲：python3 -I tools/art/import_stage_monsters.py 圖檔資料夾

只做機械式的整理，不改畫：
- 去掉跟本體斷開的小碎點（去背留下的）。
- 身體節點的本體半徑不到 100 的，等比例放大到 100（突出物不超過 124），接起來才不會比別隻細；圓心偏掉的先移正。
- mushroom_grandpa 的身體有兩個像眼睛的圓點，用旁邊的顏色蓋掉。
存成 assets/art/<檔名>.webp。
"""
import glob
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
DOTS = {"chain_node_mushroom_grandpa": True}


def drop_specks(a, tag):
    lab, n = ndimage.label(a[..., 3] > 8, np.ones((3, 3)))
    if n > 1:
        size = ndimage.sum(a[..., 3] > 8, lab, range(1, n + 1))
        for i, s in enumerate(size):
            if s < max(size) * 0.01:
                a[lab == i + 1] = 0
                if s > 8:
                    print("  %s：去掉 %d 點的碎點" % (tag, s))
    return a


def radii(al):
    out = []
    for t in range(0, 360, 2):
        c, s = math.cos(math.radians(t)), math.sin(math.radians(t))
        r = 0
        for q in range(127, 30, -1):
            if al[int(round(127.5 + q * s)), int(round(127.5 + q * c))] > 128:
                r = q
                break
        out.append(r)
    return np.array(out)


def recenter(a, tag):
    """本體的圓（削掉兩側突出物）要在正中間。"""
    yy, xx = np.mgrid[-50:51, -50:51]
    body = ndimage.binary_opening(np.pad(a[..., 3] > 128, 60), xx * xx + yy * yy <= 2500)[60:-60, 60:-60]
    y, x = np.nonzero(body)
    dx, dy = 127.5 - (x.min() + x.max()) / 2, 127.5 - (y.min() + y.max()) / 2
    dx, dy = int(round(dx)), int(round(dy))
    if max(abs(dx), abs(dy)) > 2:
        print("  %s：圓心移動 (%d, %d)" % (tag, dx, dy))
        b = np.zeros_like(a)
        h, w = a.shape[:2]
        b[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
        a = b
    return a


def cover_dots(a):
    """上半部比底色亮很多的圓點：用周圍的顏色補。"""
    top = np.zeros(a.shape[:2], bool)
    top[20:110, 40:216] = True
    lum = a[..., :3].astype(int).sum(axis=2)
    dot = ndimage.binary_dilation(top & (lum > 520) & (a[..., 3] > 200), iterations=5)
    idx = ndimage.distance_transform_edt(dot, return_distances=False, return_indices=True)
    fill = a[idx[0], idx[1]]
    soft = np.stack([ndimage.gaussian_filter(fill[..., k].astype(float), 4) for k in range(3)], axis=2)
    a[dot, :3] = soft[dot].astype(np.uint8)
    return a


def main():
    src = sys.argv[1]
    for f in sorted(glob.glob(os.path.join(src, "*.png"))):
        name = os.path.basename(f)[:-4]
        if not name.startswith(("monster_", "chain_node_")):
            continue
        a = drop_specks(np.array(Image.open(f).convert("RGBA")), name)
        if name in DOTS:
            a = cover_dots(a)
        if name.startswith("chain_node_"):
            a = recenter(a, name)
        im = Image.fromarray(a)
        if name.startswith("chain_node_"):
            r = radii(a[..., 3])
            k = min(100.0 / np.median(r), 123.0 / r.max())
            if k > 1.015:
                w = int(round(256 * k))
                w += w % 2
                big = im.resize((w, w), Image.LANCZOS)
                o = (w - 256) // 2
                im = big.crop((o, o, o + 256, o + 256))
                print("  %s：本體半徑 %d → %d" % (name, np.median(r), np.median(radii(np.array(im)[..., 3]))))
        im.save(os.path.join(ROOT, "assets/art", name + ".webp"), quality=92, method=6, exact=False)


main()
