"""地球保衛戰 遊戲伺服器（帳號與存檔）。

只用 Python 標準函式庫，不需要安裝套件（資料庫預設 SQLite；要接 PostgreSQL 才需要 psycopg，見 server/db.py）：

    python3 server/app.py --port 8787 [--region asia] [--db postgresql://...]

API（JSON）：
    GET  /api/v1/health                  伺服器狀態（含這一區的區域代碼和每日重置時間）
    GET  /api/v1/regions                 區域清單（遊戲選區用，見 data/regions.json、docs/MULTI_REGION.md）
    POST /api/v1/auth/guest              訪客登入 {device_id, nickname} → {token, profile}
    GET  /api/v1/profile                 取得存檔（需 Authorization: Bearer <token>）
    PUT  /api/v1/profile                 改暱稱／選用武器 {profile:{nickname, selected_weapon}} → {profile}
                                         （第二階段起不再合併離線進度：離線只能練習，新進度一定要經過伺服器）
    POST /api/v1/battles/start           開戰 {stage, difficulty, weapon} → {battle_id, min_seconds}
    POST /api/v1/battles/result          回報戰鬥 {battle_id, cleared, duration_sec, kills, revives} → {result, profile}
    POST /api/v1/battles/revive          付第 n 次復活的錢 {battle_id, n, price} → {revive, profile}（重送同一次不會再扣）；
                                         {battle_id, done: k} 前 k 次已經用掉，之後不退 → {profile}
    POST /api/v1/turret/upgrade          用金幣升級砲台 {count}（不帶＝1 級）→ {profile}
    POST /api/v1/weapons/upgrade         升級武器 {weapon, use_gold} → {profile}（碎片不夠時 use_gold 用金幣補）
    POST /api/v1/weapon/select           選主武器 {weapon} → {profile}
    GET  /api/v1/shop                    今天的商店品項與已買次數 → {day, offers}
    POST /api/v1/shop/buy                買一格 {slot} → {profile, bought}
    POST /api/v1/items/open              開背包裡的寶箱 {item} → {profile, opened}
    GET  /api/v1/missions                每日任務、全勤獎、成就、七日登入 → {missions}
    POST /api/v1/missions/claim          領獎 {kind: daily|bonus|achievement|login, id} → {claimed, profile, missions}
    GET  /api/v1/mail                    信箱 → {mails, unread}
    POST /api/v1/mail/read|claim|delete  讀信 {id}、領獎 {ids}（不帶就全部領）、刪信 {id}
    GET  /api/v1/ranking?board=&scope=   排行榜 board: normal|hard|hell|guild，scope: global|friends|guild
    POST /api/v1/account/delete          刪除帳號 {confirm: "DELETE"}
    GET  /api/v1/account/export          下載自己的所有資料（存檔、好友、公會、信件、近 90 天戰鬥紀錄）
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
import threading
import time
import urllib.parse
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import balance
import community
import db as dbmod
import google_auth
import ops
import meta
import progression
import regions
import social

API_VERSION = "1"
SERVER_VERSION = "0.13.8"
DEFAULT_DB = Path(__file__).resolve().parent / "data" / "earth_defense.db"
DEFAULT_PACKS = Path(__file__).resolve().parent.parent / "dist" / "packs"
MAX_BODY = 64 * 1024
NICKNAME_MAX = 12
# 登入憑證的有效天數；過期後遊戲會自動用裝置 ID 或 Google 重新登入
TOKEN_DAYS = 90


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
        meta.ensure(profile)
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
    """這一區的「今天」（每日重置時間依區域設定，見 server/regions.py）。"""
    return regions.today()


# 每日挑戰的開戰憑證用這個當「難度」存起來；挑戰的日期以開戰時間為準（依這一區的每日重置時間）。
CHALLENGE = "challenge"


def day_of(ts: float) -> str:
    return regions.day_of(ts)


def session_day(session: dict) -> str:
    return day_of(float(session["started_at"]))


def clean_nickname(name) -> str:
    """空字串代表沒取名字，遊戲端會顯示該語系的預設稱呼。"""
    return str(name or "").strip()[:NICKNAME_MAX]


class Store:
    """存檔（SQLite 或 PostgreSQL）。每個玩家一列，存檔整份以 JSON 存放。"""

    def __init__(self, path: str | Path):
        # path 可以是 SQLite 檔案路徑、":memory:" 或 postgresql://...（見 server/db.py）
        self.path = str(path)
        self._db = dbmod.connect(self.path)
        # SQLite：一把行程內的鎖，社交模組（social.py）會在同一把鎖裡再讀寫存檔；PostgreSQL：不用鎖，資料庫處理同時寫入
        self._lock = dbmod.new_lock(self._db)
        self.group_lock = dbmod.new_group_lock(self._db, self._lock)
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
            CREATE TABLE IF NOT EXISTS google_links (
                sub_hash TEXT PRIMARY KEY,
                player_id TEXT UNIQUE NOT NULL,
                linked_at REAL NOT NULL
            );
            CREATE TABLE IF NOT EXISTS ranks (
                player_id TEXT PRIMARY KEY,
                nickname TEXT NOT NULL,
                normal INTEGER NOT NULL DEFAULT 0, normal_at REAL NOT NULL DEFAULT 0,
                hard INTEGER NOT NULL DEFAULT 0, hard_at REAL NOT NULL DEFAULT 0,
                hell INTEGER NOT NULL DEFAULT 0, hell_at REAL NOT NULL DEFAULT 0
            );
            CREATE INDEX IF NOT EXISTS ranks_normal ON ranks (normal DESC, normal_at ASC);
            CREATE INDEX IF NOT EXISTS ranks_hard ON ranks (hard DESC, hard_at ASC);
            CREATE INDEX IF NOT EXISTS ranks_hell ON ranks (hell DESC, hell_at ASC);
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
        self._db.executescript(ops.SCHEMA)
        self._db.execute("INSERT INTO meta (key, value) VALUES ('schema_version', ?) "
                         "ON CONFLICT (key) DO UPDATE SET value = excluded.value", (str(ops.SCHEMA_VERSION),))
        self._db.commit()

    # --- 封鎖（營運工具 server/admin.py 使用）----------------------------------

    def ban(self, player_id: str, reason: str) -> None:
        with self._lock:
            self._db.execute("INSERT INTO bans (player_id, reason, created_at) VALUES (?, ?, ?) "
                             "ON CONFLICT (player_id) DO UPDATE SET reason = excluded.reason, created_at = excluded.created_at",
                             (player_id, reason, time.time()))
            self._db.execute("DELETE FROM tokens WHERE player_id = ?", (player_id,))
            self._db.commit()

    def unban(self, player_id: str) -> None:
        with self._lock:
            self._db.execute("DELETE FROM bans WHERE player_id = ?", (player_id,))
            self._db.commit()

    def is_banned(self, player_id: str) -> bool:
        with self._lock:
            return self._db.execute("SELECT 1 FROM bans WHERE player_id = ?", (player_id,)).fetchone() is not None

    def begin_request(self) -> None:
        self._db.begin_request()

    def end_request(self, ok: bool) -> None:
        """每個請求結束時呼叫：中途出錯而沒有 commit 的寫入一律丟掉，不會混進下一個請求的 commit。
        PostgreSQL 版在這裡才真正寫入；撞到同時修改時丟出 db.Retry，整個請求重做。"""
        with self._lock:
            self._db.end_request(ok)

    def retryable(self, exc: BaseException) -> bool:
        return self._db.is_postgres and self._db.retryable(exc)

    def ping(self) -> bool:
        with self._lock:
            return self._db.execute("SELECT 1").fetchone() == (1,)

    @staticmethod
    def _hash(token: str) -> str:
        return hashlib.sha256(token.encode()).hexdigest()

    def login_guest(self, device_id: str, nickname: str) -> tuple[str, dict]:
        with self._lock:
            row = self._db.execute("SELECT id, profile FROM players WHERE device_id = ?", (device_id,)).fetchone()
            now = time.time()
            if row:
                player_id, profile = row[0], upgrade_profile(json.loads(row[1]))
                if self.is_banned(player_id):
                    raise ApiError(HTTPStatus.FORBIDDEN, "banned", "這個帳號已被停權")
            else:
                player_id = regions.new_player_id()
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

    def issue_token(self, player_id: str) -> str:
        with self._lock:
            token = secrets.token_urlsafe(32)
            self._db.execute("INSERT INTO tokens (token_hash, player_id, created_at) VALUES (?, ?, ?)",
                             (self._hash(token), player_id, time.time()))
            self._db.commit()
            return token

    def google_player(self, sub_hash: str) -> str | None:
        with self._lock:
            row = self._db.execute("SELECT player_id FROM google_links WHERE sub_hash = ?", (sub_hash,)).fetchone()
            return row[0] if row else None

    def link_google(self, sub_hash: str, player_id: str) -> None:
        with self._lock:
            if self._db.execute("SELECT 1 FROM google_links WHERE player_id = ?", (player_id,)).fetchone():
                raise ApiError(HTTPStatus.CONFLICT, "already_linked", "這個帳號已經綁定別的 Google 帳號")
            self._db.execute("INSERT INTO google_links (sub_hash, player_id, linked_at) VALUES (?, ?, ?)", (sub_hash, player_id, time.time()))
            self._db.commit()

    def player_for_token(self, token: str) -> str | None:
        """有效（沒過期）的登入憑證對應的玩家。"""
        with self._lock:
            row = self._db.execute("SELECT player_id, created_at FROM tokens WHERE token_hash = ?", (self._hash(token),)).fetchone()
            if not row or row[1] < time.time() - TOKEN_DAYS * 86400:
                return None
            return row[0]

    def get_profile(self, player_id: str) -> dict:
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?", (player_id,)).fetchone()
            return upgrade_profile(json.loads(row[0]))

    def update_profile(self, player_id: str, change) -> dict:
        """change(profile) 直接修改 profile；整段在同一把鎖內完成，避免同時兩個請求互相覆蓋。"""
        with self._lock:
            row = self._db.execute("SELECT profile FROM players WHERE id = ?" + self._db.lock_row(), (player_id,)).fetchone()
            profile = upgrade_profile(json.loads(row[0]))
            result = change(profile)
            profile["revision"] = int(profile.get("revision", 0)) + 1
            now = time.time()
            self._db.execute(
                "UPDATE players SET profile = ?, updated_at = ? WHERE id = ?",
                (json.dumps(profile, ensure_ascii=False), now, player_id),
            )
            self._save_rank(player_id, profile, now)
            self._db.commit()
            return profile if result is None else result

    def _save_rank(self, player_id: str, profile: dict, now: float) -> None:
        """排行榜：各難度最高關。只有進度變高時才更新「到達時間」，同一關先到的人排前面。"""
        row = self._db.execute("SELECT normal, hard, hell FROM ranks WHERE player_id = ?", (player_id,)).fetchone()
        progress = profile.get("progress", {})
        if row is None:
            self._db.execute("INSERT INTO ranks (player_id, nickname) VALUES (?, ?)", (player_id, profile.get("nickname", "")))
            row = (0, 0, 0)
        self._db.execute("UPDATE ranks SET nickname = ? WHERE player_id = ?", (profile.get("nickname", ""), player_id))
        for i, d in enumerate(("normal", "hard", "hell")):
            v = int(progress.get(d, 0))
            if v != int(row[i]):
                self._db.execute(f"UPDATE ranks SET {d} = ?, {d}_at = ? WHERE player_id = ?", (v, now, player_id))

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
            # 一個陳述式完成「還沒用過才標記為已用」，同時兩個請求回報同一張憑證時只有一個拿得到
            row = self._db.execute(
                "UPDATE battle_sessions SET used = 1 WHERE id = ? AND player_id = ? AND used = 0 "
                "RETURNING stage, difficulty, weapon, started_at",
                (battle_id, player_id),
            ).fetchone()
            if row is None:
                return None
            self._db.commit()
            return {"stage": row[0], "difficulty": row[1], "weapon": row[2], "started_at": row[3]}

    def peek_battle(self, player_id: str, battle_id: str) -> dict | None:
        """還沒回報結果的開戰憑證（只看，不標記）。"""
        with self._lock:
            row = self._db.execute(
                "SELECT stage, difficulty, weapon, started_at FROM battle_sessions WHERE id = ? AND player_id = ? AND used = 0",
                (battle_id, player_id)).fetchone()
            return None if row is None else {"stage": row[0], "difficulty": row[1], "weapon": row[2], "started_at": row[3]}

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


def game_speed_max() -> float:
    return float(balance.config()["anti_cheat"].get("max_game_speed", 1))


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
    # 0.12 戰鬥可以加速（最多 max_game_speed 倍）：真實經過時間乘上倍數再比；遊戲內時間照原本比
    if elapsed * game_speed_max() < min_secs or duration < min_secs:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "too_fast", "過關時間不合理")
    wlevel = int(profile["weapons"].get(session["weapon"], {}).get("level", 1))
    power = balance.power_level(int(profile.get("turret_level", 1)), wlevel)
    margin = float(balance.config()["anti_cheat"]["power_margin_levels"])
    if power < balance.recommended_power(stage, difficulty) - margin:
        raise ApiError(HTTPStatus.UNPROCESSABLE_ENTITY, "implausible", "戰力和關卡差太多，這場不承認")


def apply_battle(profile: dict, stage: int, difficulty: str, cleared: bool, weapon: str,
                 kills: int = 0, day: str = "", now: int = -1) -> dict:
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
    day = day or today()
    progression.track(profile, "battles", 1, day)
    progression.track(profile, "kills", max(0, min(int(kills), progression.kills_cap(stage))), day)
    if cleared:
        progression.track(profile, "clears", 1, day)
        if balance.is_checkpoint(stage):
            progression.track(profile, "boss_clears", 1, day)
        if difficulty in ("hard", "hell"):
            progression.track(profile, difficulty + "_clears", 1, day)
    extra = meta.after_battle(profile, stage, difficulty, cleared, int(kills), now, int(rewards["gold"]))
    items = dict(rewards["items"])
    for k, n in extra["items"].items():
        items[k] = int(items.get(k, 0)) + int(n)
    return {
        "reward": rewards["gold"],
        "gold": rewards["gold"],
        "gems": rewards["gems"],
        "shards": rewards["shards"],
        "items": items,
        "first_clear": first_clear,
        "new_weapons": new_weapons,
        "pet_gold": extra["pet_gold"],
        "energy_refund": extra["energy_refund"],
        "percent": extra["percent"],
    }


def apply_challenge(profile: dict, day: str, cleared: bool, kills: int = 0, now_day: str = "") -> dict:
    """每日挑戰：過關且今天還沒領過才給獎勵；不影響關卡進度。
    day 是挑戰的日期（開戰那天），now_day 是任務計數用的日期（回報那天）。"""
    info = challenge_today(profile, day)
    out = {"reward": 0, "gold": 0, "gems": 0, "shards": {}, "items": {}, "first_clear": False, "new_weapons": [], "challenge": True}
    now_day = now_day or day
    progression.track(profile, "battles", 1, now_day)
    if info:
        variant = {"layout": info["layout"], "mechanics": info["mechanics"]}
        progression.track(profile, "kills", max(0, min(int(kills), progression.kills_cap(int(info["stage"]), variant))), now_day)
    if not cleared or not info or challenge_done(profile, day):
        return out
    progression.track(profile, "clears", 1, now_day)
    progression.track(profile, "challenge_clears", 1, now_day)
    r = info["rewards"]
    profile["gold"] = int(profile.get("gold", 0)) + int(r["gold"])
    profile["gems"] = int(profile.get("gems", 0)) + int(r["gems"])
    for w, n in r["shards"].items():
        out["new_weapons"] += balance.add_shards(profile["weapons"], w, int(n))
    profile["challenge"] = {"day": day, "cleared": True}
    out.update({"reward": int(r["gold"]), "gold": int(r["gold"]), "gems": int(r["gems"]), "shards": dict(r["shards"]), "first_clear": True})
    return out


UPGRADE_ERRORS = {"max_level": "砲台已滿級", "level_locked": "要打過更多關卡才能再升", "not_enough_gold": "金幣不足"}


def apply_upgrade(profile: dict, count: int = 1) -> None:
    """攻擊修煉（砲台等級）：一次升 count 級，金幣或上限不夠就升到能升的為止。"""
    r = meta.train(profile, "attack", count)
    if r["error"]:
        raise ApiError(HTTPStatus.CONFLICT, r["error"], UPGRADE_ERRORS[r["error"]])
    progression.track(profile, "upgrades", r["n"], today())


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
    progression.track(profile, "upgrades", 1, today())


def apply_weapon(profile: dict, weapon: str) -> None:
    if weapon not in balance.config()["weapons"]:
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_weapon", "沒有這把武器")
    if weapon not in owned(profile):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "武器還沒解鎖")
    profile["selected_weapon"] = weapon
    meta.drop_from_loadout(profile, weapon)


def shop_today(profile: dict, day: str) -> list:
    key = meta.shop_key(profile, day)
    offers = balance.shop_offers(profile["player_id"], key, int(profile["progress"].get("normal", 0)), owned(profile))
    shop = profile.get("shop", {})
    bought = shop.get("bought", {}) if shop.get("day") == key else {}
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
    key = meta.shop_key(profile, day)
    if shop.get("day") != key:
        shop = {"day": key, "bought": {}}
    shop["bought"][slot] = int(shop["bought"].get(slot, 0)) + 1
    profile["shop"] = shop
    progression.track(profile, "shop_buys", 1, day)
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
    progression.track(profile, "chests", 1, today())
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
        meta.drop_from_loadout(profile, weapon)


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

    def bearer_player(self) -> str | None:
        """有帶有效登入就回傳玩家 ID，沒有就 None（不丟錯）。"""
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            return None
        return self.store.player_for_token(auth[len("Bearer "):].strip())

    def client_ip(self) -> str:
        """有設 --trust-proxy（伺服器在反向代理後面）時用代理轉過來的 IP，否則用連線的 IP。"""
        if getattr(self.server, "trust_proxy", False):
            fwd = self.headers.get("X-Forwarded-For", "")
            if fwd:
                return fwd.split(",")[-1].strip()
        return self.client_address[0]

    def _limit(self, path: str) -> None:
        limits = getattr(self.server, "limits", None)
        if not limits:
            return
        if path.startswith("/api/v1/auth/"):
            limiter, key = limits["auth"], "ip:" + self.client_ip()
        elif path.startswith("/packs/"):
            limiter, key = limits["packs"], "ip:" + self.client_ip()
        else:
            auth = self.headers.get("Authorization", "")
            limiter, key = limits["api"], ("t:" + self._hash_token(auth)) if auth else "ip:" + self.client_ip()
        ok, wait = limiter.allow(key)
        if not ok:
            self._retry_after = max(1, int(wait + 0.999))
            raise ApiError(HTTPStatus.TOO_MANY_REQUESTS, "rate_limited", "請求太頻繁，請稍後再試")

    @staticmethod
    def _hash_token(auth: str) -> str:
        return hashlib.sha256(auth.encode()).hexdigest()[:24]

    def _dispatch(self, method: str):
        started = time.monotonic()
        path, _, qs = self.path.partition("?")
        self._status = 0
        self._retry_after = 0
        self._pid = ""
        try:
            self.query = {k: v[-1] for k, v in urllib.parse.parse_qs(qs).items()}
            self._limit(path)
            if method == "GET" and path.startswith("/packs/"):
                self._send_pack(path[len("/packs/"):])
                return
            route = ROUTES.get((method, path))
            if route is None:
                raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個 API")
            body = self._read_body() if method in ("POST", "PUT") else {}
            status, payload = self._run(route, body)
            self._send(status, payload)
        except ApiError as e:
            self._send(e.status, {"error": e.code, "message": e.message})
        except (social.SocialError, community.CommunityError) as e:
            self._send(e.status, {"error": e.code, "message": e.message})
        except google_auth.GoogleAuthError as e:
            self._send(HTTPStatus.UNAUTHORIZED, {"error": e.code, "message": e.message})
        except Exception as e:  # noqa: BLE001 - 不讓伺服器因單一請求掛掉
            # 錯誤細節只記在伺服器的紀錄裡，不回給遊戲（避免洩漏內部資訊）
            log = getattr(self.server, "request_log", None)
            if log:
                log.error(path, e)
            self._send(HTTPStatus.INTERNAL_SERVER_ERROR, {"error": "internal", "message": "伺服器發生錯誤"})
        finally:
            log = getattr(self.server, "request_log", None)
            if log and path not in ("/api/v1/health", "/api/v1/ready"):
                log.write(method=method, path=path, status=self._status, ms=round((time.monotonic() - started) * 1000, 1),
                          player=ops.short_hash(self._pid))

    # 撞到別的請求同時改同一筆資料時（只有 PostgreSQL 會發生），最多重做幾次
    RETRIES = 8

    def _run(self, route, body):
        """一個請求 = 資料庫的一段交易：成功就寫入；出錯就丟掉沒 commit 的部分；PostgreSQL 撞到同時修改就整個重做。"""
        for attempt in range(self.RETRIES + 1):
            self.store.begin_request()
            try:
                result = route(self, body)
            except BaseException as e:
                retry = self.store.retryable(e)
                try:
                    self.store.end_request(False)
                except dbmod.Retry:
                    retry = True
                if retry and attempt < self.RETRIES:
                    time.sleep(0.002 * (attempt + 1) * random.random())
                    continue
                raise
            try:
                self.store.end_request(True)
            except dbmod.Retry:
                if attempt < self.RETRIES:
                    time.sleep(0.002 * (attempt + 1) * random.random())
                    continue
                raise
            return result
        raise ApiError(HTTPStatus.SERVICE_UNAVAILABLE, "busy", "伺服器忙碌，請稍後再試")

    def _send_pack(self, name: str):
        # 只允許 manifest.json 和 <英數字>.pck，避免讀到資料夾外的檔案
        if not (name == "manifest.json" or (name.endswith(".pck") and name[:-4].replace("_", "").isalnum())):
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        path = Path(self.server.packs_dir) / name
        if not path.is_file():
            raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個檔案")
        data = path.read_bytes()
        self._status = 200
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
        self._status = int(status)
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        if getattr(self, "_retry_after", 0):
            self.send_header("Retry-After", str(self._retry_after))
        self.end_headers()
        self.wfile.write(data)

    def player_id(self) -> str:
        auth = self.headers.get("Authorization", "")
        if not auth.startswith("Bearer "):
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "需要登入")
        pid = self.store.player_for_token(auth[len("Bearer "):].strip())
        if pid is None:
            raise ApiError(HTTPStatus.UNAUTHORIZED, "unauthorized", "登入已失效")
        if self.store.is_banned(pid):
            raise ApiError(HTTPStatus.FORBIDDEN, "banned", "這個帳號已被停權")
        self._pid = pid
        return pid


def r_health(h: Handler, _body):
    return HTTPStatus.OK, {"ok": True, "api_version": API_VERSION, "max_stage": balance.max_stage(), "version": SERVER_VERSION,
                           "region": regions.info()}


def r_regions(h: Handler, _body):
    """遊戲選區用：有哪些區域、這台伺服器是哪一區。"""
    return HTTPStatus.OK, regions.public_catalog()


def r_ready(h: Handler, _body):
    """給負載平衡器或監控用：資料庫可以讀寫才算準備好。"""
    if not h.store.ping():
        raise ApiError(HTTPStatus.SERVICE_UNAVAILABLE, "db_unavailable", "資料庫無法使用")
    return HTTPStatus.OK, {"ok": True}


def r_guest(h: Handler, body):
    device_id = str(body.get("device_id", "")).strip()
    if not (8 <= len(device_id) <= 128):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_device", "裝置 ID 不正確")
    token, profile = h.store.login_guest(device_id, body.get("nickname", ""))
    refund, profile = refund_revives(h, profile)
    return HTTPStatus.OK, {"token": token, "profile": profile, "region": regions.info(), "revive_refund": refund}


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
    mode = str(body.get("mode", "stage"))
    weapon = str(body.get("weapon", ""))
    if mode == CHALLENGE:
        # 每日挑戰：關卡、路線、機制都由伺服器依今天的日期和玩家進度決定
        day = day_of(now)
        info = check_challenge_start(h.store.get_profile(pid), day, weapon)
        bid = h.store.start_battle(pid, int(info["stage"]), CHALLENGE, weapon, now)
        return HTTPStatus.OK, {"battle_id": bid, "challenge": info, "min_seconds": round(balance.challenge_min_seconds(info), 1)}
    if mode in ("dungeon", "hall"):
        # 副本、挑戰大廳：不花體力；副本每天有次數，挑戰大廳不限次數（獎勵每週各領一次）
        profile = h.store.get_profile(pid)
        if weapon not in owned(profile):
            raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "還沒有這把武器")
        if mode == "dungeon":
            key = str(body.get("dungeon", ""))
            err = meta.check_dungeon_start(profile, key, day_of(now))
            if err:
                raise ApiError(HTTPStatus.CONFLICT, err, "副本不能開始")
        else:
            key = str(body.get("tier", ""))
            if not meta.hall_tier(key) or not meta.hall_unlocked(profile):
                raise ApiError(HTTPStatus.CONFLICT, "locked", "挑戰大廳還沒解鎖")
        bid = h.store.start_battle(pid, meta.dungeon_stage(profile), mode + ":" + key, weapon, now)
        return HTTPStatus.OK, {"battle_id": bid, "week": meta.week_of(day_of(now))}
    try:
        stage = int(body.get("stage"))
        difficulty = str(body.get("difficulty", "normal"))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    check_battle_start(h.store.get_profile(pid), stage, difficulty, weapon)

    def spend(p):
        err = meta.energy_spend(p, int(now), meta.stage_energy_cost(stage, difficulty))
        if err:
            raise ApiError(HTTPStatus.CONFLICT, err, "體力不夠")

    profile = h.store.update_profile(pid, spend)
    bid = h.store.start_battle(pid, stage, difficulty, weapon, now)
    return HTTPStatus.OK, {"battle_id": bid, "min_seconds": round(balance.min_clear_seconds(stage, difficulty), 1), "profile": profile}


def _mode_percent(profile: dict, session: dict, kills: int, cleared: bool, elapsed: float, duration: float) -> tuple:
    """副本、挑戰大廳的進度（擊殺比例 %）：擊殺數不能超過隻數；時間太短時進度打折（不可能比怪物進場還快打完）。"""
    mode, key = str(session["difficulty"]).split(":", 1)
    if mode == "dungeon":
        params = meta.dungeon_params(profile, key)
        variant = {"layout": params["layout"], "mechanics": [], "cells": params["cells"], "hp_x": float(meta.cfg("dungeons")["hp_x"])}
    else:
        params = meta.hall_params(profile, key, meta.week_of(session_day(session)))
        variant = {"layout": params["layout"], "mechanics": params["mechanics"], "cells": params["cells"], "hp_x": float(meta.hall_tier(key).get("hp_x", 1.0))}
    cells = int(params["cells"])
    pct = 100 if cleared else min(99, max(0, int(kills) * 100 // max(1, cells)))
    min_secs = balance.min_clear_seconds(int(session["stage"]), "normal", variant)
    if min_secs > 0:
        allowed = int(100 * min(elapsed * game_speed_max(), duration) / min_secs)
        pct = min(pct, max(0, allowed))
    return mode, key, pct


def r_battle(h: Handler, body):
    try:
        battle_id = str(body.get("battle_id", ""))
        cleared = bool(body.get("cleared"))
        duration = float(body.get("duration_sec", 0))
        kills = int(body.get("kills", 0))
        revives = int(body.get("revives", 0))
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

    if ":" in str(session["difficulty"]):
        rng = random.Random()

        def change_mode(p):
            meta.revive_settle(p, battle_id, revives)
            mode, key, pct = _mode_percent(p, session, kills, cleared, elapsed, duration)
            if mode == "dungeon":
                holder.update(meta.apply_dungeon(p, key, pct, session_day(session), RandInt(rng)))
            else:
                holder.update(meta.apply_hall(p, key, pct, meta.week_of(session_day(session))))
            progression.track(p, "battles", 1, day_of(_now(h)))
            progression.track(p, "kills", max(0, min(int(kills), 300)), day_of(_now(h)))
            holder.setdefault("gold", 0)
            holder["mode"] = mode

        profile = h.store.update_profile(pid, change_mode)
        h.store.log_battle(pid, int(session["stage"]), cleared, duration, int(holder.get("gold", 0)))
        return HTTPStatus.OK, {"result": holder, "profile": profile}

    def change(p):
        check_battle_result(p, session, cleared, duration, elapsed)
        meta.revive_settle(p, battle_id, revives)
        now_day = day_of(_now(h))
        if str(session["difficulty"]) == CHALLENGE:
            holder.update(apply_challenge(p, session_day(session), cleared, kills, now_day))
        else:
            holder.update(apply_battle(p, int(session["stage"]), str(session["difficulty"]), cleared, str(session["weapon"]), kills, now_day, int(_now(h))))

    profile = h.store.update_profile(pid, change)
    h.store.log_battle(pid, int(session["stage"]), cleared, duration, holder["gold"])
    return HTTPStatus.OK, {"result": holder, "profile": profile}


def r_battle_revive(h: Handler, body):
    """戰鬥中復活：價格由伺服器依開戰憑證上的關卡和難度算。討伐和挑戰大廳不能復活（data/balance.json revive.modes）。"""
    pid = h.player_id()
    battle_id = str(body.get("battle_id", ""))
    try:
        n = int(body.get("n", 0))
        done = int(body.get("done", 0))
        price = int(body.get("price", -1))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    session = h.store.peek_battle(pid, battle_id)
    if session is None:
        raise ApiError(HTTPStatus.CONFLICT, "bad_battle", "沒有這場戰鬥，或已經回報過")
    if "done" in body:
        return HTTPStatus.OK, {"profile": h.store.update_profile(pid, lambda p: meta.revive_done(p, battle_id, done))}
    mode = meta.revive_mode(str(session["difficulty"]))
    if mode not in meta.cfg("revive")["modes"]:
        raise ApiError(HTTPStatus.CONFLICT, "revive_limit", "這個模式不能復活")
    difficulty = str(session["difficulty"]) if mode == "stage" else "normal"
    cost = meta.revive_price(int(session["stage"]), difficulty, n)
    if price >= 0 and cost and int(cost["price"]) != price:
        # 畫面上的價格和伺服器不同（遊戲版本舊）：不照沒看過的價格扣
        raise ApiError(HTTPStatus.CONFLICT, "price_changed", "價格不一樣，請更新遊戲")
    holder = {}

    def pay(p):
        holder.update(meta.revive_pay(p, battle_id, int(session["stage"]), difficulty, n))
        if holder["error"]:
            raise ApiError(HTTPStatus.CONFLICT, holder["error"], "不能復活")

    profile = h.store.update_profile(pid, pay)
    return HTTPStatus.OK, {"revive": holder, "profile": profile}


def refund_revives(h: Handler, profile: dict) -> tuple:
    """登入時：上一場付了復活費卻沒打完（斷線、重新整理）就退還。回傳 (退還內容, 存檔)。"""
    r = profile.get("revive")
    if not isinstance(r, dict) or r.get("back"):
        return {}, profile
    holder = {}
    profile = h.store.update_profile(profile["player_id"], lambda p: holder.update(meta.revive_refund(p)))
    return {k: v for k, v in holder.items() if v}, profile


def r_upgrade(h: Handler, body):
    try:
        count = int(body.get("count", 1))
    except (TypeError, ValueError):
        count = 1
    profile = h.store.update_profile(h.player_id(), lambda p: apply_upgrade(p, count))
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


class RandInt:
    """把 random.Random 包成 meta 規則要的介面（只用 randint）。"""

    def __init__(self, rng):
        self.rng = rng

    def randint(self, a: int, b: int) -> int:
        return self.rng.randint(a, b)


def r_meta(h: Handler, body):
    """養成與經濟的所有動作（寵物、裝備、造型、能力、商店、關卡寶箱、挑戰大廳領獎、買體力），規則在 server/meta.py。"""
    action = str(body.get("action", ""))
    args = body.get("args", {})
    if not isinstance(args, dict):
        args = {}
    now = int(_now(h))
    rng = RandInt(random.Random())
    holder = {}
    profile = h.store.update_profile(h.player_id(), lambda p: holder.update(meta.dispatch(p, action, args, now, today_at(now), rng)))
    if holder.get("error"):
        status = HTTPStatus.BAD_REQUEST if holder["error"] == "bad_request" else HTTPStatus.CONFLICT
        return status, {"error": holder["error"], "message": "不能執行", "profile": profile}
    return HTTPStatus.OK, {"result": holder, "profile": profile, "now": now}


def today_at(ts: float) -> str:
    return day_of(ts)


def _now(h: Handler) -> float:
    return getattr(h.server, "clock", time.time)()


def r_google(h: Handler, body):
    """Google 登入。已綁定 → 登入那個帳號；有帶訪客登入 → 綁定到目前帳號；都沒有 → 建新帳號。"""
    ids = getattr(h.server, "google_client_ids", [])
    if not ids:
        raise ApiError(HTTPStatus.SERVICE_UNAVAILABLE, "google_not_configured", "伺服器還沒設定 Google 登入")
    claims = google_auth.verify_id_token(str(body.get("id_token", "")), ids, h.server.google_jwks, _now(h))
    key = google_auth.sub_key(claims["sub"])
    pid = h.store.google_player(key)
    created = False
    if pid is None:
        pid = h.bearer_player()
        if pid is None:
            _token, profile = h.store.login_guest("google-" + key[:40], body.get("nickname", ""))
            pid = profile["player_id"]
            created = True
        h.store.link_google(key, pid)
        h.store.update_profile(pid, lambda p: p.setdefault("linked", {}).update(google=True))
    if h.store.is_banned(pid):
        raise ApiError(HTTPStatus.FORBIDDEN, "banned", "這個帳號已被停權")
    token = h.store.issue_token(pid)
    refund, profile = refund_revives(h, h.store.get_profile(pid))
    return HTTPStatus.OK, {"token": token, "profile": profile, "created": created, "region": regions.info(), "revive_refund": refund}


def r_test_progress(h: Handler, body):
    """只給自動測試用（--test-hooks）：直接設定自己的普通難度進度和砲台等級（也可以設金幣、寶石）。正式環境不會有這個 API。"""
    if not getattr(h.server, "test_hooks", False):
        raise ApiError(HTTPStatus.NOT_FOUND, "not_found", "沒有這個 API")
    n = max(0, min(int(body.get("normal", 0)), balance.max_stage()))
    def change(p):
        p["progress"]["normal"] = n
        p["turret_level"] = balance.expected_turret_level(n)
        for w in ("gold", "gems"):
            if w in body:
                p[w] = max(0, int(body[w]))

    profile = h.store.update_profile(h.player_id(), change)
    return HTTPStatus.OK, {"profile": profile}


def r_social(h: Handler, _body):
    return HTTPStatus.OK, h.social.overview(h.player_id(), _now(h))


def r_social_do(h: Handler, action):
    pid = h.player_id()
    out = action(h.social, pid)
    return HTTPStatus.OK, {"ok": True, "result": out}


def r_raid_battle(h: Handler, body):
    pid = h.player_id()
    weapon = str(body.get("weapon", ""))
    profile = h.store.get_profile(pid)
    if weapon not in owned(profile):
        raise ApiError(HTTPStatus.CONFLICT, "weapon_locked", "還沒有這把武器")

    def spend(n: int):
        def change(p):
            if int(p.get("gems", 0)) < n:
                raise ApiError(HTTPStatus.CONFLICT, "not_enough_gems", "寶石不夠")
            p["gems"] = int(p["gems"]) - n
        h.store.update_profile(pid, change)

    out = h.social.begin_attempt(pid, str(body.get("raid_id", "")), weapon, bool(body.get("use_gems", False)), _now(h), spend)
    out["profile"] = h.store.get_profile(pid)
    return HTTPStatus.OK, out


def r_raid_result(h: Handler, body):
    pid = h.player_id()
    try:
        damage = max(0, int(body.get("damage", 0)))
        duration = float(body.get("duration_sec", 0))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    profile = h.store.get_profile(pid)
    row = h.social._one("SELECT weapon FROM raid_sessions WHERE id = ? AND player_id = ?", (str(body.get("battle_id", "")), pid))
    weapon = row[0] if row else ""
    power = balance.power_level(int(profile.get("turret_level", 1)), int(profile["weapons"].get(weapon, {}).get("level", 1)))
    out = h.social.finish_attempt(pid, str(body.get("battle_id", "")), damage, duration, _now(h), power,
                                  bool(getattr(h.server, "trust_client_time", False)))
    out["profile"] = h.store.update_profile(pid, lambda p: progression.track(p, "raid_attempts", 1, day_of(_now(h))))
    return HTTPStatus.OK, out


def r_raid_claim(h: Handler, body):
    pid = h.player_id()
    reward = h.social.claim(pid, str(body.get("raid_id", "")), _now(h))
    new_weapons: list = []

    def change(p):
        p["gold"] = int(p.get("gold", 0)) + int(reward["gold"])
        p["gems"] = int(p.get("gems", 0)) + int(reward["gems"])
        add_items(p, reward["items"])
        if reward.get("outcome") == "kill":
            progression.track(p, "raid_kills", 1, day_of(_now(h)))

    profile = h.store.update_profile(pid, change)
    return HTTPStatus.OK, {"reward": reward, "new_weapons": new_weapons, "profile": profile}


def r_missions(h: Handler, _body):
    day = day_of(_now(h))
    return HTTPStatus.OK, {"missions": progression.view(h.store.get_profile(h.player_id()), day, True)}


def r_missions_claim(h: Handler, body):
    """領任務、全勤、成就或登入獎勵 {kind: daily|bonus|achievement|login, id}。"""
    kind = str(body.get("kind", ""))
    mid = str(body.get("id", ""))
    day = day_of(_now(h))
    holder = {}

    def change(p):
        if kind == "daily":
            out = progression.claim_daily(p, mid, day, True)
        elif kind == "bonus":
            out = progression.claim_bonus(p, day, True)
        elif kind == "achievement":
            out = progression.claim_achievement(p, mid, True)
        elif kind == "login":
            out = progression.claim_login(p, day)
        else:
            out = {"error": "bad_mission"}
        if out["error"]:
            raise ApiError(HTTPStatus.CONFLICT if out["error"] != "bad_mission" else HTTPStatus.BAD_REQUEST, out["error"], "不能領這個獎勵")
        holder.update(out)

    profile = h.store.update_profile(h.player_id(), change)
    holder.pop("error", None)
    return HTTPStatus.OK, {"claimed": holder, "profile": profile, "missions": progression.view(profile, day, True)}


def r_mail(h: Handler, _body):
    return HTTPStatus.OK, h.community.mailbox(h.player_id(), _now(h))


def _mail_id(body) -> int:
    try:
        return int(body.get("id"))
    except (TypeError, ValueError):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")


def r_mail_read(h: Handler, body):
    pid = h.player_id()
    h.community.read(pid, _mail_id(body), _now(h))
    return HTTPStatus.OK, h.community.mailbox(pid, _now(h))


def r_mail_claim(h: Handler, body):
    """領信件獎勵 {ids: [...]}，不帶 ids 就全部領。"""
    pid = h.player_id()
    ids = body.get("ids") or []
    if not isinstance(ids, list):
        raise ApiError(HTTPStatus.BAD_REQUEST, "bad_request", "參數不正確")
    holder = {}

    def grant(total):
        holder["profile"] = h.store.update_profile(pid, lambda p: progression.grant(p, total))

    out = h.community.claim(pid, ids, _now(h), grant)
    box = h.community.mailbox(pid, _now(h))
    return HTTPStatus.OK, dict(box, claimed=out, profile=holder["profile"])


def r_mail_delete(h: Handler, body):
    pid = h.player_id()
    h.community.delete_mail(pid, _mail_id(body), _now(h))
    return HTTPStatus.OK, h.community.mailbox(pid, _now(h))


def r_ranking(h: Handler, _body):
    q = getattr(h, "query", {})
    return HTTPStatus.OK, h.community.ranking(h.player_id(), str(q.get("board", "normal")), str(q.get("scope", "global")))


def r_account_export(h: Handler, _body):
    """下載自己的所有資料（各國個資法給玩家的「查閱／可攜」權利）：存檔、好友、公會、信件、近 90 天戰鬥紀錄。"""
    return HTTPStatus.OK, {"export": h.community.export_player(h.player_id()), "region": regions.info()}


def r_account_delete(h: Handler, body):
    """刪除帳號：要帶 {"confirm": "DELETE"}，避免誤觸。刪掉後這個登入就失效。"""
    if body.get("confirm") != "DELETE":
        raise ApiError(HTTPStatus.BAD_REQUEST, "confirm_needed", "需要確認")
    h.community.delete_player(h.player_id())
    return HTTPStatus.OK, {"deleted": True}


ROUTES = {
    ("GET", "/api/v1/health"): r_health,
    ("GET", "/api/v1/ready"): r_ready,
    ("GET", "/api/v1/regions"): r_regions,
    ("GET", "/api/v1/account/export"): r_account_export,
    ("POST", "/api/v1/auth/guest"): r_guest,
    ("GET", "/api/v1/profile"): r_get_profile,
    ("PUT", "/api/v1/profile"): r_put_profile,
    ("POST", "/api/v1/battles/start"): r_battle_start,
    ("POST", "/api/v1/battles/result"): r_battle,
    ("POST", "/api/v1/battles/revive"): r_battle_revive,
    ("POST", "/api/v1/meta"): r_meta,
    ("POST", "/api/v1/turret/upgrade"): r_upgrade,
    ("POST", "/api/v1/weapons/upgrade"): r_weapon_upgrade,
    ("POST", "/api/v1/weapon/select"): r_weapon,
    ("GET", "/api/v1/shop"): r_shop,
    ("POST", "/api/v1/shop/buy"): r_shop_buy,
    ("POST", "/api/v1/items/open"): r_open_item,
    ("POST", "/api/v1/auth/google"): r_google,
    ("GET", "/api/v1/social"): r_social,
    ("POST", "/api/v1/test/progress"): r_test_progress,
    ("POST", "/api/v1/friends/add"): lambda h, b: r_social_do(h, lambda s, pid: s.add_friend(pid, b.get("code"))),
    ("POST", "/api/v1/friends/accept"): lambda h, b: r_social_do(h, lambda s, pid: s.accept_friend(pid, str(b.get("player_id", "")))),
    ("POST", "/api/v1/friends/remove"): lambda h, b: r_social_do(h, lambda s, pid: s.remove_friend(pid, str(b.get("player_id", "")))),
    ("POST", "/api/v1/guilds/create"): lambda h, b: r_social_do(h, lambda s, pid: s.create_guild(pid, b.get("name"))),
    ("POST", "/api/v1/guilds/join"): lambda h, b: r_social_do(h, lambda s, pid: s.join_guild(pid, b.get("code"))),
    ("POST", "/api/v1/guilds/leave"): lambda h, b: r_social_do(h, lambda s, pid: s.leave_guild(pid)),
    ("POST", "/api/v1/parties/create"): lambda h, b: r_social_do(h, lambda s, pid: s.create_party(pid)),
    ("POST", "/api/v1/parties/join"): lambda h, b: r_social_do(h, lambda s, pid: s.join_party(pid, b.get("code"))),
    ("POST", "/api/v1/parties/invite"): lambda h, b: r_social_do(h, lambda s, pid: s.invite_party(pid, str(b.get("player_id", "")))),
    ("POST", "/api/v1/parties/accept"): lambda h, b: r_social_do(h, lambda s, pid: s.accept_party(pid, str(b.get("party_id", "")))),
    ("POST", "/api/v1/parties/leave"): lambda h, b: r_social_do(h, lambda s, pid: s.leave_party(pid)),
    ("POST", "/api/v1/raids/start"): lambda h, b: r_social_do(h, lambda s, pid: s.start_raid(pid, str(b.get("group", "party")), _now(h))),
    ("POST", "/api/v1/raids/battle"): r_raid_battle,
    ("POST", "/api/v1/raids/result"): r_raid_result,
    ("POST", "/api/v1/raids/claim"): r_raid_claim,
    ("GET", "/api/v1/missions"): r_missions,
    ("POST", "/api/v1/missions/claim"): r_missions_claim,
    ("GET", "/api/v1/mail"): r_mail,
    ("POST", "/api/v1/mail/read"): r_mail_read,
    ("POST", "/api/v1/mail/claim"): r_mail_claim,
    ("POST", "/api/v1/mail/delete"): r_mail_delete,
    ("GET", "/api/v1/ranking"): r_ranking,
    ("POST", "/api/v1/account/delete"): r_account_delete,
}


class GameHTTPServer(ThreadingHTTPServer):
    # 同時連進來的連線可以排隊多少個。Python 預設只有 5，很多玩家同一瞬間連線時，多出來的會被直接斷線
    # （壓力測試同時 40 個登入時發生過）。
    request_queue_size = 512
    daemon_threads = True


def make_server(host: str, port: int, db_path: str | Path, verbose: bool = False,
                packs_dir: str | Path = DEFAULT_PACKS) -> ThreadingHTTPServer:
    store = Store(db_path)
    soc = social.Social(store)
    handler = type("BoundHandler", (Handler,), {"store": store, "social": soc, "community": community.Community(store, soc)})
    httpd = GameHTTPServer((host, port), handler)
    # Google 登入：允許的 OAuth 用戶端 ID（REN 的 Google Cloud 專案建立後填入）；金鑰快取可在測試時替換
    httpd.google_client_ids = [x.strip() for x in os.environ.get("EARTH_DEFENSE_GOOGLE_CLIENT_IDS", "").split(",") if x.strip()]
    httpd.google_jwks = google_auth.JwksCache()
    httpd.verbose = verbose
    httpd.packs_dir = str(packs_dir)
    httpd.trust_proxy = False
    httpd.request_log = None
    httpd.limits = make_limits()
    return httpd


def make_limits(auth_per_min: float = 30, api_per_sec: float = 20, packs_per_min: float = 60) -> dict:
    """預設限流：登入每個 IP 每分鐘 30 次（可以瞬間 30 次）、一般 API 每個玩家每秒 20 次（瞬間 60 次）、語言包每分鐘 60 次。"""
    return {
        "auth": ops.RateLimiter(auth_per_min / 60.0, auth_per_min),
        "api": ops.RateLimiter(api_per_sec, api_per_sec * 3),
        "packs": ops.RateLimiter(packs_per_min / 60.0, max(10.0, packs_per_min / 6)),
    }


def main():
    parser = argparse.ArgumentParser(description="地球保衛戰 遊戲伺服器")
    parser.add_argument("--host", default=os.environ.get("EARTH_DEFENSE_HOST", "127.0.0.1"))
    parser.add_argument("--port", type=int, default=int(os.environ.get("EARTH_DEFENSE_PORT", "8787")))
    parser.add_argument("--db", default=os.environ.get("EARTH_DEFENSE_DB", str(DEFAULT_DB)))
    parser.add_argument("--packs", default=os.environ.get("EARTH_DEFENSE_PACKS", str(DEFAULT_PACKS)))
    parser.add_argument("--verbose", action="store_true")
    parser.add_argument("--trust-client-time", action="store_true",
                        help="只給自動測試用：過關時間改信任遊戲回報的秒數（快轉測試時真實時間太短）。正式環境不要開")
    parser.add_argument("--test-hooks", action="store_true",
                        help="只給自動測試用：開放 /api/v1/test/progress。正式環境不要開")
    parser.add_argument("--google-test-jwks", default="",
                        help="只給自動測試用：用這個檔案裡的金鑰驗 Google token，不連 Google")
    parser.add_argument("--trust-proxy", action="store_true", default=os.environ.get("EARTH_DEFENSE_TRUST_PROXY") == "1",
                        help="伺服器在反向代理（例如 Caddy、nginx）後面時開啟，限流才會用玩家真正的 IP")
    parser.add_argument("--log", choices=["json", "off"], default=os.environ.get("EARTH_DEFENSE_LOG", "json"),
                        help="請求記錄：json（每個請求一行，印到標準輸出）或 off")
    parser.add_argument("--auth-per-min", type=float, default=float(os.environ.get("EARTH_DEFENSE_AUTH_PER_MIN", "30")))
    parser.add_argument("--region", default=os.environ.get("EARTH_DEFENSE_REGION", "dev"),
                        help="這台伺服器屬於哪一區（data/regions.json）：決定每日重置時間和新玩家 ID 的區域代碼")
    parser.add_argument("--api-per-sec", type=float, default=float(os.environ.get("EARTH_DEFENSE_API_PER_SEC", "20")))
    args = parser.parse_args()
    if args.test_hooks or args.trust_client_time or args.google_test_jwks:
        print("警告：開了測試用旗標（--test-hooks／--trust-client-time／--google-test-jwks），正式環境不要開", flush=True)
    regions.configure(args.region)
    httpd = make_server(args.host, args.port, args.db, args.verbose, args.packs)
    httpd.trust_client_time = args.trust_client_time
    httpd.test_hooks = args.test_hooks
    httpd.trust_proxy = args.trust_proxy
    httpd.request_log = ops.RequestLog(enabled=args.log == "json")
    httpd.limits = make_limits(args.auth_per_min, args.api_per_sec)
    if args.google_test_jwks:
        jwks = json.loads(Path(args.google_test_jwks).read_text(encoding="utf-8"))
        httpd.google_jwks = google_auth.JwksCache(fetch=lambda: (jwks, 3600.0))
    print(f"地球保衛戰伺服器啟動：http://{args.host}:{args.port}  區域：{regions.current()}（每日重置 UTC{regions.day_offset_hours():+g} 時）"
          f"  資料庫：{dbmod.redact(args.db)}", flush=True)
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
