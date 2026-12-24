"""把 logo 疊到啟動圖上方（REN 12/24：放在龍和寶箱那裡，蓋住寶箱和龍身之間沒接好的缺口）。
位置用程式找過：寶箱和缺口（X 498～735、Y 192～366）全被字蓋住，龍的兩支角（Y 410 以下）和臉都露出來。
第十六批新的啟動圖（留著大紅龍、拿掉寶箱）到了，位置要重新對。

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
# 寬 600、上緣 Y 30、中心 X 552（寬到 610 以上就會壓到龍角）
w = 600
h = round(logo.height * w / logo.width)
logo = logo.resize((w, h), Image.LANCZOS)
x, y = 552 - w // 2, 30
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
