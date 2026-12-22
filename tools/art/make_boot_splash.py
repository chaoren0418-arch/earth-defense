"""啟動圖 assets/art/boot_splash.png（0.12.4 第二版，REN 否決了第一版程式畫的代替圖）。
用 Muse 已交的正式美術合成：登入背景、指揮官、火焰犬、雲朵羊、霜狼王＋熔岩鏈身長龍（夾一隻寶箱怪）、指揮官擲出的飛劍。
第三版（協調端審圖後）：光暈不再被方框切掉、鏈頭換成肚子補得最自然的霜狼（八頭蛇王補不乾淨）、拿掉亂方向的箭、羊不再壓到劍、長龍放大往上、四邊只留很薄的漸層。
圖裡沒有文字；四邊漸漸變成 #0B1430（引擎等比縮放、空出來的地方塗這個顏色）。Muse 第九批的 boot_splash.png 到了就直接覆蓋這張。

python3 tools/art/make_boot_splash.py assets/art assets/art/boot_splash.png"""
import math
import sys
from collections import deque

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

ART = sys.argv[1]
OUT = sys.argv[2]
W, H = 1080, 1920
NAVY = (11, 20, 48)
HEAD = "frost_wolf"          # 鏈頭：肚子暗區補起來最自然的一隻
SEG = "chain_seg_salamander.webp"   # 熔岩鏈身＋冰霜狼頭，冷暖對比最清楚
CHAIN_GLOW = (255, 120, 60)
HEAD_GLOW = (140, 210, 255)


def load(name):
    return Image.open(f"{ART}/{name}").convert("RGBA")


def fill_belly(im):
    """怪物肚子那塊刻意畫暗的區域（給血量數字用），在啟動圖上會像破洞：用周圍的顏色補起來。
    只找肚子中間那塊顏色幾乎全黑、很平的核心（最大連通塊），再往外吃一點它的柔邊，其他描邊不動。"""
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    lum = (0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]) / 255.0
    core = (lum < 0.11) & (a[..., 3] > 230)
    y0, y1, x0, x1 = int(h * 0.35), int(h * 0.95), int(w * 0.2), int(w * 0.8)
    seen = np.zeros_like(core)
    best = []
    for y in range(y0, y1):
        for x in range(x0, x1):
            if core[y, x] and not seen[y, x]:
                comp = []
                q = deque([(y, x)])
                seen[y, x] = True
                while q:
                    cy, cx = q.popleft()
                    comp.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < h and 0 <= nx < w and core[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
                if len(comp) > len(best):
                    best = comp
    if len(best) < h * w * 0.01:
        return im
    m = np.zeros((h, w), np.uint8)
    for y, x in best:
        m[y, x] = 255
    # 核心往外 30px 以內、而且偏暗（柔邊）的像素也算進去
    grown = np.asarray(Image.fromarray(m).filter(ImageFilter.MaxFilter(61))) > 0
    mask = grown & (lum < 0.5) & (a[..., 3] > 200)
    mask |= m > 0
    # 補成一塊淺色的胸口毛（取暗區外圍最亮那圈的顏色，上亮下略暗），邊緣羽化接回原圖
    rgb = a[..., :3].copy()
    ring = (np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(15))) > 0) & ~mask & (a[..., 3] > 200)
    rl = lum[ring]
    pick = ring.copy()
    pick[ring] = rl >= np.percentile(rl, 70)
    base = rgb[pick].mean(0)
    ys, xs = np.nonzero(mask)
    t = np.clip((np.arange(h)[:, None] - ys.min()) / max(1, ys.max() - ys.min()), 0, 1)
    cx = (xs.min() + xs.max()) / 2
    side = np.clip(np.abs(np.arange(w)[None, :] - cx) / max(1, (xs.max() - xs.min()) / 2), 0, 1)
    shade = (1.04 - 0.14 * t - 0.10 * side ** 2)[..., None]
    # 上半中間再亮一點（像蓬鬆的胸毛），不加雜訊（放大看會像髒污）
    yy_, xx_ = np.mgrid[0:h, 0:w].astype(np.float32)
    cy_ = ys.min() + (ys.max() - ys.min()) * 0.3
    rr_ = ((xx_ - cx) / max(1, (xs.max() - xs.min()) * 0.45)) ** 2 + ((yy_ - cy_) / max(1, (ys.max() - ys.min()) * 0.45)) ** 2
    hi_ = np.clip(1 - rr_, 0, 1)[..., None] * 0.08
    fill = np.clip(base[None, None, :] * (shade + hi_), 0, 255)
    soft = np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6))).astype(np.float32)[..., None] / 255
    rgb = rgb * (1 - soft) + fill * soft
    out = a.copy()
    out[..., :3] = rgb
    return Image.fromarray(out.clip(0, 255).astype(np.uint8), "RGBA")


def scaled(im, h=None, w=None):
    if h:
        w = round(im.width * h / im.height)
    else:
        h = round(im.height * w / im.width)
    # 原圖輪廓外有一圈很淡的半透明雜點，放大再銳化會變成一圈虛線：先清掉，銳化只做顏色
    a = im.getchannel("A").point(lambda v: 0 if v < 70 else v)
    im = im.copy()
    im.putalpha(a)
    r = im.resize((w, h), Image.LANCZOS)
    rgb = r.convert("RGB").filter(ImageFilter.UnsharpMask(radius=1.6, percent=55, threshold=2))
    out = rgb.convert("RGBA")
    out.putalpha(r.getchannel("A"))
    return out


def shadow(canvas, cx, cy, rx, ry, alpha=110):
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=(10, 20, 10, alpha))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)))


def glow(canvas, im, x, y, color, radius=18, strength=1.0):
    """在圖片外圍加一圈柔光（讓主角和長龍從背景跳出來）。"""
    # 先四周補透明邊再模糊，光暈才不會被圖片的方框切掉（第二版的長方形淡色方塊就是這樣來的）
    pad = radius * 3 + 8
    src = Image.new("L", (im.width + pad * 2, im.height + pad * 2), 0)
    src.paste(im.getchannel("A").point(lambda v: 255 if v > 128 else 0), (pad, pad))
    a = src.filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: int(min(255, v * strength)))
    g = Image.new("RGBA", a.size, color + (0,))
    g.putalpha(a)
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    layer.paste(g, (int(x) - pad, int(y) - pad))
    canvas.alpha_composite(layer)


def bezier(p, t):
    u = 1 - t
    return (u ** 3 * p[0][0] + 3 * u * u * t * p[1][0] + 3 * u * t * t * p[2][0] + t ** 3 * p[3][0],
            u ** 3 * p[0][1] + 3 * u * u * t * p[1][1] + 3 * u * t * t * p[2][1] + t ** 3 * p[3][1])


def chain(canvas, seg, pts, s0, s1, n, chest=None, chest_at=-1, haze=0.0):
    """沿著貝茲曲線畫一條長龍的鏈身（從尾到頭，越近越大）。回傳頭的位置、大小、方向。"""
    samples = [bezier(pts, i / 400) for i in range(401)]
    lens = [0.0]
    for i in range(1, len(samples)):
        lens.append(lens[-1] + math.dist(samples[i], samples[i - 1]))
    total = lens[-1]
    # 間距跟大小成比例：先算每一節在曲線上的位置
    pos = []
    d = 0.0
    k = 0
    while d < total and k < n:
        t = d / total
        s = s0 + (s1 - s0) * t ** 1.4
        pos.append((d, s))
        d += 92 * s
        k += 1
    chest_pos = None
    nodes = []
    for d, s in pos:
        i = min(range(len(lens)), key=lambda j: abs(lens[j] - d))
        a = samples[max(0, i - 1)]
        b = samples[min(len(samples) - 1, i + 1)]
        ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        nodes.append((samples[i], s, ang))
    for idx, ((x, y), s, ang) in enumerate(nodes):
        if chest is not None and idx == chest_at:
            chest_pos = (x, y, s)
            continue
        im = seg.resize((int(seg.width * s * 0.72), int(seg.height * s * 0.72)), Image.LANCZOS)
        im = im.rotate(-(ang + 90), expand=True, resample=Image.BICUBIC)
        if haze > 0:
            # 遠景：往天空的顏色偏一點、稍微模糊
            k = haze * (1 - (s - s0) / max(0.01, s1 - s0) * 0.6)
            tint = Image.new("RGBA", im.size, (150, 190, 235, 0))
            tint.putalpha(im.getchannel("A").point(lambda v: int(v * k)))
            im = Image.alpha_composite(im, tint)
        canvas.alpha_composite(im, (int(x - im.width / 2), int(y - im.height / 2)))
    if chest_pos:
        # 寶箱怪最後畫、比鏈身大一點，才不會被前後的節點壓住
        x, y, s = chest_pos
        c = scaled(chest, w=int(330 * s))
        canvas.alpha_composite(c, (int(x - c.width / 2), int(y - c.height / 2)))
    return nodes[-1] if nodes else None


def place(canvas, im, cx, feet):
    """把角色放在 (cx, 腳底 y)，回傳左上角。"""
    x, y = int(cx - im.width / 2), int(feet - im.height)
    canvas.alpha_composite(im, (x, y))
    return x, y


def main():
    bg = load("login_bg.webp").resize((W, H))
    bg = ImageEnhance.Color(bg).enhance(1.08)
    canvas = bg.copy()

    # 右上角太陽光暈（和登入畫面同一個白天）
    sun = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(sun)
    for r, al in ((520, 40), (340, 60), (200, 90), (110, 140)):
        d.ellipse((930 - r, 180 - r, 930 + r, 180 + r), fill=(255, 244, 210, al))
    canvas.alpha_composite(sun.filter(ImageFilter.GaussianBlur(60)))

    # 主角長龍：熔岩鏈身從右上天空遠處盤旋過來、越近越大，中間夾一隻寶箱怪，鏈頭是八頭蛇王
    main_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    seg_lava = load(SEG)
    chest = load("enemy_chest.webp")
    pts = [(1240, 230), (150, 110), (120, 720), (690, 700)]
    head = chain(main_layer, seg_lava, pts, 0.42, 1.12, 60, chest=chest, chest_at=8)
    glow(canvas, main_layer, 0, 0, CHAIN_GLOW, radius=20, strength=0.6)
    canvas.alpha_composite(main_layer)
    (hx, hy), hs, hang = head
    # 蛇王：肚子那塊遊戲裡放血量數字的暗區，用周圍的鱗片顏色補起來，整隻完整露出
    boss = scaled(fill_belly(load("monster_" + HEAD + ".webp")), w=680)
    bx, by = hx - boss.width / 2 + 70, hy - boss.height / 2 - 10
    glow(canvas, boss, bx, by, HEAD_GLOW, radius=24, strength=0.8)
    canvas.alpha_composite(boss, (int(bx), int(by)))

    # 地面變暗一點，讓前景角色更跳
    grad = Image.new("L", (1, H))
    for y in range(H):
        grad.putpixel((0, y), int(max(0, min(1, (y - 1300) / 600)) * 80))
    dark = Image.new("RGBA", (W, H), (8, 18, 30, 0))
    dark.putalpha(grad.resize((W, H)))
    canvas.alpha_composite(dark)

    # 指揮官擲出的飛劍：一把劍直直飛向狼王，後面三道同方向、越來越淡、間距越來越小的殘影
    fx = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sword = load("fx_sword.webp")
    src = (400, 1190)
    tgt = (bx + boss.width * 0.17, by + boss.height * 0.80)
    ang = math.degrees(math.atan2(tgt[1] - src[1], tgt[0] - src[0]))
    sw = sword.resize((int(sword.width * 1.6), int(sword.height * 1.6)), Image.LANCZOS)
    # 原圖劍尖朝下；PIL 的 rotate(θ) 會讓劍尖指向畫面角度 90-θ，所以 θ = 90 - 飛行方向
    sw = sw.rotate(90 - ang, expand=True, resample=Image.BICUBIC)
    dd = ImageDraw.Draw(fx)
    tip_t = 0.93
    for k, (back, al) in enumerate(((0.0, 1.0), (0.10, 0.5), (0.18, 0.3), (0.24, 0.16))):
        t = tip_t - back
        px = src[0] + (tgt[0] - src[0]) * t
        py = src[1] + (tgt[1] - src[1]) * t
        im = sw if al >= 1.0 else sw.copy()
        if al < 1.0:
            im.putalpha(im.getchannel("A").point(lambda v, al=al: int(v * al)))
        fx.alpha_composite(im, (int(px - im.width / 2), int(py - im.height / 2)))
    # 一道白色速度線（同一條直線）
    t0, t1 = tip_t - 0.42, tip_t - 0.06
    p0 = (src[0] + (tgt[0] - src[0]) * t0, src[1] + (tgt[1] - src[1]) * t0)
    p1 = (src[0] + (tgt[0] - src[0]) * t1, src[1] + (tgt[1] - src[1]) * t1)
    trail = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    td = ImageDraw.Draw(trail)
    for w_, al in ((26, 50), (12, 110), (4, 220)):
        td.line((p0, p1), fill=(235, 248, 255, al), width=w_)
    fx = Image.alpha_composite(trail.filter(ImageFilter.GaussianBlur(2)), fx)
    # 命中點：小小的白黃星芒，在蛇王左側身上
    hit = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dh = ImageDraw.Draw(hit)
    cx, cy = tgt
    for r, al in ((34, 110), (16, 230)):
        dh.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 245, 200, al))
    for k in range(8):
        an = k * math.pi / 4 + 0.3
        L = 78 if k % 2 == 0 else 44
        dh.polygon([(cx + math.cos(an) * L, cy + math.sin(an) * L),
                    (cx + math.cos(an + 0.16) * 14, cy + math.sin(an + 0.16) * 14),
                    (cx + math.cos(an - 0.16) * 14, cy + math.sin(an - 0.16) * 14)], fill=(255, 250, 225, 235))
    fx.alpha_composite(hit.filter(ImageFilter.GaussianBlur(1.5)))
    glow(canvas, fx, 0, 0, (170, 220, 255), radius=14, strength=0.7)
    canvas.alpha_composite(fx)

    # 前景：指揮官（左下）、火焰犬（中間）、雲朵羊（右邊、稍遠一點）
    sheep = scaled(load("pet_cloud_sheep.webp"), h=230)
    sheep = sheep.crop(sheep.getbbox())
    shadow(canvas, 900, 1556, 90, 18, alpha=90)
    glow(canvas, sheep, 900 - sheep.width / 2, 1560 - sheep.height, (255, 255, 255), radius=12, strength=0.4)
    place(canvas, sheep, 900, 1560)
    cmd = scaled(load("skin_commander.webp"), h=760)
    cmd = cmd.crop(cmd.getbbox())
    cx0, feet = 300, 1640
    shadow(canvas, cx0 + 10, feet - 8, 160, 30)
    glow(canvas, cmd, cx0 - cmd.width / 2, feet - cmd.height, (255, 255, 230), radius=16, strength=0.55)
    place(canvas, cmd, cx0, feet)
    dog = scaled(load("pet_flame_dog.webp"), h=300)
    dog = dog.crop(dog.getbbox())
    dx, dfeet = 650, 1650
    shadow(canvas, dx, dfeet - 6, 115, 22)
    glow(canvas, dog, dx - dog.width / 2, dfeet - dog.height, (255, 170, 80), radius=14, strength=0.55)
    place(canvas, dog, dx, dfeet)

    # 四邊：只留很薄的一圈漸漸變成深夜藍（直式手機幾乎滿版；寬螢幕兩側、長手機上下和底色接得起來）
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    fx_ = np.clip(np.minimum(xx, W - 1 - xx) / (W * 0.022), 0, 1)
    fy_top = np.clip(yy / (H * 0.045), 0, 1)
    fy_bot = np.clip((H - 1 - yy) / (H * 0.06), 0, 1)
    f = fx_ * fy_top * fy_bot
    f = f * f * (3 - 2 * f)
    rgb = np.asarray(canvas.convert("RGB")).astype(np.float32)
    navy = np.array(NAVY, np.float32)
    out = rgb * f[..., None] + navy * (1 - f[..., None])
    Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(OUT, optimize=True)


main()
