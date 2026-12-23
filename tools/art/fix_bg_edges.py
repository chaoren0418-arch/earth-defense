"""第十二批副本、討伐場地圖的左右邊緣有 5～16px 別的底色（像是拼接時沒裁乾淨），在遊戲裡兩側各露出一條。
等比裁掉四周（左右各 18px、上下照比例）再放回 1080×1920。

用法：python3 tools/art/fix_bg_edges.py assets/art/bg_dungeon_*.webp assets/art/raid_bg_*.webp
"""
import sys
from PIL import Image

W, H, CUT = 1080, 1920, 18
for p in sys.argv[1:]:
    im = Image.open(p).convert("RGB")
    assert im.size == (W, H), p
    cw = W - 2 * CUT
    ch = round(cw * H / W)
    top = (H - ch) // 2
    im.crop((CUT, top, CUT + cw, top + ch)).resize((W, H), Image.LANCZOS).save(p, "WEBP", quality=90, method=6)
    print(p)
