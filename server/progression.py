"""每日任務、成就、七日登入獎勵（伺服器端）。

和遊戲端 scripts/core/progression.gd 是同一套規則、同一份資料（data/balance.json 的 missions）：
連線時由伺服器執行，開發模式時遊戲在本機執行。tests/progression_dump.gd 與
server/tests/test_progression_parity.py 會用同一串事件比對兩邊的結果。

存檔裡的欄位：
    stats         累計次數：battles、clears、kills、boss_clears、hard_clears、hell_clears、upgrades、
                  chests、shop_buys、challenge_clears、raid_attempts、raid_kills
    daily         {day, count:{同上的鍵}, claimed:[任務 id], bonus:bool}；日期換了就重算（UTC，和商店同時換）
    achievements  {成就 id: 已領到第幾階}
    login         {day: 上次領的日期, index: 下一次領第幾天（0~6，循環）}
每天登入領一次，不用連續登入（斷了也不會從頭算），七天一輪。
"""
from __future__ import annotations

import balance

STAT_KEYS = (
    "battles", "clears", "kills", "boss_clears", "hard_clears", "hell_clears", "upgrades",
    "chests", "shop_buys", "challenge_clears", "raid_attempts", "raid_kills",
)


def config() -> dict:
    return balance.config()["missions"]


def _level(profile: dict) -> int:
    return max(1, int(profile.get("progress", {}).get("normal", 0)))


def resolve_reward(profile: dict, reward: dict) -> dict:
    """把 gold_x（以目前普通難度進度的首通金幣為單位）換成實際數字。"""
    gold = int(round(balance.first_clear_gold(_level(profile)) * float(reward.get("gold_x", 0.0))))
    return {
        "gold": gold + int(reward.get("gold", 0)),
        "gems": int(reward.get("gems", 0)),
        "items": {str(k): int(v) for k, v in dict(reward.get("items", {})).items()},
    }


def grant(profile: dict, reward: dict) -> None:
    profile["gold"] = int(profile.get("gold", 0)) + int(reward["gold"])
    profile["gems"] = int(profile.get("gems", 0)) + int(reward["gems"])
    bag = profile.setdefault("items", {})
    for k, n in reward["items"].items():
        bag[k] = int(bag.get(k, 0)) + int(n)


def _daily(profile: dict, day: str) -> dict:
    d = profile.get("daily")
    if not isinstance(d, dict) or d.get("day") != day:
        d = {"day": day, "count": {}, "claimed": [], "bonus": False}
        profile["daily"] = d
    return d


def track(profile: dict, key: str, n: int, day: str) -> None:
    if n <= 0:
        return
    stats = profile.setdefault("stats", {})
    stats[key] = int(stats.get(key, 0)) + int(n)
    d = _daily(profile, day)
    d["count"][key] = int(d["count"].get(key, 0)) + int(n)


def stat_value(profile: dict, stat: str) -> int:
    if stat.startswith("progress."):
        return int(profile.get("progress", {}).get(stat[len("progress."):], 0))
    if stat == "weapons_owned":
        return sum(1 for v in profile.get("weapons", {}).values() if int(v.get("level", 0)) > 0)
    if stat == "turret_level":
        return int(profile.get("turret_level", 1))
    return int(profile.get("stats", {}).get(stat, 0))


def _available(m: dict, profile: dict, online: bool) -> bool:
    if bool(m.get("online", False)) and not online:
        return False
    return int(profile.get("progress", {}).get("normal", 0)) >= int(m.get("unlock_stage", 0))


def kills_cap(stage: int, variant: dict | None = None) -> int:
    """一場最多承認幾隻（分裂機制會多出小怪，所以給格子數的倍數）。"""
    cells = int(balance.stage_params(stage, "normal", variant)["cells"])
    return int(cells * float(config().get("kills_cap_x", 2.0)))


def view(profile: dict, day: str, online: bool) -> dict:
    """任務畫面要顯示的全部內容（不改存檔）。"""
    c = config()
    d = profile.get("daily") if isinstance(profile.get("daily"), dict) and profile["daily"].get("day") == day else {"count": {}, "claimed": [], "bonus": False}
    daily = []
    done = 0
    for m in c["daily"]:
        if not _available(m, profile, online):
            continue
        prog = min(int(m["goal"]), int(d["count"].get(m["stat"], 0)))
        claimed = m["id"] in d["claimed"]
        if claimed:
            done += 1
        daily.append({"id": m["id"], "stat": m["stat"], "goal": int(m["goal"]), "progress": prog,
                      "claimed": claimed, "claimable": prog >= int(m["goal"]) and not claimed,
                      "reward": resolve_reward(profile, m["reward"])})
    need = min(int(c["daily_bonus"]["need"]), len(daily))
    bonus = {"need": need, "done": done, "claimed": bool(d.get("bonus", False)),
             "claimable": done >= need and not bool(d.get("bonus", False)),
             "reward": resolve_reward(profile, c["daily_bonus"]["reward"])}
    ach = []
    claimed_tiers = profile.get("achievements", {}) if isinstance(profile.get("achievements"), dict) else {}
    for a in c["achievements"]:
        if bool(a.get("online", False)) and not online:
            continue
        tier = int(claimed_tiers.get(a["id"], 0))
        goals = list(a["goals"])
        value = stat_value(profile, a["stat"])
        maxed = tier >= len(goals)
        goal = int(goals[min(tier, len(goals) - 1)])
        ach.append({"id": a["id"], "stat": a["stat"], "tier": tier, "tiers": len(goals), "goal": goal,
                    "progress": min(value, goal), "maxed": maxed, "claimable": (not maxed) and value >= goal,
                    "reward": {} if maxed else resolve_reward(profile, _ach_reward(a, tier))})
    login = profile.get("login", {}) if isinstance(profile.get("login"), dict) else {}
    index = int(login.get("index", 0)) % len(c["login"])
    claimed_today = login.get("day") == day
    show = (index - 1) % len(c["login"]) if claimed_today else index
    return {
        "day": day,
        "daily": daily,
        "bonus": bonus,
        "achievements": ach,
        "login": {"index": show, "claimed_today": claimed_today,
                  "rewards": [resolve_reward(profile, r) for r in c["login"]]},
    }


def _ach_reward(a: dict, tier: int) -> dict:
    r = {"gems": int(a["gems"][tier])}
    items = {str(k): int(v) for k, v in a.get("items_each", {}).items()}
    if tier == len(a["goals"]) - 1 and a.get("items_last"):
        for k, v in a["items_last"].items():
            items[str(k)] = items.get(str(k), 0) + int(v)
    if items:
        r["items"] = items
    return r


def claim_daily(profile: dict, mission_id: str, day: str, online: bool) -> dict:
    """回傳 {"error": ""} 加上 reward，或 {"error": 代碼}。"""
    c = config()
    m = next((x for x in c["daily"] if x["id"] == mission_id), None)
    if m is None or not _available(m, profile, online):
        return {"error": "bad_mission"}
    d = _daily(profile, day)
    if mission_id in d["claimed"]:
        return {"error": "already_claimed"}
    if int(d["count"].get(m["stat"], 0)) < int(m["goal"]):
        return {"error": "not_done"}
    reward = resolve_reward(profile, m["reward"])
    d["claimed"].append(mission_id)
    grant(profile, reward)
    return {"error": "", "reward": reward}


def claim_bonus(profile: dict, day: str, online: bool) -> dict:
    v = view(profile, day, online)["bonus"]
    if v["claimed"]:
        return {"error": "already_claimed"}
    if not v["claimable"]:
        return {"error": "not_done"}
    d = _daily(profile, day)
    d["bonus"] = True
    reward = resolve_reward(profile, config()["daily_bonus"]["reward"])
    grant(profile, reward)
    return {"error": "", "reward": reward}


def claim_achievement(profile: dict, ach_id: str, online: bool) -> dict:
    a = next((x for x in config()["achievements"] if x["id"] == ach_id), None)
    if a is None or (bool(a.get("online", False)) and not online):
        return {"error": "bad_mission"}
    tiers = profile.setdefault("achievements", {})
    tier = int(tiers.get(ach_id, 0))
    if tier >= len(a["goals"]):
        return {"error": "already_claimed"}
    if stat_value(profile, a["stat"]) < int(a["goals"][tier]):
        return {"error": "not_done"}
    reward = resolve_reward(profile, _ach_reward(a, tier))
    tiers[ach_id] = tier + 1
    grant(profile, reward)
    return {"error": "", "reward": reward}


def claim_login(profile: dict, day: str) -> dict:
    login = profile.get("login")
    if not isinstance(login, dict):
        login = {"day": "", "index": 0}
    if login.get("day") == day:
        return {"error": "already_claimed"}
    rewards = config()["login"]
    index = int(login.get("index", 0)) % len(rewards)
    reward = resolve_reward(profile, rewards[index])
    profile["login"] = {"day": day, "index": (index + 1) % len(rewards)}
    grant(profile, reward)
    return {"error": "", "reward": reward, "index": index}


def count_claimable(profile: dict, day: str, online: bool) -> int:
    """大廳按鈕上的紅點數字。"""
    v = view(profile, day, online)
    n = sum(1 for m in v["daily"] if m["claimable"]) + sum(1 for a in v["achievements"] if a["claimable"])
    n += 1 if v["bonus"]["claimable"] else 0
    n += 0 if v["login"]["claimed_today"] else 1
    return n
