#!/usr/bin/env python3
"""經濟模擬：每日任務、七日登入、每日挑戰加進來之後，玩家的砲台等級會比「建議戰力」超前多少，
每天拿到多少寶石、可以買多少東西。用伺服器的同一套公式（server/balance.py、server/progression.py）。

    python3 tools/balance/economy_report.py [輸出 JSONL]

假設：玩家每天打到「當天的新關卡數」那麼多新關（3、6、10 關/天三種），每天把能做的每日任務、全勤、登入獎勵、
每日挑戰都做完；金幣全部拿去升砲台（和建議戰力的算法一樣），寶石不花。
建議戰力的砲台等級（balance.expected_turret_level）只算首通金幣，所以超前的部分就是任務帶來的。
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "server"))

import balance  # noqa: E402
import progression  # noqa: E402


def daily_extra(highest: int, online: bool) -> dict:
    """一天把任務、全勤、登入（七天平均）、每日挑戰都做完，額外拿到的金幣與寶石。"""
    profile = {"progress": {"normal": highest}}
    c = progression.config()
    gold = gems = 0.0
    done = 0
    for m in c["daily"]:
        if not progression._available(m, profile, online):
            continue
        r = progression.resolve_reward(profile, m["reward"])
        gold += r["gold"]
        gems += r["gems"]
        done += 1
    if done >= min(int(c["daily_bonus"]["need"]), done):
        gems += progression.resolve_reward(profile, c["daily_bonus"]["reward"])["gems"]
    for r in c["login"]:
        rr = progression.resolve_reward(profile, r)
        gold += rr["gold"] / len(c["login"])
        gems += rr["gems"] / len(c["login"])
    info = balance.challenge_info("20270101", highest)
    if info:
        gold += info["rewards"]["gold"]
        gems += info["rewards"]["gems"]
    return {"gold": gold, "gems": gems}


def simulate(per_day: int, days: int, missions: bool, online: bool = True) -> list:
    level, gold, highest, gems = 1, 0.0, 0, 0.0
    rows = []
    for day in range(1, days + 1):
        for _ in range(per_day):
            if highest >= balance.max_stage():
                break
            highest += 1
            r = balance.stage_rewards(highest, "normal", True, True, "cannon")
            gold += r["gold"]
            gems += r["gems"]
        if missions:
            extra = daily_extra(highest, online)
            gold += extra["gold"]
            gems += extra["gems"]
        while level < balance.turret_level_max() and gold >= balance.upgrade_cost(level):
            gold -= balance.upgrade_cost(level)
            level += 1
        expected = balance.expected_turret_level(highest + 1)
        rows.append({"per_day": per_day, "missions": missions, "day": day, "highest": highest, "turret": level,
                     "expected": expected, "lead": level - expected, "gems": round(gems)})
    return rows


def main() -> None:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else None
    rows = []
    print("每天新關數 | 第 7 天 | 第 14 天 | 第 30 天 | 砲台最多超前 | 30 天累計寶石（含首通）")
    for per_day in (3, 6, 10):
        sim = simulate(per_day, 30, True)
        rows += sim
        pick = {r["day"]: r for r in sim}
        lead_max = max(r["lead"] for r in sim)
        print(f"{per_day} 關/天 | 第 {pick[7]['highest']} 關 超前 {pick[7]['lead']:+d} 級 | 第 {pick[14]['highest']} 關 超前 {pick[14]['lead']:+d} 級 | "
              f"第 {pick[30]['highest']} 關 超前 {pick[30]['lead']:+d} 級 | {lead_max:+d} 級 | {pick[30]['gems']}")
    for h in (10, 50, 100, 150, 199):
        e = daily_extra(h, True)
        print(f"第 {h} 關的玩家每天額外：金幣 {e['gold']:.0f}（= 首通金幣 × {e['gold'] / balance.first_clear_gold(h):.2f}）、寶石 {e['gems']:.1f}")
    if out:
        out.write_text("\n".join(json.dumps(r, ensure_ascii=False) for r in rows) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
