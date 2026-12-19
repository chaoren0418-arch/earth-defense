#!/usr/bin/env python3
"""平衡模擬總控：平行跑 tests/balance_sim.gd，彙整成表格。

用法：
    GODOT=/path/to/godot python3 tools/run_balance.py --stages 1-200/10 --weapons all \
        --offsets 0,-5,-10 --seeds 3 --bot chase --out docs/balance/run.jsonl

--stages 支援 "1,5,10" 或 "1-200/10"（1 到 200 每 10 關取一關，另外一定包含頭尾）。
結果每場一行 JSON 存到 --out，並在終端機印出摘要。
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def parse_stages(text: str) -> list[int]:
    stages: set[int] = set()
    for part in text.split(","):
        part = part.strip()
        if "-" in part:
            rng, _, step = part.partition("/")
            lo, hi = (int(x) for x in rng.split("-"))
            step_n = int(step or 1)
            stages.update(range(lo, hi + 1, step_n))
            stages.update({lo, hi})
        elif part:
            stages.add(int(part))
    return sorted(stages)


def run_chunk(godot: str, stages: list[int], args) -> list[dict]:
    cmd = [
        godot, "--headless", "--path", str(ROOT), "--fixed-fps", "60",
        "--script", "res://tests/balance_sim.gd", "--",
        "stages=" + ",".join(map(str, stages)),
        "weapons=" + args.weapons,
        "offsets=" + args.offsets,
        "seeds=" + str(args.seeds),
        "bot=" + args.bot,
        "difficulties=" + args.difficulties,
    ] + [x for x in args.extra]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=3600)
    rows = []
    for line in out.stdout.splitlines():
        if line.startswith("SIM "):
            rows.append(json.loads(line[4:]))
    if out.returncode != 0 or "SCRIPT ERROR" in out.stderr + out.stdout:
        sys.stderr.write(out.stdout[-2000:] + out.stderr[-2000:])
    return rows


def summarize(rows: list[dict]) -> str:
    groups = defaultdict(list)
    for r in rows:
        groups[(r["stage"], r.get("difficulty", "normal"), r["weapon"], r["offset"])].append(r)
    lines = ["關卡 難度 武器 等級差 場數 過關率 平均時間 平均最大危險度"]
    for key in sorted(groups):
        g = groups[key]
        win = sum(r["cleared"] for r in g) / len(g)
        t = sum(r["time"] for r in g) / len(g)
        d = sum(r["max_danger"] for r in g) / len(g)
        lines.append(f"{key[0]:>4} {key[1]:<6} {key[2]:<11} {key[3]:>4} {len(g):>3} {win:6.0%} {t:7.1f} {d:7.2f}")
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--stages", default="1-200/10")
    ap.add_argument("--weapons", default="all")
    ap.add_argument("--offsets", default="0")
    ap.add_argument("--seeds", type=int, default=3)
    ap.add_argument("--bot", default="chase")
    ap.add_argument("--difficulties", default="normal")
    ap.add_argument("--extra", nargs="*", default=[], help="額外傳給模擬的參數，例：layout=twin hp_x=0.8（校準用）")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 2)
    ap.add_argument("--out", default="")
    ap.add_argument("--quiet", action="store_true")
    args = ap.parse_args()
    godot = os.environ.get("GODOT")
    if not godot:
        sys.exit("請設定環境變數 GODOT 為 Godot 4.8 執行檔路徑")
    stages = parse_stages(args.stages)
    chunks = [stages[i::args.jobs] for i in range(args.jobs) if stages[i::args.jobs]]
    rows: list[dict] = []
    with ThreadPoolExecutor(max_workers=len(chunks)) as ex:
        for part in ex.map(lambda c: run_chunk(godot, c, args), chunks):
            rows.extend(part)
    if args.out:
        Path(args.out).parent.mkdir(parents=True, exist_ok=True)
        with open(args.out, "w", encoding="utf-8") as f:
            for r in sorted(rows, key=lambda r: (r["stage"], r.get("difficulty", ""), r["weapon"], r["offset"], r["seed"])):
                f.write(json.dumps(r, ensure_ascii=False) + "\n")
    if not args.quiet:
        print(summarize(rows))


if __name__ == "__main__":
    main()
