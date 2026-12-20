"""伺服器區域（節點）：這台伺服器屬於哪一區、這一區的每日重置時間、玩家 ID 帶區域。

區域清單在 data/regions.json（遊戲和伺服器共用）。設計說明見 docs/MULTI_REGION.md。

    EARTH_DEFENSE_REGION=asia python3 server/app.py      # 或 --region asia
    EARTH_DEFENSE_DAY_OFFSET_HOURS=8                     # 臨時覆蓋這一區的每日重置時間（測試用）

沒指定時是 "dev"（開發用，每日重置在 UTC 0 點，和以前一樣）。
"""
from __future__ import annotations

import json
import os
import re
import secrets
import time
from pathlib import Path

CATALOG_PATH = Path(__file__).resolve().parent.parent / "data" / "regions.json"
REGION_ID = re.compile(r"^[a-z][a-z0-9]{1,15}$")

_catalog: dict | None = None
_current = {"id": "dev", "offset": 0.0}


def catalog() -> dict:
    global _catalog
    if _catalog is None:
        _catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    return _catalog


def configure(region_id: str | None = None, day_offset_hours: float | None = None) -> None:
    """伺服器啟動時呼叫一次。區域必須在 data/regions.json 裡。"""
    rid = (region_id or os.environ.get("EARTH_DEFENSE_REGION") or "dev").strip().lower()
    regions = catalog()["regions"]
    if rid not in regions:
        raise SystemExit(f"不認得的區域 {rid!r}；可用：{', '.join(regions)}（見 data/regions.json）")
    env_off = os.environ.get("EARTH_DEFENSE_DAY_OFFSET_HOURS", "")
    if day_offset_hours is None and env_off:
        day_offset_hours = float(env_off)
    _current["id"] = rid
    _current["offset"] = float(regions[rid]["day_offset_hours"] if day_offset_hours is None else day_offset_hours)


def current() -> str:
    return _current["id"]


def day_offset_hours() -> float:
    return _current["offset"]


def info() -> dict:
    """給遊戲的：這一區是哪一區、每日重置在 UTC 幾點。"""
    return {"id": current(), "day_offset_hours": day_offset_hours()}


# --- 日期：所有「今天」「每日次數」「每日任務」都用這一區的日期 --------------------

def day_of(ts: float) -> str:
    return time.strftime("%Y%m%d", time.gmtime(ts + day_offset_hours() * 3600))


def today() -> str:
    return day_of(time.time())


# --- 玩家 ID：新帳號帶本區代碼，任何一區的伺服器都看得出這個玩家屬於哪一區 -----------

def new_player_id() -> str:
    return f"p-{current()}-{secrets.token_hex(8)}"


def region_of_player(player_id: str) -> str:
    """p-<區域>-<16 碼>；舊格式 p-<16 碼> 是區域上線前建立的帳號，算預設區。"""
    parts = str(player_id).split("-")
    if len(parts) == 3 and parts[0] == "p" and REGION_ID.match(parts[1]):
        return parts[1]
    return catalog()["default"]


def home_region_for_country(country: str) -> str:
    """新玩家依裝置的國家／地區分區：只分到已上線（live）的區域，都不符合就分到預設區。"""
    country = str(country or "").upper()
    regions = catalog()["regions"]
    for rid, r in regions.items():
        if r.get("status") == "live" and country in r.get("countries", []):
            return rid
    return catalog()["default"]


def public_catalog() -> dict:
    """GET /api/v1/regions：遊戲選區用的清單（不含內部設定）。"""
    return {
        "default": catalog()["default"],
        "current": current(),
        "regions": [
            {"id": rid, "name_key": r["name_key"], "status": r["status"], "day_offset_hours": r["day_offset_hours"]}
            for rid, r in catalog()["regions"].items() if r["status"] != "dev"
        ],
    }
