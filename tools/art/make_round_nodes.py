#!/usr/bin/env python3
"""把舊的橫長身體節點（art_source/chain_seg_wide/，344×160）改成圓形節點的暫代圖（assets/art/chain_node_*.webp，256×256）。

REN 12/28：橫長的節點在 45 度、90 度轉彎時會像扇子張開，要改成圓形、一顆壓一顆。
Muse 依 docs/ART_ROUND_NODES.md 重畫後，同檔名直接蓋掉，這支就用不到了。

不是把寬圖壓扁：
 1. 中間那塊沒有花紋的平面整段拿掉，左右兩邊（毛、角、金幣、鱗片）用原本的比例接起來。
 2. 以圓心為準，把「平滑後的外形」拉成正圓；毛尖、角這種細的突出留著，最多突出到半徑的 1.24 倍。
 3. 中間補平（去掉原本留給數字的深色塊）、加上球的明暗、外圈一條深色描邊。

  python3 -I tools/art/make_round_nodes.py            # 全部
  python3 -I tools/art/make_round_nodes.py tanuki     # 只做一張
"""
import glob, os, sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageChops, ImageDraw
from scipy import ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_source", "chain_seg_wide")
DST = os.path.join(ROOT, "assets", "art")
N = 256          # 畫布
C = N / 2.0      # 圓心
R0 = 100.0       # 本體半徑（程式把它對到路線的半寬）
RMAX = 124.0     # 突出物最遠
S = 2            # 內部放大倍率（最後縮回來，邊緣才平順）
OUT_W = 6.0      # 外圈描邊（256 畫布的像素）

# 每張的微調：keep＝左右各留幾 px；flat＝中間補平到半徑的幾成；excess＝突出物留幾成；gain＝整體提亮；sat＝彩度；crop＝左右先切掉幾 px；
# flip＝上下顛倒再做：疊起來只看得到靠尾巴那半圈，這幾隻的特徵（茅草、藍鱗、鯨背、星空）原本畫在上緣，要翻到看得見的那邊
TUNE = {
    "hen_hut_hag": {"flip": True},
    "falls_jiao": {"flip": True},
    "raid_cloud_whale": {"flip": True},
    "chaos_king": {"flip": True, "crop": 36},
    "night_count": {"flip": True},
    "crow_tengu": {"gain": 2.6, "no_red": True},   # 每節都有兩條紅穗子，疊密了變成兩排紅線，搶過羽毛
    "mist_kelpie": {"keep": 100, "excess": 0.5, "sat": 1.7, "gain": 1.1},
    "ridge_ape": {"gain": 1.3},
    "riddle_sphinx": {"gain": 1.35},
    "sea_monk": {"excess": 0.3},
}


def load(name):
    a = np.asarray(Image.open(os.path.join(SRC, name + ".webp")).convert("RGBA")).astype(np.float64) / 255.0
    return a


def carve(a, keep, fade=26):
    """拿掉中間的平面，左右各留 keep px 接起來（中間 fade px 交叉淡化）。"""
    al = a[..., 3]
    xs = np.where(al.max(0) > 0.1)[0]
    ys = np.where(al.max(1) > 0.1)[0]
    a = a[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1].copy()
    w = a.shape[1]
    a[..., :3] *= a[..., 3:]
    keep = min(keep, w // 2)
    left, right = a[:, :keep + fade // 2], a[:, w - keep - fade // 2:]
    W = keep * 2
    out = np.zeros((a.shape[0], W, 4))
    ramp = np.clip((np.arange(W) - (keep - fade / 2)) / fade, 0, 1)[None, :, None]
    L = np.zeros_like(out); L[:, :left.shape[1]] = left
    Rr = np.zeros_like(out); Rr[:, W - right.shape[1]:] = right
    return L * (1 - ramp) + Rr * ramp


def smooth_circ(v, sigma):
    return ndi.gaussian_filter1d(v, sigma, mode="wrap")


def make(name):
    t = dict(keep=88, flat=0.60, excess=0.75, shade=1.0, flip=False, gain=1.0, sat=1.0, no_red=False, crop=0)
    t.update(TUNE.get(name.replace("chain_seg_", ""), {}))
    src = load(name)
    if t["flip"]:
        src = src[::-1].copy()
    if t["no_red"]:
        red = ndi.binary_dilation((src[..., 0] > 0.35) & (src[..., 0] > src[..., 1] * 1.9), iterations=4)
        src[red, 3] = 0
    src = src[:, t["crop"]:src.shape[1] - t["crop"]]
    grey = src[..., :3].mean(-1, keepdims=True)
    src[..., :3] = np.clip((grey + (src[..., :3] - grey) * t["sat"]) * t["gain"], 0, 1)
    src[..., 3] = np.clip(src[..., 3] / 0.82, 0, 1)   # 半透明的身體（騷靈）改成實心，不然疊起來會透出後面好幾節
    p = carve(src, t["keep"])
    H, W = p.shape[:2]
    cy, cx = H / 2.0, W / 2.0
    # 外形：每個角度最遠的不透明點
    K = 720
    th = np.linspace(0, 2 * np.pi, K, endpoint=False)
    rr = np.arange(0, max(H, W), 0.5)
    X = cx + np.outer(np.cos(th), rr); Y = cy + np.outer(np.sin(th), rr)
    al = ndi.map_coordinates(p[..., 3], [Y, X], order=1, cval=0)
    sil = np.array([rr[np.where(row > 0.5)[0][-1]] if (row > 0.5).any() else 1.0 for row in al])
    # 本體外形＝去掉尖角後的平滑外形（先取低百分位再抹平）
    base = ndi.percentile_filter(sil, 35, size=int(K * 0.16), mode="wrap")
    base = smooth_circ(base, K * 0.035)
    n = N * S
    yy, xx = np.mgrid[0:n, 0:n]
    dx, dy = (xx + 0.5) / S - C, (yy + 0.5) / S - C
    r = np.hypot(dx, dy); a = np.arctan2(dy, dx) % (2 * np.pi)
    b = np.interp(a, np.append(th, 2 * np.pi), np.append(base, base[0]))
    # 半徑對應：r<=R0 線性對到本體；R0 之外（突出物）按 excess 收短
    u = np.where(r <= R0, r / R0 * b, b + (r - R0) * (b / R0) / t["excess"])
    sx, sy = cx + np.cos(a) * u - 0.5, cy + np.sin(a) * u - 0.5
    img = np.stack([ndi.map_coordinates(p[..., k], [sy, sx], order=1, cval=0) for k in range(4)], -1)
    # 突出物太遠的淡掉
    img *= np.clip((RMAX - r) / 2.0, 0, 1)[..., None]
    # 先鋪一層底（本體圓），毛邊之間凹進去的地方不會漏出背景
    ring = (r > R0 * 0.70) & (r < R0 * 0.93) & (img[..., 3] > 0.9)
    rgb = img[..., :3] / np.maximum(img[..., 3:], 1e-3)
    pal = np.median(rgb[ring], axis=0)
    body = np.clip((R0 - 3 - r) * S / 2 + 0.5, 0, 1)
    under = pal * 0.55
    out_a = np.maximum(img[..., 3], body)
    prem = img[..., :3] + under[None, None] * (np.maximum(body - img[..., 3], 0))[..., None]
    col = prem / np.maximum(out_a, 1e-3)[..., None]
    # 中間補平：由外圈的顏色往內抹開
    wgt = ((r > R0 * t["flat"]) & (r < R0 * 0.95)).astype(float)
    sg = 22 * S
    den = ndi.gaussian_filter(wgt, sg) + 1e-4
    fill = np.stack([ndi.gaussian_filter(col[..., k] * wgt, sg) / den for k in range(3)], -1)
    fill = fill * 0.45 + pal * 0.55
    m = np.clip((R0 * (t["flat"] + 0.14) - r) / (R0 * 0.22), 0, 1)
    m = (m * m * (3 - 2 * m))[..., None]
    col = col * (1 - m) + fill * m
    # 球的明暗：左上光源；最外緣暗一點，相疊時每顆都分得出來。看得到的就是外圈，不能壓太暗
    nx, ny = dx / R0, dy / R0
    lam = 1.0 + t["shade"] * (0.05 * (-(0.45 * nx + 0.75 * ny)) + 0.10 - 0.16 * np.clip((r / R0 - 0.80) / 0.20, 0, 1) ** 1.5)
    col = np.clip(col * np.where(r < R0 * 1.02, lam, 1.0)[..., None], 0, 1)
    # 外圈描邊：整個外形往外長 OUT_W，深色同色系
    mask = out_a > 0.5
    mask = ndi.binary_opening(mask, iterations=S)
    lab, _ = ndi.label(mask)   # 離開本體的小碎片（浪花尖、水滴）不要，疊起來會變成一排點
    mask = lab == lab[n // 2, n // 2]
    out_a = out_a * np.clip(OUT_W - ndi.distance_transform_edt(~mask) / S, 0, 1)
    dist = ndi.distance_transform_edt(~mask) / S
    oa = np.clip(OUT_W - dist + 0.5, 0, 1)
    dark = np.clip(pal * 0.22, 0, 1) * 0.9 + np.array([0.02, 0.015, 0.03])
    A = np.maximum(out_a, oa)
    col = (col * out_a[..., None] + dark * np.maximum(A - out_a, 0)[..., None]) / np.maximum(A, 1e-3)[..., None]
    res = np.dstack([col * A[..., None], A])
    res = res.reshape(N, S, N, S, 4).mean((1, 3))
    res[..., :3] /= np.maximum(res[..., 3:], 1e-3)
    return Image.fromarray((np.clip(res, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")


def overlay(kind):
    """特殊節點疊加層：舊圖左右兩塊（石堆、護片、藍火）縮小後貼在圓的左右兩側，中間不擋數字。"""
    a = np.asarray(Image.open(os.path.join(SRC, "seg_overlay_%s.webp" % kind)).convert("RGBA"))
    half = Image.fromarray(a[:, :344])
    if kind == "armored":
        # 只留上面三顆大石頭，沿著石頭之間的深色縫切；底下那排平平的碎石不要
        keep = Image.new("L", half.size)
        ImageDraw.Draw(keep).polygon([(0, 90), (134, 90), (134, 200), (126, 216), (116, 226), (97, 238), (84, 235), (66, 224), (60, 231), (46, 239), (30, 238), (10, 222)], fill=255)
        half.putalpha(ImageChops.multiply(half.getchannel("A"), keep))
    x1 = {"armored": 136, "shielded": 160, "splitter": 162}[kind]
    half = half.crop((0, 0, x1, 320))
    half = half.crop(half.getbbox())
    h, cx = {"armored": (150, 42), "shielded": (186, 36), "splitter": (172, 40)}[kind]
    half = half.resize((round(half.width * h / half.height), h), Image.LANCZOS)
    im = Image.new("RGBA", (N, N))
    im.alpha_composite(half, (max(4, round(cx - half.width / 2)), (N - h) // 2))
    m = im.transpose(Image.FLIP_LEFT_RIGHT)
    im.alpha_composite(m)
    return im


def save(name):
    make(name).save(os.path.join(DST, name.replace("chain_seg", "chain_node") + ".webp"), quality=92, method=6)
    return name


def main():
    only = sys.argv[1:]
    for kind in ["armored", "shielded", "splitter"]:
        if not only or kind in only:
            overlay(kind).save(os.path.join(DST, "node_overlay_%s.webp" % kind), quality=92, method=6)
    names = [os.path.basename(f)[:-5] for f in sorted(glob.glob(os.path.join(SRC, "chain_seg*.webp")))]
    names = [n for n in names if not only or n.replace("chain_seg_", "") in only]
    with Pool() as pool:
        for n in pool.imap(save, names):
            print(n)


if __name__ == "__main__":
    main()
