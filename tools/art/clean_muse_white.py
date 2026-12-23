"""清 Muse 角色圖去背留下的白塊和淡色細線（0.12.5，旅行者劍客那一批）。

1. 白塊：去背沒去乾淨、被輪廓圍住的純白區（帽繩內側、弓弦和頭髮之間、箭桿之間），
   一塊夠大、近乎純白、不偏藍、離透明區只隔幾 px（但不直接相連：刀光貼著透明區要留著；
   眼白、牙齒在臉中間離透明區很遠也留著）的就改成透明，
   旁邊一圈很淺的抗鋸齒邊也一起清掉。眼睛的小高光面積小，不會被吃掉。
2. 淡色細線：動作表格子邊緣那種很淡（alpha < 120）、離角色本體 3px 以上的像素全部清掉。

python3 tools/art/clean_muse_white.py <輸入圖> <輸出圖> [格子邊長，預設 512]
"""
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageFilter


def clean(im, cell=512, blocks=True):
    a = np.asarray(im.convert("RGBA")).astype(np.int32)
    h, w = a.shape[:2]
    rgb = a[..., :3]
    al = a[..., 3].copy()
    # 2. 淡色細線
    solid = (al >= 200).astype(np.uint8) * 255
    near_solid = np.asarray(Image.fromarray(solid).filter(ImageFilter.MaxFilter(7))) > 0
    al[(al < 120) & ~near_solid] = 0
    # 1. 白塊
    white = (rgb.min(-1) > 235) & (al > 150) & ((rgb[..., 2] - rgb[..., 0]) <= 10)
    if not blocks:  # 側臉張嘴（跑步圖）的牙齒貼近輪廓，只清淡色細線
        white[:] = False
    min_size = max(8, int(45 * (cell / 512.0) ** 2))
    # 白塊是被細細的帽繩、弓弦、髮絲圍住、離透明區只隔幾 px 的；眼白和牙齒在臉中間，離透明區很遠；
    # 刀光直接貼著透明區。所以只清「離透明區 2px 以上、kmax 以內」的白塊。
    clear = (al < 60).astype(np.uint8) * 255
    kmax = max(3, int(round(10 * cell / 512.0)))
    near_far = np.asarray(Image.fromarray(clear).filter(ImageFilter.MaxFilter(2 * kmax + 1))) > 0
    near_touch = np.asarray(Image.fromarray(clear).filter(ImageFilter.MaxFilter(3))) > 0
    seen = np.zeros_like(white)
    removed = np.zeros((h, w), bool)
    for y in range(h):
        for x in range(w):
            if white[y, x] and not seen[y, x]:
                q = deque([(y, x)])
                seen[y, x] = True
                c = []
                while q:
                    cy, cx = q.popleft()
                    c.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < h and 0 <= nx < w and white[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
                if len(c) >= min_size and any(near_far[cy, cx] for cy, cx in c) and not any(near_touch[cy, cx] for cy, cx in c):
                    for cy, cx in c:
                        removed[cy, cx] = True
    ring = np.asarray(Image.fromarray(removed.astype(np.uint8) * 255).filter(ImageFilter.MaxFilter(3))) > 0
    light = rgb.min(-1) > 200
    al[removed | (ring & light)] = 0
    out = a.copy()
    out[..., 3] = al
    return Image.fromarray(out.astype(np.uint8), "RGBA"), int(removed.sum())


if __name__ == "__main__":
    src, dst = sys.argv[1], sys.argv[2]
    cell = int(sys.argv[3]) if len(sys.argv) > 3 else 512
    blocks = "--lines-only" not in sys.argv
    img, n = clean(Image.open(src), cell, blocks)
    if dst.endswith(".webp"):
        img.save(dst, "WEBP", lossless=True, method=6)
    else:
        img.save(dst, optimize=True)
    print(dst, "removed white px:", n)
