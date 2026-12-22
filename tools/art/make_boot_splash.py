"""啟動圖 assets/art/boot_splash.png（0.12.4 第二版，REN 否決了第一版程式畫的代替圖）。
用 Muse 已交的正式美術合成：登入背景、指揮官、兩隻寵物、八頭蛇王＋熔岩鏈身長龍（夾一隻寶箱怪）、遠方霜狼＋雪球鏈身長龍、光箭和爆炸特效。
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


def load(name):
    return Image.open(f"{ART}/{name}").convert("RGBA")


def fill_belly(im):
    """怪物肚子那塊刻意畫暗的區域（給血量數字用），在啟動圖上會像破洞：用周圍的顏色補起來。"""
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    lum = (0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]) / 255.0
    dark = (lum < 0.26) & (a[..., 3] > 230)
    # 只找中間偏下的那一塊（最大連通塊）
    y0, y1, x0, x1 = int(h * 0.3), int(h * 0.92), int(w * 0.22), int(w * 0.78)
    seen = np.zeros_like(dark)
    best = []
    for y in range(y0, y1):
        for x in range(x0, x1):
            if dark[y, x] and not seen[y, x]:
                comp = []
                q = deque([(y, x)])
                seen[y, x] = True
                while q:
                    cy, cx = q.popleft()
                    comp.append((cy, cx))
                    for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                        if 0 <= ny < h and 0 <= nx < w and dark[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            q.append((ny, nx))
                if len(comp) > len(best):
                    best = comp
    if len(best) < h * w * 0.01:
        return im
    mask = np.zeros((h, w), bool)
    for y, x in best:
        mask[y, x] = True
    # 往外擴幾圈，把暗塊的柔邊也吃進來
    m = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))
    mask = np.asarray(m) > 0
    rgb = a[..., :3].copy()
    known = ~mask & (lum > 0.42)
    # 由外往內一圈一圈補（每次取周圍已知像素的平均）
    for _ in range(200):
        if not mask.any():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros((h, w), np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            sh = np.roll(np.roll(rgb, dy, 0), dx, 1)
            kn = np.roll(np.roll(known, dy, 0), dx, 1)
            acc += sh * kn[..., None]
            cnt += kn
        edge = mask & (cnt > 0)
        rgb[edge] = acc[edge] / cnt[edge][:, None]
        known = known | edge
        mask = mask & ~edge
    out = a.copy()
    out[..., :3] = rgb
    res = Image.fromarray(out.astype(np.uint8), "RGBA")
    # 補過的地方稍微柔化，再加一點原圖的紋理感（輕微雜訊）
    soft = res.filter(ImageFilter.GaussianBlur(3))
    mk = Image.fromarray((np.asarray(m) > 0).astype(np.uint8) * 255).filter(ImageFilter.GaussianBlur(4))
    return Image.composite(soft, res, mk)


def scaled(im, h=None, w=None):
    if h:
        w = round(im.width * h / im.height)
    else:
        h = round(im.height * w / im.width)
    r = im.resize((w, h), Image.LANCZOS)
    return r.filter(ImageFilter.UnsharpMask(radius=1.6, percent=60, threshold=2))


def shadow(canvas, cx, cy, rx, ry, alpha=110):
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=(10, 20, 10, alpha))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(14)))


def glow(canvas, im, x, y, color, radius=18, strength=1.0):
    """在圖片外圍加一圈柔光（讓主角和長龍從背景跳出來）。"""
    a = im.getchannel("A").filter(ImageFilter.MaxFilter(7)).filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: int(min(255, v * strength)))
    g = Image.new("RGBA", im.size, color + (0,))
    g.putalpha(a)
    canvas.alpha_composite(g, (int(x), int(y)))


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
    nodes = []
    for d, s in pos:
        i = min(range(len(lens)), key=lambda j: abs(lens[j] - d))
        a = samples[max(0, i - 1)]
        b = samples[min(len(samples) - 1, i + 1)]
        ang = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        nodes.append((samples[i], s, ang))
    for idx, ((x, y), s, ang) in enumerate(nodes):
        if chest is not None and idx == chest_at:
            c = scaled(chest, w=int(230 * s))
            canvas.alpha_composite(c, (int(x - c.width / 2), int(y - c.height / 2)))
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
    return nodes[-1] if nodes else None


def main():
    bg = load("login_bg.webp").resize((W, H))
    bg = ImageEnhance.Color(bg).enhance(1.08)
    canvas = bg.copy()

    # 右上角太陽光暈（和登入畫面同一個白天）
    sun = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(sun)
    for r, al in ((520, 40), (340, 60), (200, 90), (110, 140)):
        d.ellipse((900 - r, 260 - r, 900 + r, 260 + r), fill=(255, 244, 210, al))
    canvas.alpha_composite(sun.filter(ImageFilter.GaussianBlur(60)))

    # 遠景的第二條長龍（霜狼頭＋雪球鏈身），在左邊山腳下繞過來
    far = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    seg_snow = load("chain_seg_snowball.webp")
    tail = chain(far, seg_snow, [(-60, 880), (120, 800), (160, 980), (300, 930)], 0.24, 0.40, 40, haze=0.35)
    wolf = scaled(fill_belly(load("monster_frost_wolf.webp")), w=190)
    (hx, hy), _, _ = tail
    far.alpha_composite(wolf, (int(hx - 70), int(hy - 140)))
    far = far.filter(ImageFilter.GaussianBlur(0.8))
    canvas.alpha_composite(far)

    # 主角長龍：熔岩鏈身從右上方遠處 S 形盤旋過來，鏈頭是八頭蛇王，中間夾一隻寶箱怪
    main_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    seg_lava = load("chain_seg_salamander.webp")
    chest = load("enemy_chest.webp")
    pts = [(1220, 500), (240, 380), (200, 960), (760, 1000)]
    head = chain(main_layer, seg_lava, pts, 0.36, 0.95, 60, chest=chest, chest_at=11)
    glow(canvas, main_layer, 0, 0, (255, 120, 60), radius=22, strength=0.55)
    canvas.alpha_composite(main_layer)
    (hx, hy), hs, hang = head
    boss_src = load("monster_eight_head_serpent.webp")
    boss = scaled(boss_src, w=500)
    bx, by = hx - boss.width / 2 - 10, hy - boss.height / 2 - 40
    glow(canvas, boss, bx, by, (255, 90, 60), radius=26, strength=0.9)
    canvas.alpha_composite(boss, (int(bx), int(by)))
    # 肚子那塊暗區（遊戲裡放血量數字）用 Muse 的爆炸特效蓋住，看起來就是被打中
    ba = np.asarray(boss_src).astype(np.float32)
    bl = (0.299 * ba[..., 0] + 0.587 * ba[..., 1] + 0.114 * ba[..., 2]) / 255
    ys, xs = np.nonzero((bl < 0.12) & (ba[..., 3] > 230) & (np.arange(ba.shape[0])[:, None] > ba.shape[0] * 0.45))
    k = boss.width / boss_src.width
    ecx, ecy = bx + xs.mean() * k, by + ys.mean() * k
    boom = scaled(load("fx_explosion.webp"), w=270)
    glow(canvas, boom, ecx - 135, ecy - 135, (255, 220, 120), radius=30, strength=1.0)
    canvas.alpha_composite(boom, (int(ecx - 135), int(ecy - 135)))

    # 地面變暗一點，讓前景角色更跳
    grad = Image.new("L", (1, H))
    for y in range(H):
        grad.putpixel((0, y), int(max(0, min(1, (y - 1250) / 600)) * 90))
    dark = Image.new("RGBA", (W, H), (8, 18, 30, 0))
    dark.putalpha(grad.resize((W, H)))
    canvas.alpha_composite(dark)

    # 指揮官往右上射出的光箭（打向蛇王）
    fx = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    arrow = load("proj_lightarrow.webp")
    src = (470, 1150)
    for k, (tx, ty, sc) in enumerate(((hx - 40, hy + 40, 0.95), (hx - 160, hy + 160, 0.8), (hx - 280, hy + 260, 0.7))):
        ang = math.degrees(math.atan2(ty - src[1], tx - src[0]))
        a = scaled(arrow, h=int(230 * sc))
        a = a.rotate(-(ang + 90), expand=True, resample=Image.BICUBIC)
        px = src[0] + (tx - src[0]) * (0.55 + 0.12 * k)
        py = src[1] + (ty - src[1]) * (0.55 + 0.12 * k)
        # 拖影
        dd = ImageDraw.Draw(fx)
        bx0 = px - (tx - src[0]) * 0.32
        by0 = py - (ty - src[1]) * 0.32
        for w_, al in ((34, 50), (18, 110), (7, 230)):
            dd.line((bx0, by0, px, py), fill=(255, 250, 200, al), width=w_)
        fx.alpha_composite(a, (int(px - a.width / 2), int(py - a.height / 2)))
    # 命中蛇王的閃光
    hit = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    dh = ImageDraw.Draw(hit)
    cx, cy = hx - 200, hy - 20
    for r, al in ((40, 90), (20, 200)):
        dh.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 240, 180, al))
    for k in range(8):
        an = k * math.pi / 4 + 0.2
        L = 90 if k % 2 == 0 else 50
        dh.polygon([(cx + math.cos(an) * L, cy + math.sin(an) * L),
                    (cx + math.cos(an + 0.12) * 20, cy + math.sin(an + 0.12) * 20),
                    (cx + math.cos(an - 0.12) * 20, cy + math.sin(an - 0.12) * 20)], fill=(255, 250, 220, 220))
    fx.alpha_composite(hit.filter(ImageFilter.GaussianBlur(2)))
    canvas.alpha_composite(fx)

    # 前景：指揮官（左下）和火焰犬
    cmd = scaled(load("skin_commander.webp"), h=700)
    box = cmd.getbbox()
    cmd = cmd.crop(box)
    cx0, feet = 300, 1600
    shadow(canvas, cx0, feet - 6, 170, 34)
    glow(canvas, cmd, cx0 - cmd.width / 2, feet - cmd.height, (255, 255, 230), radius=16, strength=0.6)
    canvas.alpha_composite(cmd, (int(cx0 - cmd.width / 2), int(feet - cmd.height)))
    dog = scaled(load("pet_flame_dog.webp"), h=290)
    dog = dog.crop(dog.getbbox())
    dx, dfeet = 640, 1610
    shadow(canvas, dx, dfeet - 4, 110, 24)
    glow(canvas, dog, dx - dog.width / 2, dfeet - dog.height, (255, 170, 80), radius=14, strength=0.6)
    canvas.alpha_composite(dog, (int(dx - dog.width / 2), int(dfeet - dog.height)))
    sheep = scaled(load("pet_cloud_sheep.webp"), h=200)
    sheep = sheep.crop(sheep.getbbox())
    canvas.alpha_composite(sheep, (40, 1612 - sheep.height))

    # 四邊漸漸變成深夜藍（引擎把圖等比縮放、空出來的地方塗 #0B1430，接縫要看不出來）
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    fx_ = np.clip(np.minimum(xx, W - 1 - xx) / (W * 0.075), 0, 1)
    fy_top = np.clip(yy / (H * 0.12), 0, 1)
    fy_bot = np.clip((H - 1 - yy) / (H * 0.17), 0, 1)
    f = (fx_ ** 0.8) * (fy_top ** 1.1) * (fy_bot ** 1.3)
    f = f * f * (3 - 2 * f)
    rgb = np.asarray(canvas.convert("RGB")).astype(np.float32)
    navy = np.array(NAVY, np.float32)
    out = rgb * f[..., None] + navy * (1 - f[..., None])
    Image.fromarray(out.clip(0, 255).astype(np.uint8)).save(OUT, optimize=True)


main()
