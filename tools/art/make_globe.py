"""產生 Q 版自轉地球的分段圖 assets/art/ui_globe_spin.png（12 格，每格 256×256，橫排）。

用在登入標題牌頂端的小地球和讀取畫面右下角的地球（Muse 的 logo_emblem／loading_globe 到了會優先用 Muse 的圖）。
陸地是隨機雜訊產生的虛構形狀（不是真實地圖），卡通上色：兩階明暗、深藍粗描邊、左上高光、雲、外圈大氣光。

python3 tools/art/make_globe.py [輸出路徑]
"""
import math
import sys

import numpy as np
from PIL import Image, ImageFilter

S = 256          # 每格大小
FRAMES = 12
R = 104          # 地球半徑（留邊給描邊和大氣光）
OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/art/ui_globe_spin.png"

rng = np.random.default_rng(20261222)
LAT = rng.random((24, 24, 24)).astype(np.float32)


def noise3(p, freq):
    """三維數值雜訊（三線性內插＋平滑），p 是 (...,3) 的單位球面座標。"""
    q = (p * freq + 12.0) % 24.0
    i0 = np.floor(q).astype(int)
    f = q - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % 24
    i0 = i0 % 24
    x0, y0, z0 = i0[..., 0], i0[..., 1], i0[..., 2]
    x1, y1, z1 = i1[..., 0], i1[..., 1], i1[..., 2]
    fx, fy, fz = f[..., 0], f[..., 1], f[..., 2]
    c000 = LAT[x0, y0, z0]; c100 = LAT[x1, y0, z0]; c010 = LAT[x0, y1, z0]; c110 = LAT[x1, y1, z0]
    c001 = LAT[x0, y0, z1]; c101 = LAT[x1, y0, z1]; c011 = LAT[x0, y1, z1]; c111 = LAT[x1, y1, z1]
    a = c000 + (c100 - c000) * fx
    b = c010 + (c110 - c010) * fx
    c = c001 + (c101 - c001) * fx
    d = c011 + (c111 - c011) * fx
    e = a + (b - a) * fy
    h = c + (d - c) * fy
    return e + (h - e) * fz


def fbm(p, base, octaves=4):
    v = 0.0
    amp = 0.5
    tot = 0.0
    for o in range(octaves):
        v = v + noise3(p, base * (2 ** o)) * amp
        tot += amp
        amp *= 0.5
    return v / tot


def frame(lon):
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    cx = cy = S / 2
    x = (xx + 0.5 - cx) / R
    y = (yy + 0.5 - cy) / R
    rr = x * x + y * y
    inside = rr <= 1.0
    z = np.sqrt(np.clip(1 - rr, 0, 1))
    # 球面座標（加上地軸傾斜一點點，看起來更立體）
    tilt = math.radians(14)
    py = y * math.cos(tilt) - z * math.sin(tilt)
    pz = y * math.sin(tilt) + z * math.cos(tilt)
    px = x
    cl, sl = math.cos(lon), math.sin(lon)
    wx = px * cl + pz * sl
    wz = -px * sl + pz * cl
    p = np.stack([wx, py, wz], -1)
    land_n = fbm(p, 1.15, 3)
    land = land_n > 0.6
    coast = (land_n > 0.565) & ~land
    hi = land_n > 0.68
    cloud = fbm(p * np.array([1.0, 2.6, 1.0]) + 3.7, 1.3, 3)
    # 光從左上來：兩階明暗（卡通）
    light = np.array([-0.55, -0.6, 0.58])
    light = light / np.linalg.norm(light)
    lam = x * light[0] + y * light[1] + z * light[2]
    lit = lam > -0.22
    col = np.zeros((S, S, 3), np.float32)
    ocean = np.where(lit[..., None], [46, 132, 232], [30, 92, 190])
    shallow = np.where(lit[..., None], [92, 190, 245], [60, 140, 215])
    grass = np.where(lit[..., None], [102, 205, 86], [62, 160, 70])
    forest = np.where(lit[..., None], [62, 170, 82], [40, 125, 66])
    col[:] = ocean
    col[coast] = shallow[coast]
    col[land] = grass[land]
    col[hi] = forest[hi]
    # 雲：白色，暗面偏淡藍
    cm = cloud > 0.66
    ccol = np.where(lit[..., None], [255, 255, 255], [205, 222, 245])
    col[cm] = ccol[cm]
    # 陸地細描邊（海岸線深一點）
    out = Image.fromarray(col.clip(0, 255).astype(np.uint8))
    rgba = np.zeros((S, S, 4), np.float32)
    rgba[..., :3] = np.asarray(out)
    # 左上高光（小橢圓）
    hl = ((x + 0.42) / 0.26) ** 2 + ((y + 0.48) / 0.16) ** 2 < 1.0
    rgba[hl, :3] = rgba[hl, :3] * 0.45 + 255 * 0.55
    # 邊緣一圈亮藍大氣（球內側）
    rim = (rr > 0.86) & inside
    rgba[rim, :3] = rgba[rim, :3] * 0.6 + np.array([150, 220, 255]) * 0.4
    # 抗鋸齒的球體 alpha
    d = np.sqrt(rr) * R
    a_body = np.clip(R - d + 0.5, 0, 1)
    rgba[..., 3] = a_body * 255
    body = Image.fromarray(rgba.clip(0, 255).astype(np.uint8), "RGBA")
    # 深藍粗描邊（6px）
    ol = np.clip(R + 6 - d + 0.5, 0, 1)
    outline = np.zeros((S, S, 4), np.uint8)
    outline[..., :3] = (18, 36, 86)
    outline[..., 3] = (ol * 255).astype(np.uint8)
    # 外圈大氣光
    gl = np.clip(1 - (d - R - 4) / 14, 0, 1) * (d > R)
    glow = np.zeros((S, S, 4), np.uint8)
    glow[..., :3] = (120, 210, 255)
    glow[..., 3] = (gl ** 1.6 * 150).astype(np.uint8)
    img = Image.fromarray(glow, "RGBA").filter(ImageFilter.GaussianBlur(3))
    img.alpha_composite(Image.fromarray(outline, "RGBA"))
    img.alpha_composite(body)
    return img


def main():
    sheet = Image.new("RGBA", (S * FRAMES, S), (0, 0, 0, 0))
    for i in range(FRAMES):
        sheet.alpha_composite(frame(-i * 2 * math.pi / FRAMES), (i * S, 0))
    sheet.save(OUT, optimize=True)
    print(OUT, sheet.size)


main()
