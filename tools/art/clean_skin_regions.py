"""舊造型（第五～八批）去背留下的白塊，只在指定框框裡清。

自動找白塊（clean_muse_white.py）在這些舊圖上會誤刪刀身的反光和裙子的白布，所以改成人工指定：
每個造型給一個框（512×512 座標），框裡「近乎純白、連成一片、夠大」的區塊改成透明，外圈一圈淡色也一起去掉。
框是 2026-12-22 在原尺寸上逐張看過定的：
  archer  弓和弓弦中間     aztec 舉棒手臂和臉中間    ninja 披巾和手臂中間
  spartan 長矛和手臂中間   viking 斧頭旁邊
用法：python3 tools/art/clean_skin_regions.py assets/art   （直接改寫 skin_*.webp，無損）
"""
import sys
from collections import deque
import numpy as np
from PIL import Image

BOXES = {
    "archer": (300, 220, 380, 330),
    "aztec": (120, 130, 200, 250),
    "ninja": (110, 160, 190, 260),
    "spartan": (290, 240, 335, 310),
    "viking": (125, 330, 170, 390),
}


def clean_box(im, box, min_size=30):
    a = np.asarray(im.convert("RGBA")).copy()
    rgb = a[..., :3].astype(int)
    white = (rgb.min(-1) > 228) & (a[..., 3] > 100)
    x0, y0, x1, y1 = box
    seen = np.zeros(white.shape, bool)
    kill = np.zeros(white.shape, bool)
    for y in range(y0, y1):
        for x in range(x0, x1):
            if white[y, x] and not seen[y, x]:
                comp, q = [], deque([(y, x)])
                seen[y, x] = True
                while q:
                    cy, cx = q.popleft()
                    comp.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if x0 <= nx < x1 and y0 <= ny < y1 and white[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
                if len(comp) >= min_size:
                    for cy, cx in comp:
                        kill[cy, cx] = True
    # 外圈淡色（反鋸齒留下的灰白邊）
    light = (rgb.min(-1) > 190) & (a[..., 3] > 0)
    ring = np.zeros_like(kill)
    ys, xs = np.nonzero(kill)
    for cy, cx in zip(ys, xs):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ny, nx = cy + dy, cx + dx
                if 0 <= ny < a.shape[0] and 0 <= nx < a.shape[1] and light[ny, nx]:
                    ring[ny, nx] = True
    kill |= ring
    a[kill, 3] = 0
    return Image.fromarray(a), int(kill.sum())


if __name__ == "__main__":
    d = sys.argv[1]
    for name, box in BOXES.items():
        p = f"{d}/skin_{name}.webp"
        img, n = clean_box(Image.open(p), box)
        img.save(p, "WEBP", lossless=True, method=6)
        print(p, "removed", n)
