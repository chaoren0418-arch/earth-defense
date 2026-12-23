"""啟動圖 assets/art/boot_splash.png（0.13.1：Muse 第九批修正三的分層檔再修兩處）。

1. 寶箱下方一顆顆斷開、飄著的鐵鍊環拿掉（寶箱直接壓在長龍背上）。
2. 四邊 40px 的硬邊深色框拿掉，改成上下寬而柔的漸層（接到 project.godot 的 bg_color #0B1430）、左右很淡，
   三種螢幕比例（20:9、16:9、4:3）留邊時都接得順。

分層檔在 art/skeleton-v1 的 tools/art_batch9_fix3/boot_splash_layers/（base64，依 manifest 驗 sha256 後解碼）：
    python3 tools/art/fix_boot_splash.py 解碼後的分層資料夾 assets/art/boot_splash.png
"""
from PIL import Image
import numpy as np, colorsys, sys
D=sys.argv[1]; OUT=sys.argv[2]
L=[Image.open(f'{D}/{f}.webp').convert('RGBA') for f in ['01_background','02_monster_body','03_chest_chains','04_monster_head','05_hero','06_companion','07_foreground_effects']]
# 1) 寶箱鎖鏈：去掉寶箱下方一顆顆飄著的鐵環（不是寶箱顏色的像素）
a=np.asarray(L[2]).copy()
H,W=a.shape[:2]
for y in range(300,H):
    for x in range(460,770):
        if a[y,x,3]<=40: continue
        r,g,b=a[y,x,:3]/255
        h,s,v=colorsys.rgb_to_hsv(r,g,b)
        chesty=(h<0.17 or h>0.95) and s>0.25
        if y>=352 or (not chesty and x<510):
            a[y,x,3]=0
L[2]=Image.fromarray(a)
# 2) 四邊的硬邊深色框：拿掉 07 裡的 #0B1430 框，改成上下寬而柔的漸層、左右很淡
e=np.asarray(L[6]).copy()
frame=(np.abs(e[:,:,0]-11)<=3)&(np.abs(e[:,:,1]-20)<=3)&(np.abs(e[:,:,2]-49)<=3)
e[frame,3]=0
L[6]=Image.fromarray(e)
c=L[0].copy()
for l in L[1:]: c.alpha_composite(l)
yy=np.arange(H)[:,None]/H; xx=np.arange(W)[None,:]/W
def smooth(t): t=np.clip(t,0,1); return t*t*(3-2*t)
top=0.85*smooth(1-yy/0.18)
bot=0.88*smooth((yy-0.78)/0.22)
side=0.50*smooth(1-np.minimum(xx,1-xx)/0.12)
al=np.clip(np.maximum(np.maximum(top,bot),side),0,1)
v=np.zeros((H,W,4),np.uint8); v[:,:,0]=11; v[:,:,1]=20; v[:,:,2]=48; v[:,:,3]=(al*255).astype(np.uint8)
c.alpha_composite(Image.fromarray(v))
c.convert('RGB').save(OUT)
