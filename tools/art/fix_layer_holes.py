"""補女主角那一層衣服上的小破洞（蝴蝶結、護腕、袖子、短褲的花紋被去背成透明）。只做一次，結果存回 heroine.webp。"""
import numpy as np, cv2, sys
from PIL import Image
from scipy import ndimage as nd
p=sys.argv[1]; im=np.array(Image.open(p).convert('RGBA'))
a=im[:,:,3]; lab,n=nd.label(a<250)
area=nd.sum(np.ones_like(a),lab,range(n+1))
m=np.zeros_like(a)
for i in range(1,n+1):
    ys,xs=np.where(lab==i)
    if area[i]<400 and ys.max()<1600 and ys.min()>1020 and a[ys,xs].mean()<250:
        # 完全被不透明的包住
        r=nd.binary_dilation(lab==i,iterations=3)&(lab!=i)
        if (a[r]>=250).mean()>0.75: m[lab==i]=255; print(i,int(area[i]),xs.min(),ys.min())
m=nd.binary_dilation(m>0,iterations=2)&(a>0)|(m>0)
rgb=cv2.inpaint(im[:,:,:3][:,:,::-1].copy(),(m*255).astype(np.uint8),4,cv2.INPAINT_TELEA)[:,:,::-1]
out=np.dstack([rgb,np.where(m,255,a)]).astype(np.uint8)
Image.fromarray(out).save(sys.argv[2],lossless=True)
