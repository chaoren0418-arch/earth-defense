#!/usr/bin/env python3
"""三選一卡框（card_frame_<稀有度>）的四個角，原圖內側是直角階梯狀硬切（寶石被切掉一半、旁邊多一塊方形）。
重畫的圖還沒來之前，先把內側修成圓弧、補一圈深色邊，看起來就是一塊完整的角飾。
只動四個角的內側；直邊、外側都不動。輸出覆蓋原檔（webp，無損）。
重跑前要先還原原檔：git checkout <原本的 commit> -- assets/art/card_frame_*.webp

用法：python3 tools/art/round_card_frames.py [檔案...]
"""
import glob
import math
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "art")
EDGE = 40        # 直邊的寬（原圖 620×1120）
CORNER = 160     # 角的處理範圍
SS = 4           # 放大幾倍算，邊緣才平滑
RIM = {"gold": (92, 48, 6), "purple": (44, 16, 92), "red": (96, 10, 12), "blue": (10, 40, 110), "green": (12, 70, 34)}


def corner_radius(im):
    """角飾從角落往內最遠還完整的距離：沿對角線看，遇到透明就停。"""
    a = im.getchannel("A")
    r = 0
    for k in range(CORNER):
        if a.getpixel((k, k)) > 128:
            r = k
    return (r + 1) * math.sqrt(2)


def fix(path):
    name = os.path.basename(path).split("_")[-1].split(".")[0]
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    r = min(corner_radius(im), 128.0)
    n = CORNER
    # 保留區：直邊兩條 + 以角落為圓心的扇形
    big = Image.new("L", (n * SS, n * SS), 0)
    d = ImageDraw.Draw(big)
    d.rectangle((0, 0, n * SS, EDGE * SS), fill=255)
    d.rectangle((0, 0, EDGE * SS, n * SS), fill=255)
    d.ellipse((-r * SS, -r * SS, r * SS, r * SS), fill=255)
    keep = big.resize((n, n), Image.LANCZOS)
    rim = Image.new("L", (n * SS, n * SS), 0)
    d = ImageDraw.Draw(rim)
    t = 8
    d.ellipse((-r * SS, -r * SS, r * SS, r * SS), fill=255)
    d.ellipse((-(r - t) * SS, -(r - t) * SS, (r - t) * SS, (r - t) * SS), fill=0)
    d.rectangle((0, 0, n * SS, (EDGE - 4) * SS), fill=0)
    d.rectangle((0, 0, (EDGE - 4) * SS, n * SS), fill=0)
    rim = rim.resize((n, n), Image.LANCZOS)
    # 扇形裡原圖缺的地方（階梯凹進去的部分）先墊一塊深色
    fill = Image.new("L", (n * SS, n * SS), 0)
    d = ImageDraw.Draw(fill)
    d.ellipse((-r * SS, -r * SS, r * SS, r * SS), fill=255)
    fill = fill.resize((n, n), Image.LANCZOS)
    col = RIM[name]
    for fx in (False, True):
        for fy in (False, True):
            box = (w - n if fx else 0, h - n if fy else 0, w if fx else n, h if fy else n)
            c = im.crop(box)
            if fx:
                c = c.transpose(Image.FLIP_LEFT_RIGHT)
            if fy:
                c = c.transpose(Image.FLIP_TOP_BOTTOM)
            a = c.getchannel("A")
            # 外側（角落的圓角外面）本來就透明，不能被墊滿：只墊離兩邊都超過 14px 的地方
            inner = Image.new("L", (n, n), 0)
            ImageDraw.Draw(inner).rectangle((14, 14, n, n), fill=255)
            base = Image.new("RGBA", (n, n), col + (0,))
            base.putalpha(Image.composite(fill, Image.new("L", (n, n), 0), inner))
            c.putalpha(Image.composite(a, Image.new("L", (n, n), 0), keep))
            base.alpha_composite(c)
            line = Image.new("RGBA", (n, n), col + (0,))
            line.putalpha(rim)
            base.alpha_composite(line)
            if fy:
                base = base.transpose(Image.FLIP_TOP_BOTTOM)
            if fx:
                base = base.transpose(Image.FLIP_LEFT_RIGHT)
            im.paste(base, box[:2])
    if name == "gold":
        # 金框下緣中間的大寶石，上緣也是方形硬切：修成半橢圓
        x0, x1, y0, y1 = 230, 390, 1024, 1082
        a = im.crop((x0, y0, x1, y1)).getchannel("A")
        m = Image.new("L", ((x1 - x0) * SS, (y1 - y0) * SS), 0)
        ImageDraw.Draw(m).ellipse((6 * SS, 12 * SS, (x1 - x0 - 6) * SS, 110 * SS), fill=255)
        m = m.resize(a.size, Image.LANCZOS)
        part = im.crop((x0, y0, x1, y1))
        part.putalpha(Image.composite(a, Image.new("L", a.size, 0), m))
        im.paste(part, (x0, y0))
    im.save(path, lossless=True, quality=100, method=6)
    print("%s r=%.0f" % (os.path.basename(path), r))


if __name__ == "__main__":
    for f in sys.argv[1:] or sorted(glob.glob(os.path.join(ROOT, "card_frame_*.webp"))):
        fix(f)
