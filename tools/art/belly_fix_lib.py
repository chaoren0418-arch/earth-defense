import sys, json, numpy as np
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

def fix(path, spot, out_path, thr=0.62, rad=0.30, grow=0.035, mask_out=None, mode='soft', lines=True):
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

if __name__ == '__main__':
    print(fix(sys.argv[1], json.loads(sys.argv[2]), sys.argv[3]))
