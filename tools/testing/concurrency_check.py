#!/usr/bin/env python3
"""多個伺服器行程共用一個資料庫時，同時打進來的請求會不會出錯（PostgreSQL 版的正確性檢查）。

    python3 server/app.py --port 8801 --db postgresql://... --trust-client-time --auth-per-min 100000 --api-per-sec 100000 &
    python3 server/app.py --port 8802 --db postgresql://... （同上）&
    python3 tools/testing/concurrency_check.py --url http://127.0.0.1:8801 --url http://127.0.0.1:8802

檢查：
  1. 同一台裝置同時第一次登入 20 次（分散到各行程）→ 只建一個帳號。
  2. 同一張開戰憑證同時回報 20 次 → 只有一次拿到獎勵。
  3. 40 個玩家同時加入同一個公會（上限 30 人）→ 最後剛好 30 人，沒有超過。
  4. 同一個玩家同時 20 個請求改存檔 → 存檔的修訂號剛好加 20（沒有互相覆蓋）。
全部通過時最後一行印 ALL OK，否則印 FAIL 並以狀態碼 1 結束。
"""
from __future__ import annotations

import argparse
import json
import sys
import threading
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "server"))
import balance  # noqa: E402


def call(url, method, path, body=None, token=None):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url + path, data=data, method=method)
    req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.status, json.loads(r.read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")
    except OSError as e:  # 連線被拒絕或被斷線
        return 0, {"error": type(e).__name__}


def together(n, fn):
    """n 個執行緒在同一瞬間開始跑 fn(i)，回傳每個結果。"""
    start = threading.Barrier(n)
    out = [None] * n

    def run(i):
        start.wait()
        out[i] = fn(i)

    ts = [threading.Thread(target=run, args=(i,)) for i in range(n)]
    for t in ts:
        t.start()
    for t in ts:
        t.join()
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--url", action="append", required=True)
    args = ap.parse_args()
    urls = args.url
    pick = lambda i: urls[i % len(urls)]  # noqa: E731
    ok = True

    def check(name, cond, detail=""):
        nonlocal ok
        print(("OK   " if cond else "FAIL ") + name + (f"（{detail}）" if detail else ""))
        ok = ok and cond

    # 1. 同一台裝置同時第一次登入
    res = together(20, lambda i: call(pick(i), "POST", "/api/v1/auth/guest", {"device_id": "race-device-000001", "nickname": "同時"}))
    ids = {d["profile"]["player_id"] for s, d in res if s == 200}
    check("同一台裝置同時登入 20 次只建一個帳號", len(ids) == 1 and all(s == 200 for s, _ in res),
          f"狀態 {sorted({s for s, _ in res})}，帳號 {len(ids)} 個")

    # 2. 同一張開戰憑證同時回報
    token = res[0][1]["token"]
    s, b = call(urls[0], "POST", "/api/v1/battles/start", {"stage": 1, "difficulty": "normal", "weapon": "cannon"}, token)
    secs = balance.min_clear_seconds(1, "normal") + 30
    _, before = call(urls[0], "GET", "/api/v1/profile", token=token)
    res = together(20, lambda i: call(pick(i), "POST", "/api/v1/battles/result",
                                      {"battle_id": b["battle_id"], "cleared": True, "duration_sec": secs}, token))
    wins = [d for st, d in res if st == 200]
    _, after = call(urls[0], "GET", "/api/v1/profile", token=token)
    gained = after["profile"]["gold"] - before["profile"]["gold"]
    check("同一張開戰憑證同時回報 20 次只算一次", len(wins) == 1 and gained == wins[0]["result"]["gold"],
          f"成功 {len(wins)} 次，金幣增加 {gained}")

    # 3. 40 人同時加入同一個公會
    cap = int(balance.raid_config()["guild_max"])
    players = together(41, lambda i: call(pick(i), "POST", "/api/v1/auth/guest", {"device_id": f"race-guild-{i:06d}", "nickname": f"會員{i}"}))
    leader = players[0][1]["token"]
    s, g = call(urls[0], "POST", "/api/v1/guilds/create", {"name": "同時公會"}, leader)
    _, view = call(urls[0], "GET", "/api/v1/social", token=leader)
    code = view["guild"]["code"]
    res = together(40, lambda i: call(pick(i), "POST", "/api/v1/guilds/join", {"code": code}, players[i + 1][1]["token"]))
    joined = sum(1 for st, _ in res if st == 200)
    _, view = call(urls[-1], "GET", "/api/v1/social", token=leader)
    members = len(view["guild"]["members"])
    check(f"40 人同時加入上限 {cap} 人的公會", members == cap and joined == cap - 1,
          f"加入成功 {joined} 人，公會 {members} 人")

    # 4. 同一個玩家同時改存檔
    _, p0 = call(urls[0], "GET", "/api/v1/profile", token=token)
    res = together(20, lambda i: call(pick(i), "POST", "/api/v1/weapon/select", {"weapon": "cannon"}, token))
    _, p1 = call(urls[0], "GET", "/api/v1/profile", token=token)
    done = sum(1 for st, _ in res if st == 200)
    check("同一個玩家同時 20 個請求都寫進存檔", done == 20 and p1["profile"]["revision"] - p0["profile"]["revision"] == 20,
          f"成功 {done} 次，修訂號 +{p1['profile']['revision'] - p0['profile']['revision']}")

    print("ALL OK" if ok else "FAIL")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
