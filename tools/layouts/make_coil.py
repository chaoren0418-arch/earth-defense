#!/usr/bin/env python3
"""0.12 路線改版（REN：轉彎更急、髮夾彎、繞圈、交叉，最後一樣走到畫面下方的指揮官）。

產生 coil_* 路線寫進 data/layouts.json：
  髮夾彎（直向、橫向）：一道一道緊貼的來回，道與道之間 160 像素（剛好一條鏈的寬度）
  螺旋：從外圈繞進中心，再從中心直直往下穿過外圈走到防線（會交叉）
  繞圈：一路打圈圈前進（每一圈都和自己交叉），像參考圖的花瓣
每條路線的長度對齊舊路線（單鏈約 5900、雙鏈約 3600、三鏈約 2460 像素），所以血量倍率和過關時間不用重調。
座標直接寫成密集的點（radius 1），遊戲和伺服器讀同一份。

用法：python3 tools/layouts/make_coil.py           → 改寫 data/layouts.json 的 coil_* 路線
     python3 tools/layouts/make_coil.py --check   → 只檢查是不是最新的
     python3 tools/layouts/make_coil.py --preview 資料夾 → 另外畫預覽圖（需要 PIL）
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LAYOUTS = ROOT / "data" / "layouts.json"
END_Y = 1580
TOP = -160
STEP = 14.0  # 圓弧取點間距
TARGET = {1: 5900.0, 2: 3600.0, 3: 2460.0}


class Pen:
    def __init__(self, x: float, y: float):
        self.pts = [(x, y)]

    @property
    def pos(self):
        return self.pts[-1]

    def line(self, x: float, y: float):
        self.pts.append((x, y))
        return self

    def arc(self, cx: float, cy: float, r: float, a0: float, sweep: float):
        n = max(4, int(abs(sweep) * r / STEP))
        for i in range(1, n + 1):
            a = a0 + sweep * i / n
            self.pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        return self


def length(pts) -> float:
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def vertical_hairpin(lanes: list[float], top: float, bottom: float) -> list:
    """直向髮夾彎：從上方進第一道往下，到底 U 轉往上，…最後一道一路往下到防線。"""
    p = Pen(lanes[0], TOP)
    for i, x in enumerate(lanes):
        down = i % 2 == 0
        last = i == len(lanes) - 1
        if last:
            p.line(x, END_Y)
            break
        y_end = bottom if down else top
        p.line(x, y_end)
        nx = lanes[i + 1]
        r = abs(nx - x) / 2
        cx = (x + nx) / 2
        # 往下走到底：下半圓（從左到右是 π → 0）
        if down:
            p.arc(cx, y_end, r, math.pi if nx > x else 0.0, -math.pi if nx > x else math.pi)
        else:
            p.arc(cx, y_end, r, math.pi if nx > x else 0.0, math.pi if nx > x else -math.pi)
    return p.pts


def horizontal_hairpin(rows: list[float], left: float, right: float, start_left: bool, exit_x: float | None = None) -> list:
    """橫向髮夾彎（排距 160 的緊密 S 形），最後一排走完往下到防線。"""
    x0 = left if start_left else right
    p = Pen(x0, TOP)
    for i, y in enumerate(rows):
        going_right = (i % 2 == 0) == start_left
        xa = left if going_right else right
        xb = right if going_right else left
        p.line(xa, y)
        last = i == len(rows) - 1
        if last:
            xe = xb if exit_x is None else exit_x
            p.line(xe, y)
            p.line(xe, END_Y)
            break
        p.line(xb, y)
        ny = rows[i + 1]
        r = (ny - y) / 2
        if going_right:
            p.arc(xb, y + r, r, -math.pi / 2, math.pi)
        else:
            p.arc(xb, y + r, r, -math.pi / 2, -math.pi)
    return p.pts


def spiral(x0: float, y0: float, x1: float, y1: float, laps: int, inset: float, r: float, clockwise: bool) -> list:
    """圓角矩形螺旋往內繞，再從中心往下穿過外圈到防線（交叉）。"""
    pts = []
    sx = x1 if clockwise else x0
    pts.append((sx, TOP))
    for k in range(laps):
        a, b, c, d = x0 + k * inset, y0 + k * inset, x1 - k * inset, y1 - k * inset
        if c - a < 2 * r + 40 or d - b < 2 * r + 40:
            break
        # 順時針：右上角往下 → 右下 → 左下 → 左上 → 回到右上（下一圈往內縮）
        if clockwise:
            corners = [(c, d, 0), (a, d, 1), (a, b + (inset if k < laps - 1 else 0), 2), (c - inset if k < laps - 1 else c, b, 3)]
            if k == 0:
                pts.append((c, b + r))
            p = Pen(*pts[-1])
            p.pts = pts
            p.line(c, d - r).arc(c - r, d - r, r, 0.0, math.pi / 2)
            p.line(a + r, d).arc(a + r, d - r, r, math.pi / 2, math.pi / 2)
            ny = b + inset if k < laps - 1 else b
            p.line(a, b + r).arc(a + r, b + r, r, math.pi, math.pi / 2)
            if k < laps - 1:
                p.line(c - inset - r, b).arc(c - inset - r, b + r, r, -math.pi / 2, math.pi / 2)
            pts = p.pts
        else:
            if k == 0:
                pts.append((a, b + r))
            p = Pen(*pts[-1])
            p.pts = pts
            p.line(a, d - r).arc(a + r, d - r, r, math.pi, -math.pi / 2)
            p.line(c - r, d).arc(c - r, d - r, r, math.pi / 2, -math.pi / 2)
            p.line(c, b + r).arc(c - r, b + r, r, 0.0, -math.pi / 2)
            if k < laps - 1:
                p.line(a + inset + r, b).arc(a + inset + r, b + r, r, -math.pi / 2, -math.pi / 2)
            pts = p.pts
    # 從中心往下：最後一圈停在上緣，轉 90 度往下直穿外圈到防線（會交叉）
    last = pts[-1]
    cx = (x0 + x1) / 2
    p = Pen(*last)
    p.pts = pts
    rr = 60.0
    if clockwise:
        p.line(cx - rr, last[1]).arc(cx - rr, last[1] + rr, rr, -math.pi / 2, math.pi / 2)
    else:
        p.line(cx + rr, last[1]).arc(cx + rr, last[1] + rr, rr, -math.pi / 2, -math.pi / 2)
    p.line(cx, END_Y)
    return p.pts


def loops(cx_from: float, cx_to: float, cy: float, a: float, b: float) -> list:
    """一路打圈圈橫著前進（長幅擺線，每一圈都和自己交叉）。"""
    out = []
    direction = 1 if cx_to > cx_from else -1
    total = abs(cx_to - cx_from)
    theta = 0.0
    while a * theta <= total:
        x = cx_from + direction * (a * theta - b * math.sin(theta))
        y = cy - b * math.cos(theta)
        out.append((x, y))
        theta += STEP / max(b, 1.0)
    return out


def loopy(bands: list[float], left: float, right: float, a: float, b: float, start_left: bool) -> list:
    pts = [((left if start_left else right), TOP)]
    for i, cy in enumerate(bands):
        going_right = (i % 2 == 0) == start_left
        xa, xb = (left, right) if going_right else (right, left)
        seg = loops(xa, xb, cy, a, b)
        pts += seg
    last = pts[-1]
    pts.append((last[0], last[1] + 80))
    pts.append((last[0], END_Y))
    return pts


def loopy_down(cx: float, y_from: float, a: float, b: float) -> list:
    """往下打圈圈（直的一串花瓣），最後直直到防線。"""
    pts = [(cx, TOP)]
    theta = 0.0
    while True:
        y = y_from + a * theta - b * math.sin(theta)
        x = cx - b * math.cos(theta) + b
        if y > END_Y - 220:
            break
        pts.append((x, y))
        theta += STEP / max(b, 1.0)
    pts.append((pts[-1][0], END_Y))
    return pts


def fit(make, lo: float, hi: float, target: float, iters: int = 40):
    """二分搜尋參數，讓路線長度接近目標。make(參數) → 點列，長度隨參數遞增。"""
    rising = length(make(hi)) > length(make(lo))
    for _ in range(iters):
        mid = (lo + hi) / 2
        if (length(make(mid)) < target) == rising:
            lo = mid
        else:
            hi = mid
    best = None
    for v in [lo + (hi - lo) * k / 40.0 for k in range(41)] + [(lo + hi) / 2]:
        cand = make(v)
        if best is None or abs(length(cand) - target) < abs(length(best) - target):
            best = cand
    pts = best
    if abs(length(pts) - target) > 250:
        raise SystemExit(f"路線長度對不上：{length(pts):.0f} ≠ {target:.0f}")
    return pts


def rounded(pts) -> list:
    out = []
    for x, y in pts:
        q = [round(x), round(y)]
        if not out or out[-1] != q:
            out.append(q)
    return out


def track(pts, share: float, delay: int = 0) -> dict:
    t = {"share": share, "shape": "points", "radius": 1, "points": rounded(pts)}
    if delay:
        t["delay"] = delay
    return t


def build() -> dict:
    out = {}
    one = TARGET[1]
    # 1. 直向髮夾彎（左進右出、右進左出）：6 道，調整上下緣讓長度對齊
    lanes = [120, 260, 400, 540, 680, 820, 960]
    out["coil_pin_l"] = [fit(lambda bot: vertical_hairpin(lanes, 300, bot), 450, 1400, one)]
    out["coil_pin_r"] = [fit(lambda bot: vertical_hairpin(lanes[::-1], 300, bot), 450, 1400, one)]
    # 2. 橫向緊密 S 形：排距 160，調整左右寬度
    rows = [270, 430, 590, 750, 910, 1070]
    out["coil_zig_l"] = [fit(lambda w: horizontal_hairpin(rows, 540 - w, 540 + w, True), 150, 460, one)]
    out["coil_zig_r"] = [fit(lambda w: horizontal_hairpin(rows, 540 - w, 540 + w, False), 150, 460, one)]
    # 3. 螺旋（順時針、逆時針）：調整外框高度
    out["coil_spiral_cw"] = [fit(lambda h: spiral(110, 230, 970, 230 + h, 3, 165, 75, True), 500, 1250, one)]
    out["coil_spiral_ccw"] = [fit(lambda h: spiral(110, 230, 970, 230 + h, 3, 165, 75, False), 500, 1250, one)]
    # 4. 打圈圈：兩條橫帶，調整每圈前進量
    out["coil_loop_l"] = [fit(lambda a: loopy([430, 930], 230, 850, a, 160, True), 20, 160, one)]
    out["coil_loop_r"] = [fit(lambda a: loopy([430, 930], 230, 850, a, 160, False), 20, 160, one)]
    # 雙鏈
    two = TARGET[2]
    out["coil_twin_pin"] = [fit(lambda bot: vertical_hairpin([120, 260, 400], 300, bot), 450, 1500, two),
                            fit(lambda bot: vertical_hairpin([960, 820, 680], 300, bot), 450, 1500, two)]
    out["coil_twin_loop"] = [fit(lambda a: loopy_down(150, 160, a, 120), 15, 200, two),
                             fit(lambda a: loopy_down(690, 160, a, 120), 15, 200, two)]
    # 三鏈
    three = TARGET[3]
    out["coil_triple"] = [fit(lambda a: loopy_down(110, 200, a, 85), 15, 220, three),
                          fit(lambda a: loopy_down(455, 200, a, 85), 15, 220, three),
                          fit(lambda a: loopy_down(800, 200, a, 85), 15, 220, three)]
    result = {}
    for name, tracks in out.items():
        n = len(tracks)
        share = round(1.0 / n, 4)
        ts = [track(t, share, 200 * k) for k, t in enumerate(tracks)]
        # 長度和舊路線差一點時，血量倍率照長度比例調（路線越長、怪物走越久，血量給多一點）
        avg = sum(length(t["points"]) for t in ts) / n
        hp_x = round({1: 0.92, 2: 0.48, 3: 0.32}[n] * avg / TARGET[n], 3)
        result[name] = {"hp_x": hp_x, "generated": "tools/layouts/make_coil.py",
                        "length_px": [round(length(t["points"])) for t in ts], "tracks": ts, "rocks": []}
    return result


def preview(folder: str, layouts: dict) -> None:
    from PIL import Image, ImageDraw
    Path(folder).mkdir(parents=True, exist_ok=True)
    for name, lay in layouts.items():
        im = Image.new("RGB", (540, 960), (40, 34, 30))
        d = ImageDraw.Draw(im)
        cols = [(240, 190, 80), (120, 200, 255), (255, 140, 160)]
        for k, t in enumerate(lay["tracks"]):
            pts = [(x / 2, y / 2) for x, y in t["points"]]
            d.line(pts, fill=cols[k], width=36, joint="curve")
            d.line(pts, fill=(60, 40, 20), width=2)
        d.line([(0, END_Y / 2), (540, END_Y / 2)], fill=(255, 80, 80), width=2)
        d.text((10, 10), f"{name} {lay['length_px']}", fill=(255, 255, 255))
        im.save(f"{folder}/{name}.png")


def main() -> int:
    data = json.loads(LAYOUTS.read_text(encoding="utf-8"))
    new = build()
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1], new)
    merged = {k: v for k, v in data.items() if not k.startswith("coil_")}
    merged.update(new)
    text = json.dumps(merged, ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv:
        if LAYOUTS.read_text(encoding="utf-8") != text:
            print("data/layouts.json 的 coil 路線不是最新的：請執行 tools/layouts/make_coil.py")
            return 1
        print("coil 路線 OK")
        return 0
    LAYOUTS.write_text(text, encoding="utf-8")
    for k, v in new.items():
        print(k, "長度", v["length_px"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
