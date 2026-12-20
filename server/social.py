"""好友、公會、隊伍與團隊討伐（非同步共用血條）。

資料都在同一個 SQLite 檔（和存檔同一把鎖）。討伐的等級、血量、機制、每場承認的傷害上限、
獎勵全部由伺服器算（server/balance.py 的 raid_*），遊戲端只負責把戰鬥打出來、回報打了多少傷害。

規則摘要（數字在 data/balance.json 的 raid）：
  - 好友：用好友碼加；對方也加我（或接受）才算好友。最多 50 位。
  - 公會：建立時給公會碼，用公會碼加入，最多 guild_max 人；會長離開時交給最早加入的人。
  - 隊伍：最多 party_max 人；用隊伍碼加入，或邀請好友、公會成員。
  - 討伐：隊伍或公會人數 >= min_members 才能開；一個隊伍／公會同時只有一場。
    血量 = 隊員平均普通進度的預期傷害 × 每天次數 × 天數 × 人數 × fill。
    每人每天 attempts_per_day 次免費，之後每次 extra_attempt_gems 寶石，最多 extra_attempts_max 次。
    每場承認的傷害不超過「依戰力和實際經過時間算出的上限」。血量剩一半以下進入第二階段（多一種機制）。
    打倒或期限到之後，有出過手的人各自領獎（打倒：寶箱 + 寶石 + 金幣，傷害第一名多一個稀有寶箱；
    期限到：一般寶箱 + 依進度比例的金幣）。
"""
from __future__ import annotations

import json
import re
import secrets
import time

import balance
import regions

FRIEND_MAX = 50
CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"  # 不含容易看錯的 0/O、1/I
GUILD_NAME_MIN, GUILD_NAME_MAX = 2, 16

SCHEMA = """
CREATE TABLE IF NOT EXISTS codes (player_id TEXT PRIMARY KEY, code TEXT UNIQUE NOT NULL);
CREATE TABLE IF NOT EXISTS friends (a TEXT NOT NULL, b TEXT NOT NULL, state TEXT NOT NULL, created_at REAL NOT NULL, PRIMARY KEY (a, b));
CREATE TABLE IF NOT EXISTS guilds (id TEXT PRIMARY KEY, name TEXT NOT NULL, code TEXT UNIQUE NOT NULL, leader TEXT NOT NULL, created_at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS guild_members (player_id TEXT PRIMARY KEY, guild_id TEXT NOT NULL, joined_at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS parties (id TEXT PRIMARY KEY, code TEXT UNIQUE NOT NULL, leader TEXT NOT NULL, created_at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS party_members (player_id TEXT PRIMARY KEY, party_id TEXT NOT NULL, joined_at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS party_invites (party_id TEXT NOT NULL, player_id TEXT NOT NULL, from_id TEXT NOT NULL, created_at REAL NOT NULL, PRIMARY KEY (party_id, player_id));
CREATE TABLE IF NOT EXISTS raids (
    id TEXT PRIMARY KEY, group_type TEXT NOT NULL, group_id TEXT NOT NULL, seed TEXT NOT NULL,
    level INTEGER NOT NULL, members INTEGER NOT NULL, hp_max INTEGER NOT NULL, hp_left INTEGER NOT NULL,
    created_at REAL NOT NULL, deadline REAL NOT NULL, state TEXT NOT NULL, ended_at REAL);
CREATE TABLE IF NOT EXISTS raid_damage (raid_id TEXT NOT NULL, player_id TEXT NOT NULL, damage INTEGER NOT NULL, attempts INTEGER NOT NULL, PRIMARY KEY (raid_id, player_id));
CREATE TABLE IF NOT EXISTS raid_sessions (id TEXT PRIMARY KEY, raid_id TEXT NOT NULL, player_id TEXT NOT NULL, weapon TEXT NOT NULL, phase INTEGER NOT NULL, started_at REAL NOT NULL, used INTEGER NOT NULL DEFAULT 0);
CREATE TABLE IF NOT EXISTS raid_daily (player_id TEXT NOT NULL, day TEXT NOT NULL, attempts INTEGER NOT NULL, PRIMARY KEY (player_id, day));
CREATE TABLE IF NOT EXISTS raid_claims (raid_id TEXT NOT NULL, player_id TEXT NOT NULL, claimed_at REAL NOT NULL, PRIMARY KEY (raid_id, player_id));
"""


class SocialError(Exception):
    """status 是 HTTP 狀態碼（數字），code 是錯誤代碼（遊戲端用來找翻譯）。"""

    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def day_of(ts: float) -> str:
    return regions.day_of(ts)


def _code(n: int) -> str:
    return "".join(secrets.choice(CODE_ALPHABET) for _ in range(n))


def clean_guild_name(name) -> str:
    text = re.sub(r"[\x00-\x1f\x7f]", "", str(name or "")).strip()
    text = re.sub(r"\s+", " ", text)
    if not (GUILD_NAME_MIN <= len(text) <= GUILD_NAME_MAX):
        raise SocialError(400, "bad_guild_name", "公會名稱要 2～16 個字")
    return text


class Social:
    def __init__(self, store):
        self.store = store
        self.db = store._db
        self.lock = store.group_lock  # SQLite：和存檔同一把鎖；PostgreSQL：所有伺服器行程共用的群組鎖
        with self.lock:
            self.db.executescript(SCHEMA)
            self.db.commit()

    # --- 小工具 ---------------------------------------------------------------

    def _one(self, sql, args=()):
        return self.db.execute(sql, args).fetchone()

    def _all(self, sql, args=()):
        return self.db.execute(sql, args).fetchall()

    def _profile(self, pid: str) -> dict:
        row = self._one("SELECT profile FROM players WHERE id = ?", (pid,))
        return json.loads(row[0]) if row else {}

    def _card(self, pid: str) -> dict:
        """別人看得到的玩家資料：暱稱、普通進度、砲台等級。"""
        p = self._profile(pid)
        return {"player_id": pid, "nickname": p.get("nickname", ""), "progress": int(p.get("progress", {}).get("normal", 0)),
                "turret_level": int(p.get("turret_level", 1)), "code": self._code_of(pid)}

    def _code_of(self, pid: str) -> str:
        row = self._one("SELECT code FROM codes WHERE player_id = ?", (pid,))
        if row:
            return row[0]
        while True:
            code = _code(8)
            if not self._one("SELECT 1 FROM codes WHERE code = ?", (code,)):
                self.db.execute("INSERT INTO codes (player_id, code) VALUES (?, ?)", (pid, code))
                self.db.commit()
                return code

    def _player_by_code(self, code: str) -> str:
        row = self._one("SELECT player_id FROM codes WHERE code = ?", (str(code or "").strip().upper(),))
        if not row:
            raise SocialError(404, "no_player", "找不到這個好友碼")
        return row[0]

    def _guild_of(self, pid: str) -> str | None:
        row = self._one("SELECT guild_id FROM guild_members WHERE player_id = ?", (pid,))
        return row[0] if row else None

    def _party_of(self, pid: str) -> str | None:
        row = self._one("SELECT party_id FROM party_members WHERE player_id = ?", (pid,))
        return row[0] if row else None

    def _members(self, table: str, key: str, gid: str) -> list:
        return [r[0] for r in self._all(f"SELECT player_id FROM {table} WHERE {key} = ? ORDER BY joined_at", (gid,))]

    def _is_friend(self, a: str, b: str) -> bool:
        return bool(self._one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'accepted'", (a, b)))

    # --- 好友 -----------------------------------------------------------------

    def add_friend(self, pid: str, code: str) -> None:
        with self.lock:
            other = self._player_by_code(code)
            if other == pid:
                raise SocialError(400, "self_friend", "不能加自己")
            if self._is_friend(pid, other):
                return
            count = self._one("SELECT COUNT(*) FROM friends WHERE a = ? AND state = 'accepted'", (pid,))[0]
            if count >= FRIEND_MAX:
                raise SocialError(409, "friends_full", "好友已滿")
            now = time.time()
            if self._one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", (other, pid)):
                self._accept(pid, other, now)
            else:
                self.db.execute("INSERT INTO friends (a, b, state, created_at) VALUES (?, ?, 'pending', ?) ON CONFLICT DO NOTHING", (pid, other, now))
            self.db.commit()

    def _accept(self, pid: str, other: str, now: float) -> None:
        self.db.execute("DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)", (pid, other, other, pid))
        self.db.execute("INSERT INTO friends (a, b, state, created_at) VALUES (?, ?, 'accepted', ?)", (pid, other, now))
        self.db.execute("INSERT INTO friends (a, b, state, created_at) VALUES (?, ?, 'accepted', ?)", (other, pid, now))

    def accept_friend(self, pid: str, other: str) -> None:
        with self.lock:
            if not self._one("SELECT 1 FROM friends WHERE a = ? AND b = ? AND state = 'pending'", (other, pid)):
                raise SocialError(404, "no_request", "沒有這個好友邀請")
            count = self._one("SELECT COUNT(*) FROM friends WHERE a = ? AND state = 'accepted'", (pid,))[0]
            if count >= FRIEND_MAX:
                raise SocialError(409, "friends_full", "好友已滿")
            self._accept(pid, other, time.time())
            self.db.commit()

    def remove_friend(self, pid: str, other: str) -> None:
        """刪好友，也用來拒絕或收回邀請。"""
        with self.lock:
            self.db.execute("DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)", (pid, other, other, pid))
            self.db.commit()

    # --- 公會 -----------------------------------------------------------------

    def create_guild(self, pid: str, name) -> None:
        name = clean_guild_name(name)
        with self.lock:
            if self._guild_of(pid):
                raise SocialError(409, "in_guild", "已經在公會裡")
            gid = "g-" + secrets.token_hex(6)
            while True:
                code = _code(6)
                if not self._one("SELECT 1 FROM guilds WHERE code = ?", (code,)):
                    break
            now = time.time()
            self.db.execute("INSERT INTO guilds (id, name, code, leader, created_at) VALUES (?, ?, ?, ?, ?)", (gid, name, code, pid, now))
            self.db.execute("INSERT INTO guild_members (player_id, guild_id, joined_at) VALUES (?, ?, ?)", (pid, gid, now))
            self.db.commit()

    def join_guild(self, pid: str, code: str) -> None:
        with self.lock:
            if self._guild_of(pid):
                raise SocialError(409, "in_guild", "已經在公會裡")
            row = self._one("SELECT id FROM guilds WHERE code = ?", (str(code or "").strip().upper(),))
            if not row:
                raise SocialError(404, "no_guild", "找不到這個公會碼")
            if len(self._members("guild_members", "guild_id", row[0])) >= int(balance.raid_config()["guild_max"]):
                raise SocialError(409, "guild_full", "公會已滿")
            self.db.execute("INSERT INTO guild_members (player_id, guild_id, joined_at) VALUES (?, ?, ?)", (pid, row[0], time.time()))
            self.db.commit()

    def leave_guild(self, pid: str) -> None:
        with self.lock:
            gid = self._guild_of(pid)
            if not gid:
                raise SocialError(409, "no_guild", "不在公會裡")
            self.db.execute("DELETE FROM guild_members WHERE player_id = ?", (pid,))
            self._fix_leader("guilds", "guild_members", "guild_id", gid, pid)
            self.db.commit()

    def _fix_leader(self, table: str, members_table: str, key: str, gid: str, left: str) -> None:
        rest = self._members(members_table, key, gid)
        if not rest:
            self.db.execute(f"DELETE FROM {table} WHERE id = ?", (gid,))
            return
        leader = self._one(f"SELECT leader FROM {table} WHERE id = ?", (gid,))[0]
        if leader == left:
            self.db.execute(f"UPDATE {table} SET leader = ? WHERE id = ?", (rest[0], gid))

    # --- 隊伍 -----------------------------------------------------------------

    def create_party(self, pid: str) -> None:
        with self.lock:
            if self._party_of(pid):
                raise SocialError(409, "in_party", "已經在隊伍裡")
            party_id = "t-" + secrets.token_hex(6)
            while True:
                code = _code(6)
                if not self._one("SELECT 1 FROM parties WHERE code = ?", (code,)):
                    break
            now = time.time()
            self.db.execute("INSERT INTO parties (id, code, leader, created_at) VALUES (?, ?, ?, ?)", (party_id, code, pid, now))
            self.db.execute("INSERT INTO party_members (player_id, party_id, joined_at) VALUES (?, ?, ?)", (pid, party_id, now))
            self.db.commit()

    def _join_party(self, pid: str, party_id: str) -> None:
        if self._party_of(pid):
            raise SocialError(409, "in_party", "已經在隊伍裡")
        if len(self._members("party_members", "party_id", party_id)) >= int(balance.raid_config()["party_max"]):
            raise SocialError(409, "party_full", "隊伍已滿")
        self.db.execute("INSERT INTO party_members (player_id, party_id, joined_at) VALUES (?, ?, ?)", (pid, party_id, time.time()))
        self.db.execute("DELETE FROM party_invites WHERE player_id = ? AND party_id = ?", (pid, party_id))

    def join_party(self, pid: str, code: str) -> None:
        with self.lock:
            row = self._one("SELECT id FROM parties WHERE code = ?", (str(code or "").strip().upper(),))
            if not row:
                raise SocialError(404, "no_party", "找不到這個隊伍碼")
            self._join_party(pid, row[0])
            self.db.commit()

    def invite_party(self, pid: str, other: str) -> None:
        with self.lock:
            party_id = self._party_of(pid)
            if not party_id:
                raise SocialError(409, "no_party", "還沒有隊伍")
            gid = self._guild_of(pid)
            if not (self._is_friend(pid, other) or (gid and self._guild_of(other) == gid)):
                raise SocialError(403, "not_friend", "只能邀請好友或公會成員")
            self.db.execute("INSERT INTO party_invites (party_id, player_id, from_id, created_at) VALUES (?, ?, ?, ?) "
                            "ON CONFLICT (party_id, player_id) DO UPDATE SET from_id = excluded.from_id, created_at = excluded.created_at",
                            (party_id, other, pid, time.time()))
            self.db.commit()

    def accept_party(self, pid: str, party_id: str) -> None:
        with self.lock:
            if not self._one("SELECT 1 FROM party_invites WHERE party_id = ? AND player_id = ?", (party_id, pid)):
                raise SocialError(404, "no_invite", "沒有這個隊伍邀請")
            if not self._one("SELECT 1 FROM parties WHERE id = ?", (party_id,)):
                self.db.execute("DELETE FROM party_invites WHERE party_id = ?", (party_id,))
                self.db.commit()
                raise SocialError(404, "no_party", "隊伍已經解散")
            self._join_party(pid, party_id)
            self.db.commit()

    def leave_party(self, pid: str) -> None:
        with self.lock:
            party_id = self._party_of(pid)
            if not party_id:
                raise SocialError(409, "no_party", "不在隊伍裡")
            self.db.execute("DELETE FROM party_members WHERE player_id = ?", (pid,))
            self._fix_leader("parties", "party_members", "party_id", party_id, pid)
            if not self._one("SELECT 1 FROM parties WHERE id = ?", (party_id,)):
                self.db.execute("DELETE FROM party_invites WHERE party_id = ?", (party_id,))
            self.db.commit()

    # --- 討伐 -----------------------------------------------------------------

    def _group(self, pid: str, group: str) -> tuple[str, list]:
        if group == "party":
            gid = self._party_of(pid)
            members = self._members("party_members", "party_id", gid) if gid else []
        elif group == "guild":
            gid = self._guild_of(pid)
            members = self._members("guild_members", "guild_id", gid) if gid else []
        else:
            raise SocialError(400, "bad_group", "只能是 party 或 guild")
        if not gid:
            raise SocialError(409, "no_" + group, "還沒有隊伍或公會")
        return gid, members

    def _expire(self, now: float) -> None:
        self.db.execute("UPDATE raids SET state = 'expired', ended_at = deadline WHERE state = 'active' AND deadline <= ?", (now,))

    def _active_raid(self, group_type: str, gid: str):
        return self._one("SELECT id FROM raids WHERE group_type = ? AND group_id = ? AND state = 'active'", (group_type, gid))

    def start_raid(self, pid: str, group: str, now: float) -> str:
        c = balance.raid_config()
        with self.lock:
            self._expire(now)
            gid, members = self._group(pid, group)
            if len(members) < int(c["min_members"]):
                raise SocialError(409, "need_members", "人數不夠")
            if int(self._profile(pid).get("progress", {}).get("normal", 0)) < int(c["unlock_stage"]):
                raise SocialError(409, "raid_locked", "普通難度要先過第 %d 關" % int(c["unlock_stage"]))
            if self._active_raid(group, gid):
                raise SocialError(409, "raid_active", "已經有一場討伐在進行")
            levels = [int(self._profile(m).get("progress", {}).get("normal", 0)) for m in members]
            level = max(int(c["unlock_stage"]), int(round(sum(levels) / len(levels))))
            hp = balance.raid_hp(level, len(members))
            rid = "r-" + secrets.token_hex(8)
            self.db.execute(
                "INSERT INTO raids (id, group_type, group_id, seed, level, members, hp_max, hp_left, created_at, deadline, state) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'active')",
                (rid, group, gid, rid, level, len(members), hp, hp, now, now + float(c["duration_hours"]) * 3600.0),
            )
            self.db.commit()
            return rid

    def _raid_row(self, rid: str) -> dict:
        row = self._one("SELECT id, group_type, group_id, seed, level, members, hp_max, hp_left, created_at, deadline, state FROM raids WHERE id = ?", (rid,))
        if not row:
            raise SocialError(404, "no_raid", "沒有這場討伐")
        keys = ["id", "group_type", "group_id", "seed", "level", "members", "hp_max", "hp_left", "created_at", "deadline", "state"]
        return dict(zip(keys, row))

    def _phase(self, raid: dict) -> int:
        ratio = float(balance.raid_config()["phase2_ratio"])
        return 2 if raid["hp_left"] <= raid["hp_max"] * ratio else 1

    def attempts_today(self, pid: str, now: float) -> int:
        row = self._one("SELECT attempts FROM raid_daily WHERE player_id = ? AND day = ?", (pid, day_of(now)))
        return int(row[0]) if row else 0

    def begin_attempt(self, pid: str, rid: str, weapon: str, use_gems: bool, now: float, spend_gems) -> dict:
        """開一場討伐。spend_gems(n) 由 app 提供：從存檔扣寶石，不夠就丟錯。"""
        c = balance.raid_config()
        with self.lock:
            self._expire(now)
            raid = self._raid_row(rid)
            if raid["state"] != "active":
                raise SocialError(409, "raid_over", "這場討伐已經結束")
            gid, _members = self._group(pid, raid["group_type"])
            if gid != raid["group_id"]:
                raise SocialError(403, "not_member", "不是這個隊伍或公會的成員")
            used = self.attempts_today(pid, now)
            free = int(c["attempts_per_day"])
            if used >= free + int(c["extra_attempts_max"]):
                raise SocialError(409, "no_attempts", "今天的次數用完了")
            if used >= free:
                if not use_gems:
                    raise SocialError(409, "need_gems_attempt", "今天的免費次數用完了，可以用寶石再打")
                spend_gems(int(c["extra_attempt_gems"]))
            self.db.execute(
                "INSERT INTO raid_daily (player_id, day, attempts) VALUES (?, ?, 1) "
                "ON CONFLICT(player_id, day) DO UPDATE SET attempts = raid_daily.attempts + 1", (pid, day_of(now)))
            sid = "rb-" + secrets.token_hex(12)
            phase = self._phase(raid)
            self.db.execute("INSERT INTO raid_sessions (id, raid_id, player_id, weapon, phase, started_at) VALUES (?, ?, ?, ?, ?, ?)",
                            (sid, rid, pid, weapon, phase, now))
            self.db.execute(
                "INSERT INTO raid_damage (raid_id, player_id, damage, attempts) VALUES (?, ?, 0, 1) "
                "ON CONFLICT(raid_id, player_id) DO UPDATE SET attempts = raid_damage.attempts + 1", (rid, pid))
            self.db.commit()
            info = balance.raid_info(raid["seed"], raid["level"], phase)
            return {"battle_id": sid, "raid": info}

    def finish_attempt(self, pid: str, sid: str, damage: int, duration: float, now: float, power: float,
                       trust_client_time: bool = False) -> dict:
        with self.lock:
            row = self._one("SELECT raid_id, started_at, used FROM raid_sessions WHERE id = ? AND player_id = ?", (sid, pid))
            if row is None or row[2]:
                raise SocialError(409, "bad_battle", "沒有這場戰鬥，或已經回報過")
            self.db.execute("UPDATE raid_sessions SET used = 1 WHERE id = ?", (sid,))
            rid, started = row[0], float(row[1])
            raid = self._raid_row(rid)
            elapsed = min(now - started, max(0.0, float(duration)))
            if trust_client_time:
                # 只有測試用旗標 --trust-client-time 會走這裡：自動測試用固定影格跑，真實時間比遊戲時間短很多
                elapsed = max(0.0, float(duration))
            cap = balance.raid_damage_cap(raid["level"], power, elapsed)
            accepted = max(0, min(int(damage), cap))
            killed = False
            if raid["state"] == "active" and now <= raid["deadline"]:
                left = max(0, raid["hp_left"] - accepted)
                if left == 0:
                    killed = True
                    self.db.execute("UPDATE raids SET hp_left = 0, state = 'killed', ended_at = ? WHERE id = ?", (now, rid))
                else:
                    self.db.execute("UPDATE raids SET hp_left = ? WHERE id = ?", (left, rid))
            else:
                accepted = 0  # 討伐已經結束（被隊友打倒或期限到），這場不再算傷害
            self.db.execute("UPDATE raid_damage SET damage = damage + ? WHERE raid_id = ? AND player_id = ?", (accepted, rid, pid))
            self.db.commit()
            c = balance.raid_config()
            left_today = max(0, int(c["attempts_per_day"]) - self.attempts_today(pid, now))
            return {"accepted": accepted, "claimed": int(damage), "cap": cap, "killed": killed,
                    "raid": self._raid_view(rid, pid, now), "attempts_left": left_today}

    def claim(self, pid: str, rid: str, now: float) -> dict:
        """領獎：打倒或期限到之後，有出過手、還沒領過的人。回傳獎勵（app 加進存檔）。"""
        with self.lock:
            self._expire(now)
            raid = self._raid_row(rid)
            if raid["state"] == "active":
                raise SocialError(409, "raid_running", "討伐還在進行")
            mine = self._one("SELECT damage FROM raid_damage WHERE raid_id = ? AND player_id = ?", (rid, pid))
            if not mine:
                raise SocialError(403, "not_participant", "沒有參加這場討伐")
            if self._one("SELECT 1 FROM raid_claims WHERE raid_id = ? AND player_id = ?", (rid, pid)):
                raise SocialError(409, "already_claimed", "已經領過了")
            top = self._one("SELECT MAX(damage) FROM raid_damage WHERE raid_id = ?", (rid,))[0]
            outcome = "kill" if raid["state"] == "killed" else "expire"
            progress = 1.0 - raid["hp_left"] / max(1, raid["hp_max"])
            reward = balance.raid_rewards(raid["level"], outcome, int(mine[0]) >= int(top) and int(mine[0]) > 0, progress)
            reward["outcome"] = outcome
            self.db.execute("INSERT INTO raid_claims (raid_id, player_id, claimed_at) VALUES (?, ?, ?)", (rid, pid, now))
            self.db.commit()
            return reward

    def _raid_view(self, rid: str, pid: str, now: float) -> dict:
        raid = self._raid_row(rid)
        rows = self._all("SELECT player_id, damage, attempts FROM raid_damage WHERE raid_id = ? ORDER BY damage DESC", (rid,))
        board = [{"nickname": self._profile(r[0]).get("nickname", ""), "damage": int(r[1]), "attempts": int(r[2]), "me": r[0] == pid} for r in rows[:10]]
        mine = next((int(r[1]) for r in rows if r[0] == pid), 0)
        joined = any(r[0] == pid for r in rows)
        claimed = bool(self._one("SELECT 1 FROM raid_claims WHERE raid_id = ? AND player_id = ?", (rid, pid)))
        info = balance.raid_info(raid["seed"], raid["level"], self._phase(raid))
        return {"raid_id": rid, "group": raid["group_type"], "level": raid["level"], "members": raid["members"],
                "hp_max": raid["hp_max"], "hp_left": raid["hp_left"], "state": raid["state"], "phase": self._phase(raid),
                "deadline": raid["deadline"], "seconds_left": max(0, int(raid["deadline"] - now)),
                "layout": info["layout"], "mechanics": info["mechanics"], "my_damage": mine,
                "claimable": raid["state"] != "active" and joined and not claimed, "board": board}

    # --- 全部社交資料 ---------------------------------------------------------

    def overview(self, pid: str, now: float) -> dict:
        c = balance.raid_config()
        with self.lock:
            self._expire(now)
            self.db.commit()
            friends = [self._card(r[0]) for r in self._all("SELECT b FROM friends WHERE a = ? AND state = 'accepted' ORDER BY created_at", (pid,))]
            req_in = [self._card(r[0]) for r in self._all("SELECT a FROM friends WHERE b = ? AND state = 'pending'", (pid,))]
            req_out = [self._card(r[0]) for r in self._all("SELECT b FROM friends WHERE a = ? AND state = 'pending'", (pid,))]
            guild = None
            gid = self._guild_of(pid)
            if gid:
                g = self._one("SELECT name, code, leader FROM guilds WHERE id = ?", (gid,))
                guild = {"id": gid, "name": g[0], "code": g[1], "leader": g[2],
                         "members": [self._card(m) for m in self._members("guild_members", "guild_id", gid)], "max": int(c["guild_max"])}
            party = None
            party_id = self._party_of(pid)
            if party_id:
                t = self._one("SELECT code, leader FROM parties WHERE id = ?", (party_id,))
                party = {"id": party_id, "code": t[0], "leader": t[1],
                         "members": [self._card(m) for m in self._members("party_members", "party_id", party_id)], "max": int(c["party_max"])}
            invites = [{"party_id": r[0], "from": self._card(r[1])} for r in
                       self._all("SELECT party_id, from_id FROM party_invites WHERE player_id = ?", (pid,))]
            raid_ids = []
            for group, gid2 in (("party", party_id), ("guild", gid)):
                if gid2:
                    row = self._active_raid(group, gid2)
                    if row:
                        raid_ids.append(row[0])
            for r in self._all("SELECT d.raid_id FROM raid_damage d JOIN raids r ON r.id = d.raid_id "
                               "WHERE d.player_id = ? AND r.state != 'active' AND d.raid_id NOT IN "
                               "(SELECT raid_id FROM raid_claims WHERE player_id = ?)", (pid, pid)):
                if r[0] not in raid_ids:
                    raid_ids.append(r[0])
            used = self.attempts_today(pid, now)
            return {
                "me": self._card(pid), "friends": friends, "requests_in": req_in, "requests_out": req_out,
                "guild": guild, "party": party, "party_invites": invites,
                "raids": [self._raid_view(r, pid, now) for r in raid_ids],
                "attempts": {"used": used, "free": int(c["attempts_per_day"]), "extra_max": int(c["extra_attempts_max"]),
                             "extra_gems": int(c["extra_attempt_gems"])},
            }
