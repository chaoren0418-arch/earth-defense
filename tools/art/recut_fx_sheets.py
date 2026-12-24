#!/usr/bin/env python3
"""把特效序列圖（一列 4 格）重新切格置中。

Muse 交來的 pet_fx_*、hit_*、death_* 每一格的內容沒有對齊 256 px 的格線（例如第 3 格從 x=487 開始），
遊戲照格線切，畫面上就會露出隔壁格的碎片，特效也會一格一格左右跳。
這支工具找出四格內容之間真正的空隙，切開後把每一格放回自己格子的正中間（上下位置不動）。
重跑不會再改變已經對齊的圖。

用法：python3 tools/art/recut_fx_sheets.py [檔案...]（不給檔案就處理全部 26 張）
"""
import glob
import os
import sys

from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "art")
FRAMES = 4


def column_sums(im):
    a = im.getchannel("A")
    w, h = a.size
    data = a.tobytes()
    return [sum(data[x::w]) for x in range(w)]


def recut(path):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    cw = w // FRAMES
    cols = column_sums(im)
    cuts = [0]
    for k in range(1, FRAMES):
        # 在格線左右各 0.32 格裡找最空的一段，切在那一段的中間
        lo, hi = int(k * cw - cw * 0.32), int(k * cw + cw * 0.16)
        # 用 5 px 寬的平均，單一條空白不算
        score = [(sum(cols[max(0, x - 4):x + 5]), abs(x - k * cw), x) for x in range(lo, hi)]
        best = min(score)[0]
        near = [x for s, _d, x in score if s <= best + 60]
        # 最長的一段連續空白
        runs, start = [], near[0]
        for a, b in zip(near, near[1:] + [None]):
            if b != a + 1:
                runs.append((a - start, start, a))
                start = b
        _, a, b = max(runs)
        cuts.append((a + b) // 2)
    cuts.append(w)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    moved = 0
    for k in range(FRAMES):
        part = im.crop((cuts[k], 0, cuts[k + 1], h))
        box = part.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox()
        if box is None:
            continue
        x0, x1 = box[0], box[2]
        if k == FRAMES - 1 and cuts[k] < k * cw:
            # 最後一格的淡出是照格線做的：格線左邊那一條沒淡到，補成一樣淡
            a = part.getchannel("A")
            split = k * cw - cuts[k]
            peak = a.crop((split, 0, part.width, h)).getextrema()[1]
            strip = a.crop((0, 0, split, h)).point(lambda v, p=peak: v * p // 255)
            a.paste(strip, (0, 0))
            part.putalpha(a)
        width = min(x1 - x0, cw)
        piece = part.crop((x0, 0, x0 + width, h))
        dst = k * cw + (cw - width) // 2
        moved = max(moved, abs(dst - (cuts[k] + x0)))
        out.paste(piece, (dst, 0))
    return im, out, cuts, moved


def main():
    files = sys.argv[1:]
    if not files:
        for pat in ("pet_fx_*.png", "hit_*.png", "death_*.png"):
            files += sorted(glob.glob(os.path.join(ROOT, pat)))
    for f in files:
        _im, out, cuts, moved = recut(f)
        if moved > 1:
            out.save(f, optimize=True)
        print("%-28s 切在 %s 最多移 %d px%s" % (os.path.basename(f), cuts[1:-1], moved, "" if moved > 1 else "（已對齊）"))


if __name__ == "__main__":
    main()
