#!/usr/bin/env python3
"""每一關妖怪的圖：交圖前的檢查和預覽（規格 docs/ART_STAGE_MONSTERS.md）。

  python3 -I tools/art/check_stage_monsters.py 圖檔資料夾 預覽.png [--from 1 --to 25]

檢查（有一項不合格就列出來、結束碼 1）：
  頭 monster_<id>.png／.webp   512×512、最外圈 24 px 全透明、主體寬高至少有一邊 ≥ 400、沒有整塊半透明、肚子放數字的地方夠亮也不花
  身體 chain_node_<id>.png／.webp   256×256、半徑 124 以外全透明、外形接近正圓、看得到的月牙夠亮、中間沒有黑影
  頭和身體的主色要接近；名單上要有這個 id；頭和身體要成對
預覽：每隻一格：淺底、深底的頭，遊戲大小的頭（130 px、60 px），頭接一條身體走直線和 90 度彎，血量數字的位置。
"""
import glob
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
LIGHT, DARK, FIELD = (226, 214, 190), (20, 26, 54), (64, 80, 58)
NUM = (256, 348)  # 血量數字的中心（頭像畫布上）


def lum(a):
    return a[..., 0] * 0.299 + a[..., 1] * 0.587 + a[..., 2] * 0.114


def mean_rgb(im, mask):
    return im[mask][:, :3].astype(float).mean(axis=0)


def check_head(im):
    bad = []
    if im.size != (512, 512):
        return ["尺寸要 512×512，現在 %d×%d" % im.size]
    a = np.array(im)
    al = a[..., 3]
    edge = al.copy()
    edge[24:-24, 24:-24] = 0
    if edge.max() > 8:
        bad.append("最外圈 24 px 要全透明")
    ys, xs = np.where(al > 20)
    if len(xs) == 0:
        return ["整張是空的"]
    if max(xs.max() - xs.min(), ys.max() - ys.min()) < 400:
        bad.append("主體太小（寬或高至少一邊 400）")
    semi = ((al > 30) & (al < 225)).sum() / max(1, (al > 30).sum())
    if semi > 0.06:
        bad.append("半透明的面積 %.0f%%（應該只有邊緣 1 px）" % (semi * 100))
    box = a[NUM[1] - 40:NUM[1] + 40, NUM[0] - 85:NUM[0] + 85]
    if (box[..., 3] > 200).mean() < 0.9:
        bad.append("放數字的地方（中心 256,348、170×80）要落在身體上")
    elif lum(box.astype(float)).mean() < 60:
        bad.append("放數字的地方太暗（像黑影）")
    return bad


def check_node(im):
    bad = []
    if im.size != (256, 256):
        return ["尺寸要 256×256，現在 %d×%d" % im.size]
    a = np.array(im)
    yy, xx = np.mgrid[0:256, 0:256]
    r = np.hypot(xx - 127.5, yy - 127.5)
    if a[..., 3][r > 126].max() > 8:
        bad.append("半徑 124 以外要全透明")
    if (a[..., 3][r < 88] > 200).mean() < 0.995:
        bad.append("本體（半徑 100 的圓）沒有填滿，或有半透明")
    gap = [0 if a[int(127.5 + math.sin(t) * 90), int(127.5 + math.cos(t) * 90), 3] > 128 else 1 for t in np.linspace(0, 2 * math.pi, 180, endpoint=False)]
    if sum(gap) > 9:
        bad.append("外形不是正圓（半徑 90 有 %d 度是空的）" % (sum(gap) * 2))
    moon = (r < 92) & (yy > 165)
    if lum(a[moon].astype(float)).mean() < 70:
        bad.append("看得到的月牙太暗")
    mid = lum(a[r < 45].astype(float)).mean()
    if mid < 0.55 * lum(a[(r > 60) & (r < 90)].astype(float)).mean():
        bad.append("中間比外面暗很多（像黑影）")
    return bad


def main():
    args = [x for x in sys.argv[1:] if not x.startswith("--")]
    opt = {sys.argv[i]: sys.argv[i + 1] for i in range(len(sys.argv) - 1) if sys.argv[i].startswith("--")}
    args = [x for x in args if x not in opt.values() or x in args[:2]]
    src, dst = args[0], args[1]
    stages = json.load(open(os.path.join(ROOT, "data/stage_monsters.json"), encoding="utf-8"))["stages"]
    lo, hi = int(opt.get("--from", 1)), int(opt.get("--to", 200))
    find = lambda k, i: next((p for e in (".png", ".webp") for p in [os.path.join(src, f"{k}_{i}{e}")] if os.path.exists(p)), None)
    have = {os.path.basename(p).split(".")[0].split("_", 1)[1] for p in glob.glob(os.path.join(src, "monster_*"))}
    have |= {os.path.basename(p).split(".")[0][len("chain_node_"):] for p in glob.glob(os.path.join(src, "chain_node_*"))}
    fails = 0
    unknown = sorted(i for i in have if i not in stages)
    if unknown:
        print("名單上沒有的檔名：", ", ".join(unknown))
        fails += 1
    todo = [(s, stages[s - 1]) for s in range(lo, hi + 1) if stages[s - 1] in have]
    W, H, cols = 1010, 330, 2
    sheet = Image.new("RGB", (cols * W, max(1, -(-len(todo) // cols)) * H), FIELD)
    d = ImageDraw.Draw(sheet)
    for n, (stage, mid) in enumerate(todo):
        ox, oy = n % cols * W, n // cols * H
        hp, bp = find("monster", mid), find("chain_node", mid)
        bad = []
        if not hp or not bp:
            bad.append("缺" + ("頭" if not hp else "身體"))
        head = Image.open(hp).convert("RGBA") if hp else None
        node = Image.open(bp).convert("RGBA") if bp else None
        if head:
            bad += ["頭：" + b for b in check_head(head)]
        if node:
            bad += ["身體：" + b for b in check_node(node)]
        if head and node and not bad:
            a, b = np.array(head), np.array(node)
            dist = np.abs(mean_rgb(a, a[..., 3] > 200) - mean_rgb(b, b[..., 3] > 200)).max()
            if dist > 95:
                bad.append("頭和身體的整體顏色差很多（%d）" % dist)
        if bad:
            fails += 1
        print(f"第 {stage} 關 {mid}：", "合格" if not bad else "；".join(bad))
        d.text((ox + 8, oy + 6), f"{stage} {mid}", fill="white")
        for k, bg in enumerate((LIGHT, DARK)):
            d.rectangle((ox + 6 + k * 206, oy + 24, ox + 206 + k * 206, oy + 224), fill=bg)
            if head:
                h2 = head.resize((200, 200), Image.LANCZOS)
                sheet.paste(h2, (ox + 6 + k * 206, oy + 24), h2)
        if head:
            for k, z in enumerate((72, 48)):
                h3 = head.resize((z, z), Image.LANCZOS)
                sheet.paste(h3, (ox + 20 + k * 90, oy + 240), h3)
        if node:
            s = round(256 * 62.4 / 100)
            small = node.resize((s, s), Image.LANCZOS)
            pts = [(960 - 39 * i, 250, 180) for i in range(9)]
            t = [(640 + 78 * math.cos(math.radians(a)), 172 + 78 * math.sin(math.radians(a)), a + 90) for a in range(90, 181, 29)]
            pts += [(x, y, a) for x, y, a in t] + [(562, 172 - 39, 270)]
            for x, y, a in pts:
                rot = small.rotate(-(a + 90), Image.BICUBIC)
                sheet.paste(rot, (round(ox + x - s / 2), round(oy + y - s / 2)), rot)
        if head:
            h4 = head.resize((172, 172), Image.LANCZOS)
            sheet.paste(h4, (ox + 562 - 86, oy + 90 - 82), h4)
            cx, cy = ox + 562 + (NUM[0] - 256) * 172 // 512, oy + 94 + (NUM[1] - 256) * 172 // 512
            d.text((cx - 12, cy - 8), "128", fill="white", stroke_width=3, stroke_fill="black", font_size=20)
    sheet.save(dst)
    print(f"{len(todo)} 隻 → {dst}；不合格 {fails}")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
