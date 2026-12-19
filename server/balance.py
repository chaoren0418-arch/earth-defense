"""關卡與經濟公式（伺服器端）。

數值來源是 data/balance.json，和遊戲端 scripts/data/balance.gd 用同一份資料、同一套公式。
tests/test_balance_parity.py 會比對兩邊算出來的 200 關數值是否一致。
"""
from __future__ import annotations

import json
import math
from functools import lru_cache
from pathlib import Path

BALANCE_PATH = Path(__file__).resolve().parent.parent / "data" / "balance.json"


@lru_cache(maxsize=1)
def config() -> dict:
    with BALANCE_PATH.open(encoding="utf-8") as f:
        return json.load(f)


def is_checkpoint(stage: int) -> bool:
    every = int(config()["stage"]["checkpoint_every"])
    return every > 0 and stage % every == 0


def special_ratio(stage: int) -> float:
    c = config()["stage"]
    if stage < int(c["armored_from"]):
        return 0.0
    ratio = float(c["special_ratio_start"]) + float(c["special_ratio_per_stage"]) * (stage - int(c["armored_from"]))
    return min(float(c["special_ratio_max"]), ratio)


def cell_kind(stage: int, index: int, chest_indices: list[int]) -> str:
    """回傳 normal / armored / shielded / chest。用固定公式決定，兩端結果一致。"""
    if index in chest_indices:
        return "chest"
    c = config()["stage"]
    ratio = special_ratio(stage)
    if ratio <= 0.0:
        return "normal"
    roll = (index * 37 + stage * 61) % 100
    if roll >= ratio * 100.0:
        return "normal"
    if stage < int(c["shielded_from"]):
        return "armored"
    return "armored" if (index + stage) % 2 == 0 else "shielded"


def stage_params(stage: int) -> dict:
    c = config()["stage"]
    s = max(1, int(stage))
    cells = min(int(c["cells_max"]), int(c["cells_base"]) + int(math.floor(float(c["cells_per_stage"]) * (s - 1))))
    rows = 6 if s >= int(c["rows_6_from"]) else 5
    speed = min(float(c["speed_max"]), float(c["speed_base"]) + float(c["speed_per_stage"]) * (s - 1))
    hp_head = float(c["hp_base"]) * float(c["hp_growth_per_stage"]) ** (s - 1)
    if is_checkpoint(s):
        hp_head *= float(c["checkpoint_hp_x"])
    early = c.get("early_hp_x", [])
    if s <= len(early):
        hp_head *= float(early[s - 1])
    chests_n = min(int(c["chests_max"]), int(c["chests_base"]) + (s - 1) // int(c["chests_every_stages"]))
    chests = [int(round((k + 0.5) * cells * 0.85 / chests_n)) for k in range(chests_n)]
    hps = []
    kinds = []
    for i in range(cells):
        kind = cell_kind(s, i, chests)
        hp = hp_head * (1.0 + float(c["hp_growth_along_chain"]) * i)
        if kind == "chest":
            hp *= float(c["chest_hp_x"])
        hps.append(max(1, int(round(hp))))
        kinds.append(kind)
    return {
        "stage": s,
        "cells": cells,
        "rows": rows,
        "speed": speed,
        "rush_ratio": float(c["rush_ratio"]),
        "chests": chests,
        "hps": hps,
        "kinds": kinds,
        "checkpoint": is_checkpoint(s),
    }


def first_clear_gold(stage: int) -> int:
    e = config()["economy"]
    gold = float(e["first_clear_gold_base"]) * float(e["gold_growth"]) ** (stage - 1)
    if is_checkpoint(stage):
        gold *= float(e["checkpoint_gold_x"])
    return int(round(gold))


def battle_reward(stage: int, cleared: bool, first_clear: bool) -> int:
    e = config()["economy"]
    full = first_clear_gold(stage)
    if cleared and first_clear:
        return full
    if cleared:
        return int(round(full * float(e["replay_ratio"])))
    return int(round(full * float(e["fail_ratio"])))


def upgrade_cost(level: int) -> int:
    """從 level 升到 level+1 要花的金幣。"""
    e = config()["economy"]
    return int(round(float(e["upgrade_cost_base"]) * float(e["upgrade_cost_growth"]) ** (level - 1)))


def turret_multiplier(level: int) -> float:
    e = config()["economy"]
    return float(e["turret_damage_per_level"]) ** (level - 1)


def turret_level_max() -> int:
    return int(config()["economy"]["turret_level_max"])


def weapon_unlocked(weapon: str, highest_cleared: int) -> bool:
    w = config()["weapons"].get(weapon)
    return w is not None and highest_cleared >= int(w["unlock_stage"])


def max_stage() -> int:
    return int(config()["stage"]["max_stage"])
