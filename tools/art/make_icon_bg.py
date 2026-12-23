"""Android 自適應圖示：背景層 app_icon_bg.png 和縮進安全圈的前景層 app_icon_fg.png（都是 432×432）。

Muse 的旅行者劍客這組只給了整張 app_icon（1024，人物＋金盾＋草原天空）和前景層 app_icon_fg
（432，只有人物），沒給背景層；第九批留下的藍地球背景和新人物配不起來。這裡照 app_icon 的配色
畫背景：上青藍天空、下草綠、中間一團金色光暈（對應 app_icon 的金盾）。
Muse 的前景人物帽頂超出啟動器圓形遮罩（中間 264 px 直徑最保險），縮到 0.86 倍、往下移一點。

用法：python3 tools/art/make_icon_bg.py muse_app_icon_fg.webp out_dir
"""
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 432
src_fg, out = sys.argv[1], sys.argv[2]

bg = Image.new("RGB", (S, S))
top, mid, bot = (38, 128, 150), (64, 150, 120), (52, 120, 50)
px = bg.load()
for y in range(S):
    t = y / (S - 1)
    if t < 0.6:
        k = t / 0.6
        c = tuple(int(top[i] + (mid[i] - top[i]) * k) for i in range(3))
    else:
        k = (t - 0.6) / 0.4
        c = tuple(int(mid[i] + (bot[i] - mid[i]) * k) for i in range(3))
    for x in range(S):
        px[x, y] = c
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse((96, 80, 336, 320), fill=200)
glow = glow.filter(ImageFilter.GaussianBlur(40))
bg = Image.composite(Image.new("RGB", (S, S), (255, 205, 80)), bg, glow)
bg.save(f"{out}/app_icon_bg.png", optimize=True)

fg = Image.open(src_fg).convert("RGBA")
k = 0.86
small = fg.resize((int(S * k), int(S * k)), Image.LANCZOS)
canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
canvas.alpha_composite(small, ((S - small.width) // 2, (S - small.height) // 2 + 14))
canvas.save(f"{out}/app_icon_fg.png", optimize=True)
print("ok")
