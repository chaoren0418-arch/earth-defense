"""啟動圖 assets/art/boot_splash.png：用沒有破損的分層檔重新疊一張（0.13.10，REN 2027-01-01：男主手上的劍破圖）。

0.13.6～0.13.9 用的底圖是一整張事後去背、補洞的圖：木劍缺劍尖、女主蝴蝶結和袖子有破洞、背景有直線接縫，
修補不如重疊。每一層都是完整的原圖：
  背景   assets/art/login_bg.webp（登入畫面同一座村莊）＋ sky_sun.webp 的太陽和天空
  長龍   dragon_body.webp、dragon_head.webp（往下移 60，和已認可的版本同位置；寶箱和鐵鍊不放）
  男主角 hero.webp、女主角 heroine.webp（往右移 GIRL_DX，鼓棒不再壓到男主角的手）
  logo   assets/art/logo_layer_text_zh_tw（位置照 REN 12/24 指定：龍的上方，臉和兩支角露出來）

python3 tools/art/compose_splash.py            # 直接寫 assets/art/boot_splash.png
python3 tools/art/compose_splash.py 輸出.png --no-logo
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
ART = os.path.join(ROOT, "assets/art")
LAYERS = os.path.join(ROOT, "docs/art_ref/boot_layers")
W, H = 1080, 1920
DRAGON_DY = 60
GIRL_DX = 34
LOGO_W, LOGO_XY = 700, (260, 20)


def load(name):
    return Image.open(os.path.join(LAYERS, name)).convert("RGBA")


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


def background():
    """村莊背景，天空換成有太陽的那張；兩張同一個構圖，在 Y 535～565 的空白天空慢慢接過去。"""
    low = np.asarray(Image.open(os.path.join(ART, "login_bg.webp")).convert("RGB")).astype(np.float32)
    sky = np.asarray(load("sky_sun.webp").convert("RGB")).astype(np.float32)
    k = smooth((np.arange(H) - 535) / 30.0)[:, None, None]
    return Image.fromarray((sky * (1 - k) + low * k + 0.5).clip(0, 255).astype(np.uint8)).convert("RGBA")


def dragon():
    """身體和頭兩片疊起來；身體那層附的地面陰影（Y 800 以下的半透明灰塊）不要。"""
    body = np.asarray(load("dragon_body.webp")).copy()
    yy = np.arange(H)[:, None]
    body[(yy > 765) & (body[:, :, 3] < 250)] = 0
    im = Image.fromarray(body)
    im.alpha_composite(load("dragon_head.webp"))
    out = Image.new("RGBA", (W, H))
    out.paste(im, (0, DRAGON_DY))
    return out


def vignette():
    """上下寬而柔的深藍，接到 project.godot 的 bg_color #0B1430；左右很淡，三種螢幕比例留邊都接得順。"""
    yy = np.arange(H)[:, None] / H
    xx = np.arange(W)[None, :] / W
    top = 0.80 * smooth(1 - yy / 0.17)
    bot = 0.88 * smooth((yy - 0.80) / 0.20)
    side = 0.38 * smooth(1 - np.minimum(xx, 1 - xx) / 0.12)
    a = np.maximum(np.maximum(top, bot), side)
    v = np.zeros((H, W, 4), np.uint8)
    v[:, :, :3] = (11, 20, 48)
    v[:, :, 3] = (a * 255).astype(np.uint8)
    return Image.fromarray(v)


def put_logo(base):
    path = next(p for p in (os.path.join(ART, "logo_layer_text_zh_tw" + e) for e in (".png", ".webp")) if os.path.exists(p))
    logo = Image.open(path).convert("RGBA")
    logo = logo.crop(logo.getbbox())
    logo = logo.resize((LOGO_W, round(logo.height * LOGO_W / logo.width)), Image.LANCZOS)
    x, y = LOGO_XY
    glow = Image.new("RGBA", base.size, (0, 0, 0, 0))
    sh = Image.new("RGBA", logo.size, (8, 14, 40, 0))
    sh.putalpha(logo.getchannel("A").point(lambda v: int(v * 0.6)))
    glow.alpha_composite(sh, (x, y + 8))
    base.alpha_composite(glow.filter(ImageFilter.GaussianBlur(14)))
    base.alpha_composite(logo, (x, y))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = args[0] if args else os.path.join(ART, "boot_splash.png")
    im = background()
    im.alpha_composite(dragon())
    im.alpha_composite(load("hero.webp"))
    girl = Image.new("RGBA", (W, H))
    girl.paste(load("heroine.webp"), (GIRL_DX, 0))
    im.alpha_composite(girl)
    im.alpha_composite(vignette())
    if "--no-logo" not in sys.argv:
        put_logo(im)
    im.convert("RGB").save(out, optimize=True)
    print("啟動圖", out)


if __name__ == "__main__":
    main()
