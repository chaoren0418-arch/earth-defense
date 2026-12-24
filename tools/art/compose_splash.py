"""把 logo 疊到啟動圖上方（REN 12/24：放在龍和寶箱那裡，用 logo 蓋住沒接好的地方）。
底圖是 Muse 第十六批的啟動圖（docs/art_ref/boot_splash_base.png，拿掉了寶箱，留著大紅龍）。
寶箱拿掉後留下的補丁（X 350～770、Y 95～440）要被字蓋住，龍的兩支角和臉要露出來：
位置用程式找過（寬 640～860、每 10 px 試一次），寬 700、左上 (260, 20) 蓋住 98.8%，兩支角完全沒壓到。

python3 compose_splash.py 底圖.png 輸出.png logo圖 [備用的 GameLogo 截圖]
logo 圖直接用原檔（1600×900，只有字的 logo_layer_text）縮小，邊緣才不會有鋸齒；沒有 logo 圖才用 Godot 拍下來的 GameLogo。
"""
import os
import sys
from PIL import Image, ImageFilter

base = Image.open(sys.argv[1]).convert("RGBA")
src = sys.argv[3] if len(sys.argv) > 3 and os.path.exists(sys.argv[3]) else sys.argv[4]
logo = Image.open(src).convert("RGBA")
logo = logo.crop(logo.getbbox())
W, H = base.size
w = 700
h = round(logo.height * w / logo.width)
logo = logo.resize((w, h), Image.LANCZOS)
x, y = 260, 20
# 墊一層很淡的深色光暈，在草地上浮起來
glow = Image.new("RGBA", base.size, (0, 0, 0, 0))
sh = Image.new("RGBA", logo.size, (8, 14, 40, 0))
sh.putalpha(logo.getchannel("A").point(lambda v: int(v * 0.6)))
glow.alpha_composite(sh, (x, y + 8))
glow = glow.filter(ImageFilter.GaussianBlur(14))
base.alpha_composite(glow)
base.alpha_composite(logo, (x, y))
base.convert("RGB").save(sys.argv[2])
print("logo", src, (x, y, w, h))
