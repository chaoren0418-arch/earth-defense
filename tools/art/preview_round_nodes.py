#!/usr/bin/env python3
"""圓形身體節點的預覽：把 chain_node_*.png／.webp 照遊戲的疊法排成一條身體，走直線、45 度、90 度、180 度迴轉。
交圖前自己跑一次，看到的就是遊戲裡的樣子（規格：docs/ART_ROUND_NODES.md）。

  python3 -I tools/art/preview_round_nodes.py 圖檔資料夾 輸出.png [--guide]

--guide：另外在每張單顆圖上畫出本體圓（紅）、突出上限（黃）、被前一顆蓋住的範圍（藍）。
"""
import glob, math, os, sys
from PIL import Image, ImageDraw

R0, RMAX, N = 100.0, 124.0, 256      # 圖上的本體半徑、突出上限、畫布
R_GAME, STEP = 62.4, 39.0            # 遊戲裡的本體半徑、相鄰兩顆的距離（像素）


def lane():
    """尾巴 → 頭：直線、45 度、90 度、直線、180 度迴轉。回傳 (x, y, 前進方向角)。"""
    x, y, a = 700.0, 330.0, 180.0
    out = [(x, y, a)]
    for length, turn in [(150, 0), (60, 45), (60, 0), (110, 90), (20, 0), (60, -45), (30, 0), (215, 180), (150, 0)]:
        for _ in range(int(length)):
            a += turn / length
            x += math.cos(math.radians(a)); y += math.sin(math.radians(a))
            out.append((x, y, a))
    return out


def main():
    src, dst = sys.argv[1], sys.argv[2]
    guide = "--guide" in sys.argv
    files = sorted(glob.glob(os.path.join(src, "chain_node*.png")) + glob.glob(os.path.join(src, "chain_node*.webp")))
    pts = lane()
    x0, y0 = min(p[0] for p in pts) - 90, min(p[1] for p in pts) - 90
    W, H = int(max(p[0] for p in pts) - x0 + 90) + 270, int(max(p[1] for p in pts) - y0 + 90)
    cols = 3
    sheet = Image.new("RGB", (cols * W, (len(files) + cols - 1) // cols * H), (64, 80, 58))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(files):
        ox, oy = i % cols * W, i // cols * H
        im = Image.open(f).convert("RGBA")
        if im.size != (N, N):
            print("尺寸不對（要 256×256）：", f, im.size)
        sheet.paste(im.resize((N, N)), (ox + 5, oy + 60), im.resize((N, N)))
        if guide:
            c = (ox + 5 + 128, oy + 60 + 128)
            up = STEP / R_GAME * R0
            for r, dy, col in [(R0, 0, "red"), (RMAX, 0, "yellow"), (R0, -up, "deepskyblue")]:
                d.ellipse((c[0] - r, c[1] + dy - r, c[0] + r, c[1] + dy + r), outline=col, width=2)
        s = round(N * R_GAME / R0)
        small = im.resize((s, s), Image.LANCZOS)
        for k in range(0, len(pts), int(STEP)):
            x, y, a = pts[k]
            rot = small.rotate(-(a + 90), Image.BICUBIC)
            sheet.paste(rot, (round(ox + 260 + x - x0 - s / 2), round(oy + y - y0 - s / 2)), rot)
        d.text((ox + 10, oy + 10), os.path.basename(f), fill="white")
    sheet.save(dst)
    print(len(files), "張 →", dst, sheet.size)


if __name__ == "__main__":
    main()
