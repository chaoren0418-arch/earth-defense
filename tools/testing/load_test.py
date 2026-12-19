#!/usr/bin/env python3
"""伺服器壓力測試：模擬很多玩家同時登入、打關、看任務、排行榜、信箱。

    python3 server/app.py --port 8799 --db /tmp/load.db --trust-client-time --auth-per-min 100000 --log off &
    python3 tools/testing/load_test.py --url http://127.0.0.1:8799 --players 100 --seconds 30

伺服器要開 --trust-client-time（測試時不真的花幾十秒打一關）。--auth-per-min 調高是因為所有假玩家都來自同一個 IP。
每個假玩家的動作：登入 → 重複（開戰、回報過關、看任務、偶爾看排行榜和信箱、偶爾升級砲台）。
輸出：每秒請求數、各 API 的延遲（中位數、95%、99%）、錯誤數。
"""
from __future__ import annotations

import argparse
import json
import random
import statistics
import sys
import threading
import time
import urllib.error
import urllib.request
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "server"))
import balance  # noqa: E402


class Stats:
    def __init__(self):
        self.lock = threading.Lock()
        self.lat = defaultdict(list)
        self.errors = defaultdict(int)

    def add(self, name: str, ms: float, ok: bool, code=None):
        with self.lock:
            self.lat[name].append(ms)
            if not ok:
                self.errors[f"{name} {code}"] += 1


def call(base, method, path, body=None, token=None, stats=None, name=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(base + path, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    t0 = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            out = json.loads(r.read())
            ok, code = True, r.status
    except urllib.error.HTTPError as e:
        out, ok, code = json.loads(e.read() or b"{}"), False, e.code
    except Exception as e:  # noqa: BLE001
        out, ok, code = {}, False, type(e).__name__
    if stats:
        stats.add(name or path, (time.perf_counter() - t0) * 1000, ok, code)
    return ok, out


def player(base, idx, deadline, stats):
    ok, d = call(base, "POST", "/api/v1/auth/guest", {"device_id": f"load-{idx:06d}-{random.random():.6f}", "nickname": f"壓測{idx}"},
                 stats=stats, name="login")
    if not ok:
        return
    tok = d["token"]
    stage = 1
    rng = random.Random(idx)
    while time.time() < deadline:
        ok, d = call(base, "POST", "/api/v1/battles/start", {"stage": stage, "difficulty": "normal", "weapon": "cannon"}, tok, stats, "battle_start")
        if ok:
            secs = balance.min_clear_seconds(stage, "normal") + 1
            ok, d = call(base, "POST", "/api/v1/battles/result", {"battle_id": d["battle_id"], "cleared": True, "duration_sec": secs, "kills": 30},
                         tok, stats, "battle_result")
            if ok and stage < 30:
                stage += 1
        call(base, "GET", "/api/v1/missions", token=tok, stats=stats, name="missions")
        r = rng.random()
        if r < 0.3:
            call(base, "GET", "/api/v1/ranking?board=normal&scope=global", token=tok, stats=stats, name="ranking")
        elif r < 0.5:
            call(base, "GET", "/api/v1/mail", token=tok, stats=stats, name="mail")
        elif r < 0.7:
            call(base, "POST", "/api/v1/turret/upgrade", {}, tok, stats, "upgrade")
        time.sleep(rng.uniform(0.0, 0.2))


def pct(xs, p):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(len(xs) * p))]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", required=True)
    ap.add_argument("--players", type=int, default=50)
    ap.add_argument("--seconds", type=float, default=30)
    ap.add_argument("--json", default="")
    args = ap.parse_args()
    stats = Stats()
    deadline = time.time() + args.seconds
    t0 = time.time()
    threads = [threading.Thread(target=player, args=(args.url, i, deadline, stats), daemon=True) for i in range(args.players)]
    for t in threads:
        t.start()
        time.sleep(0.01)
    for t in threads:
        t.join()
    elapsed = time.time() - t0
    total = sum(len(v) for v in stats.lat.values())
    errors = sum(stats.errors.values())
    print(f"{args.players} 個玩家、{elapsed:.0f} 秒：{total} 個請求（每秒 {total / elapsed:.0f} 個），錯誤 {errors}")
    report = {"players": args.players, "seconds": round(elapsed, 1), "requests": total, "rps": round(total / elapsed, 1),
              "errors": dict(stats.errors), "apis": {}}
    for name, xs in sorted(stats.lat.items()):
        row = {"n": len(xs), "p50": round(statistics.median(xs), 1), "p95": round(pct(xs, 0.95), 1), "p99": round(pct(xs, 0.99), 1)}
        report["apis"][name] = row
        print(f"  {name:14s} {row['n']:6d} 次  中位數 {row['p50']:6.1f} ms  95% {row['p95']:6.1f} ms  99% {row['p99']:6.1f} ms")
    for k, n in stats.errors.items():
        print("  錯誤", k, n)
    if args.json:
        Path(args.json).write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
