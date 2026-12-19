#!/usr/bin/env python3
"""產生「亂跑」路線：怪物鏈在畫面上下左右彎來彎去，不再只是一排一排的 S 形。

每條路線走在一個看不見的格子上（格點間距約 160 像素，鏈與鏈之間夠寬），
從畫面上方進場、最後一段往下走到防線。用固定的亂數種子產生，結果永遠一樣，
所以遊戲和伺服器都直接讀 data/layouts.json 的座標，不用各自產生。

每條路線的總長度控制在目標長度附近（同一類路線長度相同＝每關的「進度」固定），
沒走到的格點有一部分會放岩石。

用法：python3 tools/layouts/make_wander.py        → 改寫 data/layouts.json 裡 wander_* 的路線
     python3 tools/layouts/make_wander.py --check → 只檢查檔案是不是最新的
"""
from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LAYOUTS = ROOT / "data" / "layouts.json"

# 格子：x 從 110 到 970（6 欄），y 從 260 到 1380（8 列）
XS = [110, 282, 454, 626, 798, 970]
YS = [260, 420, 580, 740, 900, 1060, 1220, 1380]
END_Y = 1580
RADIUS = 60

# 名稱、種子、欄的範圍（每條鏈一個）、每條鏈要走幾個格點、岩石數
SPECS = [
    ("wander_a", 101, [(0, 5)], [36], 3),
    ("wander_b", 202, [(0, 5)], [36], 3),
    ("wander_c", 303, [(0, 5)], [36], 2),
    ("wander_d", 404, [(0, 5)], [36], 4),
    ("wander_e", 505, [(0, 5)], [36], 2),
    ("wander_f", 606, [(0, 5)], [36], 3),
    ("wander_twin_a", 707, [(0, 2), (3, 5)], [21, 21], 2),
    ("wander_twin_b", 808, [(0, 2), (3, 5)], [21, 21], 2),
    ("wander_triple", 909, [(0, 1), (2, 3), (4, 5)], [14, 14, 14], 0),
]


def walk(rng: random.Random, cols: tuple[int, int], steps: int, tries: int = 4000) -> list[tuple[int, int]] | None:
    """從最上面一列走到最下面一列、不重複經過格點、剛好 steps 個點的路線（隨機深度優先，走不通就退回）。"""
    c0, c1 = cols
    rows = len(YS)

    for _ in range(tries):
        start = (rng.randint(c0, c1), 0)
        path = [start]
        seen = {start}
        budget = [20000]

        def dfs() -> bool:
            budget[0] -= 1
            if budget[0] <= 0:
                return False
            x, y = path[-1]
            if len(path) == steps:
                return y == rows - 1
            # 剩下的步數不夠走到最下面就不用試了
            if (rows - 1 - y) > steps - len(path):
                return False
            moves = [(1, 0), (-1, 0), (0, 1), (0, -1)]
            rng.shuffle(moves)
            # 稍微偏好橫走和往下，路線比較常左右亂跑
            moves.sort(key=lambda m: (m[1] == -1) * 0.6 + rng.random())
            for dx, dy in moves:
                nx, ny = x + dx, y + dy
                if not (c0 <= nx <= c1 and 0 <= ny < rows) or (nx, ny) in seen:
                    continue
                # 不要碰到最下面一列以後又走回去（最後一段要往下接防線）
                if y == rows - 1 and len(path) < steps - 1 and ny == rows - 1 and dx != 0:
                    pass
                path.append((nx, ny))
                seen.add((nx, ny))
                if dfs():
                    return True
                path.pop()
                seen.discard((nx, ny))
            return False

        if dfs():
            return path
    return None


def simplify(points: list[tuple[int, int]]) -> list[list[int]]:
    """只留轉彎的點（直線中間的點拿掉），轉成像素座標，前面加進場點、後面加防線點。"""
    px = [(XS[x], YS[y]) for x, y in points]
    out = [px[0]]
    for i in range(1, len(px) - 1):
        a, b, c = px[i - 1], px[i], px[i + 1]
        if (b[0] - a[0]) * (c[1] - b[1]) != (b[1] - a[1]) * (c[0] - b[0]):
            out.append(b)
    out.append(px[-1])
    first = out[0]
    return [[first[0], -160]] + [[x, y] for x, y in out] + [[px[-1][0], END_Y]]


def polyline_length(pts: list[list[int]]) -> float:
    return sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def build() -> dict:
    out = {}
    for name, seed, col_ranges, steps, n_rocks in SPECS:
        rng = random.Random(seed)
        tracks, used = [], set()
        for k, (cols, n) in enumerate(zip(col_ranges, steps)):
            path = walk(rng, cols, n)
            if path is None:
                raise SystemExit(f"{name}: 找不到 {n} 步的路線")
            used.update(path)
            pts = simplify(path)
            t = {"share": round(1.0 / len(col_ranges), 4), "shape": "points", "radius": RADIUS, "points": pts}
            if k > 0:
                t["delay"] = 200 * k
            tracks.append(t)
        free = [(x, y) for x in range(len(XS)) for y in range(1, len(YS) - 1) if (x, y) not in used]
        rng.shuffle(free)
        rocks = [[XS[x], YS[y], 50] for x, y in sorted(free[:n_rocks])]
        lens = [round(polyline_length(t["points"])) for t in tracks]
        # 多條鏈的路線比較短、同時要顧好幾條：血量倍率和現有的 twin／triple 一樣
        hp_x = {1: 0.92, 2: 0.48, 3: 0.32}[len(tracks)]
        out[name] = {"hp_x": hp_x, "generated": "tools/layouts/make_wander.py", "length_px": lens,
                     "tracks": tracks, "rocks": rocks}
    return out


def main() -> int:
    data = json.loads(LAYOUTS.read_text(encoding="utf-8"))
    new = build()
    merged = {k: v for k, v in data.items() if not k.startswith("wander_")}
    merged.update(new)
    text = json.dumps(merged, ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv:
        if LAYOUTS.read_text(encoding="utf-8") != text:
            print("data/layouts.json 的 wander 路線不是最新的：請執行 tools/layouts/make_wander.py")
            return 1
        print("wander 路線 OK")
        return 0
    LAYOUTS.write_text(text, encoding="utf-8")
    for k, v in new.items():
        print(k, "長度", v["length_px"], "岩石", len(v["rocks"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
