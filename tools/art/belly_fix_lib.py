"""怪物肚子暗區的處理（tools/art/clean_belly.py 用）。

fix(..., mode="oval")：邊緣清楚的深藍橢圓，只補橢圓本身（外面的手、輪廓、花紋一點都不動）。
lift(...)：柔邊的半透明暗影。底下的內容大多被蓋掉、反算還原不了，所以只把它提亮：
  亮度照原圖的明暗（手、嘴巴、線條的形狀都留著）、顏色往周圍的身體顏色靠。結果會剩一層淡淡的陰影。
"""
import numpy as np
from PIL import Image
from scipy import ndimage as nd
LUM = np.array([.3, .59, .11])

def harmonic(img, unknown, iters=800):
    out = img.copy()
    known = ~unknown
    band = known & nd.binary_dilation(unknown, iterations=3)
    for c in range(3):
        out[..., c][unknown] = out[..., c][band].mean() if band.any() else 0.5
    k = np.array([[0, .25, 0], [.25, 0, .25], [0, .25, 0]])
    for _ in range(iters):
        for c in range(3):
            sm = nd.convolve(out[..., c], k, mode='nearest')
            out[..., c][unknown] = sm[unknown]
    return out

def fix(path, spot, out_path, thr=0.62, rad=0.30, grow=0.035, mask_out=None, mode='soft', lines=True, navy=True):
    im = Image.open(path).convert('RGBA')
    a = np.asarray(im).astype(float) / 255.0
    H, W = a.shape[:2]
    rgb, al = a[..., :3], a[..., 3]
    L = rgb @ LUM
    cx, cy = W * (0.5 + spot[0]), H * (0.5 + spot[1])
    yy, xx = np.mgrid[0:H, 0:W]
    ell = ((xx - cx) / (W * rad)) ** 2 + ((yy - cy) / (H * rad * 0.85)) ** 2 <= 1
    body = al > 0.9
    Lb = nd.gaussian_filter(L * body, 5) / np.maximum(nd.gaussian_filter(body.astype(float), 5), 1e-3)
    ref = np.percentile(Lb[ell & body], 80)
    if mode == 'oval':
        Ls = nd.gaussian_filter(L, 0.8)
        if navy:
            # 深藍橢圓：藍色明顯比紅、綠多（黑色身體、深紫斗篷不算）
            bias = rgb[..., 2] - np.maximum(rgb[..., 0], rgb[..., 1])
            dark = ell & body & (Ls < 0.15) & (nd.gaussian_filter(bias, 0.8) > 0.06)
        else:
            dark = ell & body & (Ls < 0.22) & (rgb[..., 2] >= rgb[..., 0] - 0.02)
        dark = nd.binary_opening(dark, iterations=2)
    else:
        dark = ell & body & (Lb < ref * thr)
    lab, n = nd.label(dark)
    if n == 0:
        return None
    ids = lab[min(H - 1, int(cy)), min(W - 1, int(cx))]
    if ids == 0:
        sizes = nd.sum(dark, lab, range(1, n + 1)); ids = int(np.argmax(sizes)) + 1
    blob = nd.binary_fill_holes(lab == ids)
    hole = nd.binary_dilation(blob, iterations=(3 if mode == 'oval' else max(2, int(W * grow)))) & body
    # 已知顏色：洞外面、不是描邊或深色毛的地方
    sm = np.stack([nd.gaussian_filter(rgb[..., c], 1.5) for c in range(3)], -1)
    ringband = nd.binary_dilation(hole, iterations=int(W * 0.05)) & ~hole & body
    lt = np.percentile(L[ringband], 35) if ringband.any() else 0
    unknown = hole | (ringband & (L < lt)) | (~body & nd.binary_dilation(hole, iterations=int(W * 0.05)))
    F = harmonic(sm, unknown)
    F = np.stack([nd.gaussian_filter(F[..., c], 2) for c in range(3)], -1)
    # 洞裡的描邊：比附近暗很多的細線
    Lsm = nd.gaussian_filter(L, 0.7)
    hpL = Lsm - nd.gaussian_filter(L, 4)
    shade = np.clip(nd.gaussian_filter(L, 8) / max(ref, 1e-3), 0.15, 1.0)
    edge = nd.binary_dilation(blob, iterations=4) & ~nd.binary_erosion(blob, iterations=4)
    line = np.clip((-hpL / shade - 0.10) / 0.12, 0, 1) * hole * ~edge * (1.0 if (lines and mode != 'oval') else 0.0)
    sel = body & (L <= np.percentile(L[body], 4))
    outline = np.median(rgb[sel].reshape(-1, 3), axis=0) if sel.any() else np.array([0.1, 0.08, 0.1])
    fill = F * (1 - line[..., None]) + outline * line[..., None]
    w = np.clip(nd.gaussian_filter(hole.astype(float), W * (0.004 if mode == 'oval' else 0.01)) * 1.6, 0, 1)[..., None] * body[..., None]
    out = rgb * (1 - w) + fill * w
    if mask_out is not None:
        mask_out.append((blob, hole))
    o = np.concatenate([np.clip(out, 0, 1), al[..., None]], -1)
    Image.fromarray((o * 255).round().astype(np.uint8)).save(out_path, 'WEBP', lossless=True, method=6)
    return float(blob.sum()) / (W * H)



def load(p):
    a = np.asarray(Image.open(p).convert('RGBA')).astype(float) / 255.0
    return a[..., :3], a[..., 3]


def blob_mask(rgb, al, spot, thr=0.62, rad=0.30):
    H, W = al.shape
    L = rgb @ LUM
    cx, cy = W * (0.5 + spot[0]), H * (0.5 + spot[1])
    yy, xx = np.mgrid[0:H, 0:W]
    ell = ((xx - cx) / (W * rad)) ** 2 + ((yy - cy) / (H * rad * 0.85)) ** 2 <= 1
    body = al > 0.9
    Lb = nd.gaussian_filter(L * body, 5) / np.maximum(nd.gaussian_filter(body.astype(float), 5), 1e-3)
    ref = np.percentile(Lb[ell & body], 80)
    dark = ell & body & (Lb < ref * thr)
    lab, n = nd.label(dark)
    ids = lab[min(H - 1, int(cy)), min(W - 1, int(cx))]
    if ids == 0:
        sizes = nd.sum(dark, lab, range(1, n + 1)); ids = int(np.argmax(sizes)) + 1
    return nd.binary_fill_holes(lab == ids)


def ellipse_r(blob):
    H, W = blob.shape
    ys, xs = np.nonzero(blob)
    c = np.array([xs.mean(), ys.mean()])
    cov = np.cov(np.stack([xs - c[0], ys - c[1]]))
    ev, evec = np.linalg.eigh(cov)
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.stack([xx - c[0], yy - c[1]], -1) @ evec
    # 半徑：均勻橢圓的變異數 = r²/4
    r = np.sqrt((d[..., 0] / (2 * np.sqrt(ev[0]))) ** 2 + (d[..., 1] / (2 * np.sqrt(ev[1]))) ** 2)
    return r


def smooth01(t):
    t = np.clip(t, 0, 1); return t * t * (3 - 2 * t)


def harmonic2(img, unknown, iters=700):
    out = img.copy(); known = ~unknown
    band = known & nd.binary_dilation(unknown, iterations=3)
    for c in range(3):
        out[..., c][unknown] = out[..., c][band].mean() if band.any() else 0.5
    k = np.array([[0, .25, 0], [.25, 0, .25], [0, .25, 0]])
    for _ in range(iters):
        for c in range(3):
            sm = nd.convolve(out[..., c], k, mode='nearest'); out[..., c][unknown] = sm[unknown]
    return out


def lift(path, spot, out, thr=0.62, smin=0.22):
    rgb, al = load(path)
    blob = blob_mask(rgb, al, spot, thr)
    r = ellipse_r(blob)
    body = al > 0.9
    L = rgb @ LUM
    hole = body & (r < 1.8)
    ring = body & (r >= 1.8) & (r < 2.5)
    lt = np.percentile(L[ring], 30) if ring.any() else 0
    unknown = hole | (ring & (L < lt)) | (~body & (r < 2.5))
    sm = np.stack([nd.gaussian_filter(rgb[..., c], 1.0) for c in range(3)], -1)
    E = harmonic2(sm, unknown)
    E = np.stack([nd.gaussian_filter(E[..., c], 4) for c in range(3)], -1)
    B = np.stack([nd.gaussian_filter(rgb[..., c], 5) for c in range(3)], -1)
    s = (B @ LUM) / np.maximum(E @ LUM, 1e-3)
    s = np.clip(s, smin, 1.0)
    feather = np.clip(1.8 - r, 0, 1) ** 1.0 * body
    s = 1 - (1 - s) * nd.gaussian_filter(feather, 2)
    s = nd.gaussian_filter(s, 3)
    Ln = np.clip(L / s, 0, 1.0)
    # 顏色：亮度照提亮後的；色相彩度往周圍的身體顏色靠（越暗的地方越靠）
    El = np.maximum(E @ LUM, 1e-3)
    chromaE = E / El[..., None]
    chromaO = rgb / np.maximum(L, 1e-3)[..., None]
    k = np.clip((1 - s) / 0.6, 0, 1)[..., None]
    chroma = chromaO * (1 - k) + chromaE * k
    R = np.clip(chroma * Ln[..., None], 0, 1)
    amp = np.clip((1 / s - 1) / 2.5, 0, 1)
    Rb = np.stack([nd.gaussian_filter(R[..., c], 0.9) for c in range(3)], -1)
    R = R * (1 - amp[..., None] * 0.6) + Rb * (amp[..., None] * 0.6)
    o = np.concatenate([R, al[..., None]], -1)
    Image.fromarray((o * 255).round().astype(np.uint8)).save(out, 'WEBP', lossless=True, method=6)

