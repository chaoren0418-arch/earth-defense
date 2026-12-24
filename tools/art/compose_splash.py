"""把 logo 疊到啟動圖下方草地（現在的啟動圖上方有大紅龍；第十六批新的啟動圖到了，logo 改放上方 Y 120～700）：python3 compose_splash.py 底圖.png 標題.png 輸出.png"""
import sys
from PIL import Image, ImageFilter

base = Image.open(sys.argv[1]).convert("RGBA")
logo = Image.open(sys.argv[2]).convert("RGBA")
logo = logo.crop(logo.getbbox())
W, H = base.size
w = 600
h = round(logo.height * w / logo.width)
logo = logo.resize((w, h), Image.LANCZOS)
x, y = (W - w) // 2, H - h - 24
# 標題下面墊一層很淡的深色光暈，在草地上浮起來
glow = Image.new("RGBA", base.size, (0, 0, 0, 0))
sh = Image.new("RGBA", logo.size, (8, 14, 40, 0))
sh.putalpha(logo.getchannel("A").point(lambda v: int(v * 0.55)))
glow.alpha_composite(sh, (x, y + 10))
glow = glow.filter(ImageFilter.GaussianBlur(18))
base.alpha_composite(glow)
base.alpha_composite(logo, (x, y))
base.convert("RGB").save(sys.argv[3])
