"""地球保衛戰 遊戲伺服器（帳號與存檔）。

只用 Python 標準函式庫，不需要安裝套件：

    python3 server/app.py --port 8787

API（JSON）：
    GET  /api/v1/health                  伺服器狀態
    POST /api/v1/auth/guest              訪客登入 {device_id, nickname} → {token, profile}
    GET  /api/v1/profile                 取得存檔（需 Authorization: Bearer <token>）
    PUT  /api/v1/profile                 改暱稱／選用武器 {profile:{nickname, selected_weapon}} → {profile}
                                         （第二階段起不再合併離線進度：離線只能練習，新進度一定要經過伺服器）
    POST /api/v1/battles/start           開戰 {stage, difficulty, weapon} → {battle_id, min_seconds}
    POST /api/v1/battles/result          回報戰鬥 {battle_id, cleared, duration_sec} → {result, profile}
    POST /api/v1/turret/upgrade          用金幣升級砲台 → {profile}
    POST /api/v1/weapons/upgrade         升級武器 {weapon, use_gold} → {profile}（碎片不夠時 use_gold 用金幣補）
    POST /api/v1/weapon/select           選主武器 {weapon} → {profile}
    GET  /api/v1/shop                    今天的商店品項與已買次數 → {day, offers}
    POST /api/v1/shop/buy                買一格 {slot} → {profile, bought}
    POST /api/v1/items/open              開背包裡的寶箱 {item} → {profile, opened}
    GET  /packs/manifest.json            語言包清單（檔名、大小、SHA-256）
    GET  /packs/<名稱>.pck               下載語言包（中日韓字型等，切換語言時才下載）

語言包檔案由 tools/fonts/build_fonts.py 產生在 dist/packs/。正式上線時建議改放 CDN，
遊戲端只需要把 manifest 與檔案網址指過去。

金幣、碎片、寶石、通關進度由伺服器用 server/balance.py（與遊戲端同一份 data/balance.json）計算，
客戶端送來的只是「這場開戰憑證打完了、有沒有過、花幾秒」。防作弊檢查：
  - 只能開打已解鎖的關卡與難度、已擁有的武器；每張開戰憑證只能回報一次。
  - 過關時間不能比「最後一隻怪進場」還快（伺服器自己計時，也檢查客戶端回報的秒數）。
  - 戰力（砲台 + 武器等級）遠低於建議戰力時不承認過關。
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import random
import secrets
import sqlite3
import threading
import time
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import balance

API_VERSION = "1"
DEFAULT_DB = Path(__file__).resolve().parent / "data" / "earth_defense.db"
DEFAULT_PACKS = Path(__file__).resolve().parent.parent / "dist" / "packs"
MAX_BODY = 64 * 1024
NICKNAME_MAX = 12


def default_profile(player_id: str, nickname: str) -> dict:
    return {
        "version": 2,
        "player_id": player_id,
        "nickname": nickname,
        "gold": 0,
        "gems": 0,
        "turret_level": 1,
        "progress": {d: 0 for d in balance.difficulties()},
        "weapons": balance.new_weapons_state(),
        "items": {},
        "selected_weapon": "cannon",
        "shop": {"day": "", "bought": {}},
        "challenge": {"day": "", "cleared": False},
        "stats": {"battles": 0, "clears": 0},
        "revision": 0,
    }


def upgrade_profile(profile: dict) -> dict:
    """第一版存檔（只有 highest_cleared）升級成第二版。"""
    if int(profile.get("version", 1)) >= 2:
        for d in balance.difficulties():
            profile.setdefault("progress", {}).setdefault(d, 0)
        for w, v in balance.new_weapons_state().items():
            profile.setdefault("weapons", {}).setdefault(w, v)
        profile.setdefault("items", {})
        profile.setdefault("gems", 0)
        profile.setdefault("challenge", {"day": "", "cleared": False})
        return profile
    highest = int(profile.pop("highest_cleared", 0))
    new = default_profile(profile.get("player_id", ""), profile.get("nickname", ""))
    for key in ("gold", "turret_level", "stats", "revision"):
        if key in profile:
            new[key] = profile[key]
    new["progress"]["normal"] = highest
    for w in new["weapons"]:
        if balance.weapon_unlock_stage(w) <= highest:
            new["weapons"][w]["level"] = max(1, new["weapons"][w]["level"])
    if profile.get("selected_weapon") in new["weapons"] and new["weapons"][profile["selected_weapon"]]["level"] > 0:
        new["selected_weapon"] = profile["selected_weapon"]
    return new


def today() -> str:
    return time.strftime("%Y%m%d", time.gmtime())


# 每日挑戰的開戰憑證用這個當「難度」存起來；挑戰的日期以開戰時間（UTC）為準。
CHALLENGE = "challenge"


def day_of(ts: float) -> str:
    return time.strftime("%Y%m%d", time.gmtime(ts))


def session_day(session: dict) -> str:
    return day_of(float(session["started_at"]))


def clean_nickname(name) -> str:
    """空字串代表沒取名字，遊戲端會顯示該語系的預設稱呼。"""
    return str(name or "").strip()[:NICKNAME_MAX]


class Store:
    """SQLite 存檔。每個玩家一列，存檔整份以 JSON 存放。"""

    def __init__(self, path: str | Path):
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._db = sqlite3.connect(self.path, check_same_thread=False)
        self._db.execute("PRAGMA journal_mode=WAL") if self.path != ":memory:" else None
        self._db.executescript(
            """
            CREATE TABLE IF NOT EXISTS players (
                id TEXT PRIMARY KEY,
                device_id TEXT UNIQUE NOT NULL,
                profile TEXT NOT NULL,
                created_at REAL NOT NULL,
                updated_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS tokens (
                token_hash TEXT PRIMARY KEY,
                player_id TEXT NOT NULL,
                created_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS battle_sessions (
                id TEXT PRIMARY KEY,
                player_id TEXT NOT NULL,
                stage INTEGER NOT NULL,
                difficulty TEXT NOT NULL,
                weapon TEXT NOT NULL,
                started_at REAL NOT NULL,
                used INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE IF NOT EXISTS battles (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                player_id TEXT NOT NULL,
                stage INTEGER NOT NULL,
                cleared INTEGER NOT NULL,
                duration_sec REAL NOT NULL,
                reward INTEGER NOT NULL,
                created_at REAL NOT NULL
            );
            """
        )
        self._db.commit()

    @staticmethod
    def _hash(token: str) -> str:
        return hashlib.sha256(token.encode()).hexdigest()

    def login_guest(self, device_id: str, nickname: str) -> tuple[str, dict]:
        with self._lock:
            row = self._db.execute("SELECT id, profile FROM players WHERE device_id = ?", (device_id,)).fetchone()
            now = time.time()
            if row:
                player_id, profile = row[0], upgrade_profile(json.loads(row[1]))
            else:
                player_id = "p-" + secrets.token_hex(8)
                profile = default_profile(player_id, clean_nickname(nickname))
                self._db.execute(
                    "INSERT INTO players (id, device_id, profile, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
                    (player_id, device_id, json.dumps(profile, ensure_ascii=False), now, now),
                )
            token = secrets.token_urlsafe(32)
            self._db.execute(
                "INSERT INTO tokens (token_hash, player_id, created_at) VALUES (?, ?, ?)",
                (self._hash(token), player_id, now),
            )
            self._db.commit()
            return token, profile

    def player_for_token(self, token: str) -> str | None:
        with self._lock:
            row = self._db.execute("SELECT player_id FROM tokens WHERE token_hash = ?", (self._hash(token),)).fetchone()
            return row[0] if row else None

    def get_profile(self, player_id: str) -> dict:
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?", (player_id,)).fetchone()
            return upgrade_profile(json.loads(row[0]))

    def update_profile(self, player_id: str, change) -> dict:
        """change(profile) 直接修改 profile；整段在同一把鎖內完成，避免同時兩個請求互相覆蓋。"""
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?", (player_id,)).fetchone()
            profile = upgrade_profile(json.loads(row[0]))
            result = change(profile)
            profile["revision"] = int(profile.get("revision", 0)) + 1
            self._db.execute(
                "UPDATE players SET profile = ?, updated_at = ? WHERE id = ?",
                (json.dumps(profile, ensure_ascii=False), time.time(), player_id),
            )
            self._db.commit()
            return profile if result is None else result

    def start_battle(self, player_id: str, stage: int, difficulty: str, weapon: str, now: float | None = None) -> str:
        bid = "b-" + secrets.token_hex(12)
        with self._lock:
            self._db.execute(
                "INSERT INTO battle_sessions (id, player_id, stage, difficulty, weapon, started_at) VALUES (?, ?, ?, ?, ?, ?)",
                (bid, player_id, stage, difficulty, weapon, time.time() if now is None else now),
            )
            self._db.commit()
        return bid

    def take_battle(self, player_id: str, battle_id: str) -> dict | None:
        """取出一張還沒用過的開戰憑證並標記為已用（每張只能回報一次）。"""
        with self._lock:
            row = self._db.execute(
                "SELECT stage, difficulty, weapon, started_at, used FROM battle_sessions WHERE id = ? AND player_id = ?",
                (battle_id, player_id),
            ).fetchone()
            if row is None or row[4]:
                return None
            self._db.execute("UPDATE battle_sessions SET used = 1 WHERE id = ?", (battle_id,))
            self._db.commit()
            return {"stage": row[0], "difficulty": row[1], "weapon": row[2], "started_at": row[3]}

    def log_battle(self, player_id: str, stage: int, cleared: bool, duration: float, reward: int) -> None:
        with self._lock:
            self._db.execute(
                "INSERT INTO battles (player_id, stage, cleared, duration_sec, reward, created_at) VALUES (?, ?, ?, ?, ?, ?)",
                (player_id, stage, int(cleared), duration, reward, time.time()),
            )
            self._db.commit()


class ApiError(Exception):
    def __init__(self, status: HTTPStatus, code: str, message: str):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message


# --- 遊戲規則（全部在伺服器端計算；和遊戲端 scripts/core/rules.gd 一一對應）-------------------

def max_playable(profile: dict, difficulty: str) -> int:
    order = balance.difficulties()
    progress = profile.get("progress", {})
    n = min(int(progress.get(difficulty, 0)) + 1, balance.max_stage())
    i = order.index(difficulty)
    if i > 0:
        n = min(n, int(progress.get(order[i - 1], 0)))
    return n


def owned(profile: dict) -> list:
    return [w for w, v in profile.get("weapons", {}).items() if int(v.get("level", 0)) > 0]


def check_battle_start(profile: dict, stage: int, difficulty: str, weapon: str) -> None:
    if difficulty not in balance.difficulties():
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_difficulty", "沒有這個難度")
    if stage < 1 or stage > balance.max_stage():
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_stage", "關卡編號不正確")
    if stage > max_playable(profile, difficulty):
        raise ApiError(HTTPStatus.CONFLICT, "stage_locked", "這一關還沒解鎖")
    if weapon not in owned(profile):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "還沒有這把武器")


def challenge_today(profile: dict, day: str) -> dict:
    """今天的每日挑戰（沒解鎖回傳空字典）。"""
    return balance.challenge_info(day, int(profile.get("progress", {}).get("normal", 0)))


def challenge_done(profile: dict, day: str) -> bool:
    c = profile.get("challenge", {})
    return c.get("day") == day and bool(c.get("cleared"))


def check_challenge_start(profile: dict, day: str, weapon: str) -> dict:
    info = challenge_today(profile, day)
    if not info:
        raise ApiError(HTTPStatus.CONFLICT, "challenge_locked", "每日挑戰還沒解鎖")
    if challenge_done(profile, day):
        raise ApiError(HTTPStatus.CONFLICT, "challenge_done", "今天的挑戰已經完成")
    if weapon not in owned(profile):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "還沒有這把武器")
    return info


def check_battle_result(profile: dict, session: dict, cleared: bool, duration: float, elapsed: float) -> None:
    """過關的合理性檢查：時間夠長、戰力不能低太多。"""
    if not cleared:
        return
    stage, difficulty = int(session["stage"]), str(session["difficulty"])
    if difficulty == CHALLENGE:
        info = challenge_today(profile, session_day(session))
        if not info or int(info["stage"]) != stage:
            raise ApiError(HTTPStatus.CONFLICT, "challenge_changed", "挑戰內容已經換了")
        min_secs = balance.challenge_min_seconds(info)
        difficulty = "normal"
    else:
        min_secs = balance.min_clear_seconds(stage, difficulty)
    # 伺服器自己量的時間（含網路延遲，只會比實際長）和遊戲回報的秒數都不能短於理論最快
    if elapsed < min_secs or duration < min_secs:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "too_fast", "過關時間不合理")
    wlevel = int(profile["weapons"].get(session["weapon"], {}).get("level", 1))
    power = balance.power_level(int(profile.get("turret_level", 1)), wlevel)
    margin = float(balance.config()["anti_cheat"]["power_margin_levels"])
    if power < balance.recommended_power(stage, difficulty) - margin:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "implausible", "戰力和關卡差太多，這場不承認")


def apply_battle(profile: dict, stage: int, difficulty: str, cleared: bool, weapon: str) -> dict:
    progress = profile["progress"]
    first_clear = cleared and stage > int(progress.get(difficulty, 0))
    used = weapon if weapon in owned(profile) else ""
    rewards = balance.stage_rewards(stage, difficulty, cleared, first_clear, used)
    profile["gold"] = int(profile.get("gold", 0)) + rewards["gold"]
    profile["gems"] = int(profile.get("gems", 0)) + rewards["gems"]
    new_weapons = []
    for w, n in rewards["shards"].items():
        new_weapons += balance.add_shards(profile["weapons"], w, int(n))
    add_items(profile, rewards["items"])
    if first_clear:
        progress[difficulty] = stage
    stats = profile.setdefault("stats", {"battles": 0, "clears": 0})
    stats["battles"] = int(stats.get("battles", 0)) + 1
    if cleared:
        stats["clears"] = int(stats.get("clears", 0)) + 1
    return {
        "reward": rewards["gold"],
        "gold": rewards["gold"],
        "gems": rewards["gems"],
        "shards": rewards["shards"],
        "items": rewards["items"],
        "first_clear": first_clear,
        "new_weapons": new_weapons,
    }


def apply_challenge(profile: dict, day: str, cleared: bool) -> dict:
    """每日挑戰：過關且今天還沒領過才給獎勵；不影響關卡進度。"""
    info = challenge_today(profile, day)
    out = {"reward": 0, "gold": 0, "gems": 0, "shards": {}, "items": {}, "first_clear": False, "new_weapons": [], "challenge": True}
    stats = profile.setdefault("stats", {"battles": 0, "clears": 0})
    stats["battles"] = int(stats.get("battles", 0)) + 1
    if not cleared or not info or challenge_done(profile, day):
        return out
    stats["clears"] = int(stats.get("clears", 0)) + 1
    r = info["rewards"]
    profile["gold"] = int(profile.get("gold", 0)) + int(r["gold"])
    profile["gems"] = int(profile.get("gems", 0)) + int(r["gems"])
    for w, n in r["shards"].items():
        out["new_weapons"] += balance.add_shards(profile["weapons"], w, int(n))
    profile["challenge"] = {"day": day, "cleared": True}
    out.update({"reward": int(r["gold"]), "gold": int(r["gold"]), "gems": int(r["gems"]), "shards": dict(r["shards"]), "first_clear": True})
    return out


def apply_upgrade(profile: dict) -> None:
    level = int(profile.get("turret_level", 1))
    if level >= balance.turret_level_max():
        raise ApiError(HTTPStatus.CONFLICT, "max_level", "砲台已滿級")
    cost = balance.upgrade_cost(level)
    if int(profile.get("gold", 0)) < cost:
        raise ApiError(HTTPStatus.CONFLICT, "not_enough_gold", "金幣不足")
    profile["gold"] = int(profile["gold"]) - cost
    profile["turret_level"] = level + 1


def apply_weapon_upgrade(profile: dict, weapon: str, use_gold: bool) -> None:
    if weapon not in profile.get("weapons", {}):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_weapon", "沒有這把武器")
    w = profile["weapons"][weapon]
    level = int(w.get("level", 0))
    if level <= 0:
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "還沒有這把武器")
    if level >= balance.weapon_level_max():
        raise ApiError(HTTPStatus.CONFLICT, "max_level", "武器已滿級")
    need = balance.weapon_upgrade_shards(weapon, level)
    missing = max(0, need - int(w.get("shards", 0)))
    if missing > 0:
        if not use_gold:
            raise ApiError(HTTPStatus.CONFLICT, "not_enough_shards", "碎片不足")
        cost = missing * balance.gold_per_missing_shard(int(profile["progress"].get("normal", 0)))
        if int(profile.get("gold", 0)) < cost:
            raise ApiError(HTTPStatus.CONFLICT, "not_enough_gold", "金幣不足")
        profile["gold"] = int(profile["gold"]) - cost
        w["shards"] = 0
    else:
        w["shards"] = int(w["shards"]) - need
    w["level"] = level + 1


def apply_weapon(profile: dict, weapon: str) -> None:
    if weapon not in balance.config()["weapons"]:
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_weapon", "沒有這把武器")
    if weapon not in owned(profile):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "武器還沒解鎖")
    profile["selected_weapon"] = weapon


def shop_today(profile: dict, day: str) -> list:
    offers = balance.shop_offers(profile["player_id"], day, int(profile["progress"].get("normal", 0)), owned(profile))
    shop = profile.get("shop", {})
    bought = shop.get("bought", {}) if shop.get("day") == day else {}
    for o in offers:
        o["bought"] = int(bought.get(o["slot"], 0))
    return offers


def apply_buy(profile: dict, slot: str, day: str) -> dict:
    offers = {o["slot"]: o for o in shop_today(profile, day)}
    offer = offers.get(slot)
    if offer is None:
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_slot", "沒有這個品項")
    if offer["bought"] >= offer["limit"]:
        raise ApiError(HTTPStatus.CONFLICT, "sold_out", "今天已經買完了")
    wallet = "gems" if offer["currency"] == "gems" else "gold"
    if int(profile.get(wallet, 0)) < offer["price"]:
        raise ApiError(HTTPStatus.CONFLICT, "not_enough_" + wallet, "金幣或寶石不足")
    profile[wallet] = int(profile[wallet]) - offer["price"]
    shop = profile.get("shop", {})
    if shop.get("day") != day:
        shop = {"day": day, "bought": {}}
    shop["bought"][slot] = int(shop["bought"].get(slot, 0)) + 1
    profile["shop"] = shop
    item = offer.get("item", "")
    if item == "gold":
        profile["gold"] = int(profile.get("gold", 0)) + int(offer["gold"])
        return {"gold": offer["gold"]}
    if item:
        add_items(profile, {item: 1})
        return {"item": item}
    got = balance.add_shards(profile["weapons"], offer["weapon"], offer["shards"])
    return {"weapon": offer["weapon"], "shards": offer["shards"], "new_weapons": got}


def add_items(profile: dict, items: dict) -> None:
    bag = profile.setdefault("items", {})
    for k, n in items.items():
        bag[k] = int(bag.get(k, 0)) + int(n)


_rng = random.SystemRandom()


def apply_open_chest(profile: dict, item_id: str, rng=None) -> dict:
    """開寶箱：隨機結果在伺服器決定（遊戲端 Rules.open_chest 是開發模式用的同一套規則）。"""
    rng = rng or _rng
    bag = profile.setdefault("items", {})
    if int(bag.get(item_id, 0)) <= 0:
        raise ApiError(HTTPStatus.CONFLICT, "no_item", "沒有這個道具")
    info = balance.item_info(item_id)
    if not info:
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_item", "不是可以開的道具")
    bag[item_id] = int(bag[item_id]) - 1
    if bag[item_id] <= 0:
        del bag[item_id]
    mine = owned(profile)
    pool = list(mine)
    nxt = balance.upcoming_weapon(mine)
    if nxt:
        pool.append(nxt)
    shards: dict = {}
    for _ in range(int(info["rolls"])):
        w = rng.choice(pool)
        shards[w] = shards.get(w, 0) + rng.randint(int(info["shards_min"]), int(info["shards_max"]))
    if nxt and int(info.get("upcoming_bonus", 0)) > 0:
        shards[nxt] = shards.get(nxt, 0) + int(info["upcoming_bonus"])
    gold = int(round(balance.first_clear_gold(max(1, int(profile["progress"].get("normal", 0)))) * float(info["gold_x"])))
    profile["gold"] = int(profile.get("gold", 0)) + gold
    new_weapons = []
    for w, n in shards.items():
        new_weapons += balance.add_shards(profile["weapons"], w, n)
    return {"gold": gold, "shards": shards, "new_weapons": new_weapons}


def apply_profile_edit(profile: dict, incoming: dict) -> None:
    """第二階段起只接受暱稱和選用武器；進度（金幣、關卡、碎片）一律以伺服器為準。"""
    nickname = incoming.get("nickname")
    if nickname:
        profile["nickname"] = clean_nickname(nickname)
    weapon = incoming.get("selected_weapon")
    if weapon in owned(profile):
        profile["selected_weapon"] = weapon


# --- HTTP --------------------------------------------------------------------

class Handler(BaseHTTPRequestHandler):
    server_version = "EarthDefense/" + API_VERSION
    store: Store  # 由 make_server 設定

    def log_message(self, fmt, *args):  # 安靜一點，只在 --verbose 時印
        if getattr(self.server, "verbose", False):
            super().log_message(fmt, *args)

    def do_GET(self):
        self._dispatch("GET")

    def do_POST(self):
        self._dispatch("POST")

    def do_PUT(self):
        self._dispatch("PUT")

    def _dispatch(self, method: str):
        try:
            path = self.path.split("?")[0]
            if method == "GET" and path.startswith("/packs/"):
                self._send_pack(path[len("/packs/"):])
                return
            route = ROUTES.get((method, path))
            if route is None:
                raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個 API")
            body = self._read_body() if method in ("POST", "PUT") else {}
            status, payload = route(self, body)
            self._send(status, payload)
        except ApiError as e:
            self._send(e.status, {"error": e.code, "message": e.message})
        except Exception as e:  # noqa: BLE001 - 不讓伺服器因單一請求掛掉
            self._send(HTTPStatus.INTERNAL_SERVER_ERROR, {"error": "internal", "message": str(e)})

    def _send_pack(self, name: str):
        # 只允許 manifest.json 和 <英數字>.pck，避免讀到資料夾外的檔案
        if not (name == "manifest.json" or (name.endswith(".pck") and name[:-4].replace("_", "").isalnum())):
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        path = Path(self.server.packs_dir) / name
        if not path.is_file():
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        data = path.read_bytes()
        self.send_response(HTTPStatus.OK)
        ctype = "application/json; charset=utf-8" if name.endswith(".json") else "application/octet-stream"
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        # 語言包內容由 SHA-256 決定，同名檔案更新時清單的檢查碼會變；清單本身不要快取太久
        self.send_header("Cache-Control", "max-age=300" if name.endswith(".json") else "max-age=86400")
        self.end_headers()
        self.wfile.write(data)

    def _read_body(self) -> dict:
        length = int(self.headers.get("Content-Length") or 0)
        if length > MAX_BODY:
            raise ApiError(HTTPStatus.REQUEST_ENTITY_TOO_LARGE, "too_large", "請求太大")
        raw = self.rfile.read(length) if length else b""
        if not raw:
            return {}
        try:
            data = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            raise ApiError(HTTPStatus.BAD_REQUEST, "bad_json", "JSON 格式錯誤")
        if not isinstance(data, dict):
            raise ApiError(HTTPStatus.BAD_REQUEST, "bad_json", "需要 JSON 物件")
        return data

    def _send(self, status, payload: dict):
        data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def player_id(self) -> str:
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "需要登入")
        pid = self.store.player_for_token(auth[len("Bearer "):].strip())
        if pid is None:
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "登入已失效")
        return pid


def r_health(h: Handler, _body):
    return HTTPStatus.OK, {"ok": True, "api_version": API_VERSION, "max_stage": balance.max_stage()}


def r_guest(h: Handler, body):
    device_id = str(body.get("device_id", "")).strip()
    if not (8 <= len(device_id) <= 128):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_device", "裝置 ID 不正確")
    token, profile = h.store.login_guest(device_id, body.get("nickname", ""))
    return HTTPStatus.OK, {"token": token, "profile": profile}


def r_get_profile(h: Handler, _body):
    return HTTPStatus.OK, {"profile": h.store.get_profile(h.player_id())}


def r_put_profile(h: Handler, body):
    incoming = body.get("profile")
    if not isinstance(incoming, dict):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_profile", "需要 profile")
    profile = h.store.update_profile(h.player_id(), lambda p: apply_profile_edit(p, incoming))
    return HTTPStatus.OK, {"profile": profile}


def r_battle_start(h: Handler, body):
    pid = h.player_id()
    now = getattr(h.server, "clock", time.time)()
    if str(body.get("mode", "stage")) == CHALLENGE:
        # 每日挑戰：關卡、路線、機制都由伺服器依今天的日期和玩家進度決定
        weapon = str(body.get("weapon", ""))
        day = day_of(now)
        info = check_challenge_start(h.store.get_profile(pid), day, weapon)
        bid = h.store.start_battle(pid, int(info["stage"]), CHALLENGE, weapon, now)
        return HTTPStatus.OK, {"battle_id": bid, "challenge": info, "min_seconds": round(balance.challenge_min_seconds(info), 1)}
    try:
        stage = int(body.get("stage"))
        difficulty = str(body.get("difficulty", "normal"))
        weapon = str(body.get("weapon", ""))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    check_battle_start(h.store.get_profile(pid), stage, difficulty, weapon)
    bid = h.store.start_battle(pid, stage, difficulty, weapon, now)
    return HTTPStatus.OK, {"battle_id": bid, "min_seconds": round(balance.min_clear_seconds(stage, difficulty), 1)}


def r_battle(h: Handler, body):
    try:
        battle_id = str(body.get("battle_id", ""))
        cleared = bool(body.get("cleared"))
        duration = float(body.get("duration_sec", 0))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    pid = h.player_id()
    session = h.store.take_battle(pid, battle_id)
    if session is None:
        raise ApiError(HTTPStatus.CONFLICT, "bad_battle", "沒有這場戰鬥，或已經回報過")
    elapsed = getattr(h.server, "clock", time.time)() - float(session["started_at"])
    if getattr(h.server, "trust_client_time", False):
        # 只給自動測試用：遊戲以快轉跑完一場，真實經過時間會比遊戲內短
        elapsed = duration
    holder = {}

    def change(p):
        check_battle_result(p, session, cleared, duration, elapsed)
        if str(session["difficulty"]) == CHALLENGE:
            holder.update(apply_challenge(p, session_day(session), cleared))
        else:
            holder.update(apply_battle(p, int(session["stage"]), str(session["difficulty"]), cleared, str(session["weapon"])))

    profile = h.store.update_profile(pid, change)
    h.store.log_battle(pid, int(session["stage"]), cleared, duration, holder["gold"])
    return HTTPStatus.OK, {"result": holder, "profile": profile}


def r_upgrade(h: Handler, _body):
    profile = h.store.update_profile(h.player_id(), apply_upgrade)
    return HTTPStatus.OK, {"profile": profile}


def r_weapon_upgrade(h: Handler, body):
    weapon = str(body.get("weapon", ""))
    use_gold = bool(body.get("use_gold", False))
    profile = h.store.update_profile(h.player_id(), lambda p: apply_weapon_upgrade(p, weapon, use_gold))
    return HTTPStatus.OK, {"profile": profile}


def r_weapon(h: Handler, body):
    weapon = str(body.get("weapon", ""))
    profile = h.store.update_profile(h.player_id(), lambda p: apply_weapon(p, weapon))
    return HTTPStatus.OK, {"profile": profile}


def r_open_item(h: Handler, body):
    item = str(body.get("item", ""))
    holder = {}
    profile = h.store.update_profile(h.player_id(), lambda p: holder.update(apply_open_chest(p, item)))
    return HTTPStatus.OK, {"profile": profile, "opened": holder}


def r_shop(h: Handler, _body):
    day = today()
    return HTTPStatus.OK, {"day": day, "offers": shop_today(h.store.get_profile(h.player_id()), day)}


def r_shop_buy(h: Handler, body):
    slot = str(body.get("slot", ""))
    holder = {}
    # 以伺服器的日期為準，客戶端送來的日期不採用
    profile = h.store.update_profile(h.player_id(), lambda p: holder.update(apply_buy(p, slot, today())))
    return HTTPStatus.OK, {"profile": profile, "bought": holder}


ROUTES = {
    ("GET", "/api/v1/health"): r_health,
    ("POST", "/api/v1/auth/guest"): r_guest,
    ("GET", "/api/v1/profile"): r_get_profile,
    ("PUT", "/api/v1/profile"): r_put_profile,
    ("POST", "/api/v1/battles/start"): r_battle_start,
    ("POST", "/api/v1/battles/result"): r_battle,
    ("POST", "/api/v1/turret/upgrade"): r_upgrade,
    ("POST", "/api/v1/weapons/upgrade"): r_weapon_upgrade,
    ("POST", "/api/v1/weapon/select"): r_weapon,
    ("GET", "/api/v1/shop"): r_shop,
    ("POST", "/api/v1/shop/buy"): r_shop_buy,
    ("POST", "/api/v1/items/open"): r_open_item,
}


def make_server(host: str, port: int, db_path: str | Path, verbose: bool = False,
                packs_dir: str | Path = DEFAULT_PACKS) -> ThreadingHTTPServer:
    store = Store(db_path)
    handler = type("BoundHandler", (Handler,), {"store": store})
    httpd = ThreadingHTTPServer((host, port), handler)
    httpd.verbose = verbose
    httpd.packs_dir = str(packs_dir)
    return httpd


def main():
    parser = argparse.ArgumentParser(description="地球保衛戰 遊戲伺服器")
    parser.add_argument("--host", default=os.environ.get("EARTH_DEFENSE_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("EARTH_DEFENSE_PORT", "8787")))
    parser.add_argument("--db", default=os.environ.get("EARTH_DEFENSE_DB", str(DEFAULT_DB)))
    parser.add_argument("--packs", default=os.environ.get("EARTH_DEFENSE_PACKS", str(DEFAULT_PACKS)))
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--trust-client-time", action="store_true",
                        help="只給自動測試用：過關時間改信任遊戲回報的秒數（快轉測試時真實時間太短）。正式環境不要開")
    args = parser.parse_args()
    httpd = make_server(args.host, args.port, args.db, args.verbose, args.packs)
    httpd.trust_client_time = args.trust_client_time
    print(f"地球保衛戰伺服器啟動：http://{args.host}:{args.port}  資料庫：{args.db}", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
