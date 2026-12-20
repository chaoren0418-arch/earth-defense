"""信箱、排行榜、刪除帳號（伺服器端）。

信箱
    系統信（例如新玩家的歡迎信）用翻譯 key 存標題和內容，遊戲端顯示時才翻譯；
    營運寄的信（server/admin.py）存文字。獎勵只能是金幣、寶石、背包道具，領取時由伺服器加進存檔。
    player_id 是 "*" 的信是全服信：所有玩家都看得到，各自記錄已讀、已領。
排行榜
    普通／困難／地獄三個難度的最高關，各自排名；同一關先到的人排前面。範圍可以是全服、好友、公會。
    公會榜用公會打倒討伐巨獸的次數排名。名次資料在 ranks 表，存檔有變動時由 app.Store 更新。
刪除帳號
    清掉存檔、登入、Google 綁定、好友、公會與隊伍成員、討伐紀錄、信件。
    隊長或會長離開時沿用 social 的規則交棒；公會只剩自己時整個公會刪掉。
"""
from __future__ import annotations

import json
import time

import balance

SCHEMA = """
CREATE TABLE IF NOT EXISTS mail (
    id INTEGER PRIMARY KEY AUTOINCREMENT, player_id TEXT NOT NULL, kind TEXT NOT NULL,
    title TEXT NOT NULL DEFAULT '', body TEXT NOT NULL DEFAULT '',
    title_key TEXT NOT NULL DEFAULT '', body_key TEXT NOT NULL DEFAULT '', params TEXT NOT NULL DEFAULT '{}',
    rewards TEXT NOT NULL DEFAULT '{}', created_at REAL NOT NULL, expires_at REAL NOT NULL);
CREATE INDEX IF NOT EXISTS mail_player ON mail (player_id);
CREATE TABLE IF NOT EXISTS mail_state (
    mail_id INTEGER NOT NULL, player_id TEXT NOT NULL, read INTEGER NOT NULL DEFAULT 0,
    claimed INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (mail_id, player_id));
"""

BOARDS = ("normal", "hard", "hell", "guild")
SCOPES = ("global", "friends", "guild")
TOP_N = 50
MAIL_DAYS = 30
WELCOME_REWARDS = {"gems": 30, "items": {"chest_common": 1}}
# 營運寄信時的上限，避免打錯數字
MAX_MAIL_GOLD = 10_000_000
MAX_MAIL_GEMS = 5000
MAX_MAIL_ITEMS = 20


class CommunityError(Exception):
    def __init__(self, status: int, code: str, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def clean_rewards(r) -> dict:
    """只留下合法的獎勵欄位，數字限制在合理範圍。"""
    r = r if isinstance(r, dict) else {}
    items = {}
    for k, n in dict(r.get("items", {}) or {}).items():
        if balance.item_info(str(k)) and 0 < int(n) <= MAX_MAIL_ITEMS:
            items[str(k)] = int(n)
    return {
        "gold": max(0, min(int(r.get("gold", 0) or 0), MAX_MAIL_GOLD)),
        "gems": max(0, min(int(r.get("gems", 0) or 0), MAX_MAIL_GEMS)),
        "items": items,
    }


class Community:
    def __init__(self, store, social):
        self.store = store
        self.social = social
        self.db = store._db
        self.lock = store.group_lock  # SQLite：和存檔同一把鎖；PostgreSQL：所有伺服器行程共用的群組鎖
        with self.lock:
            self.db.executescript(SCHEMA)
            self.db.commit()

    # --- 信箱 -----------------------------------------------------------------

    def send(self, player_id: str, kind: str, *, title: str = "", body: str = "", title_key: str = "", body_key: str = "",
             params: dict | None = None, rewards: dict | None = None, now: float | None = None, days: float = MAIL_DAYS) -> int:
        now = time.time() if now is None else now
        with self.lock:
            cur = self.db.execute(
                "INSERT INTO mail (player_id, kind, title, body, title_key, body_key, params, rewards, created_at, expires_at) "
                "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id",
                (player_id, kind, title, body, title_key, body_key, json.dumps(params or {}, ensure_ascii=False),
                 json.dumps(clean_rewards(rewards), ensure_ascii=False), now, now + days * 86400))
            new_id = int(cur.fetchone()[0])
            self.db.commit()
            return new_id

    def _ensure_welcome(self, pid: str, now: float) -> None:
        if not self.db.execute("SELECT 1 FROM mail WHERE player_id = ? AND kind = 'welcome'", (pid,)).fetchone():
            self.send(pid, "welcome", title_key="mail.welcome.title", body_key="mail.welcome.body", rewards=WELCOME_REWARDS, now=now)

    def _visible(self, pid: str, now: float) -> list:
        rows = self.db.execute(
            "SELECT m.id, m.kind, m.title, m.body, m.title_key, m.body_key, m.params, m.rewards, m.created_at, m.expires_at, "
            "COALESCE(s.read, 0), COALESCE(s.claimed, 0), COALESCE(s.deleted, 0) "
            "FROM mail m LEFT JOIN mail_state s ON s.mail_id = m.id AND s.player_id = ? "
            "WHERE (m.player_id = ? OR m.player_id = '*') AND m.expires_at > ? ORDER BY m.created_at DESC, m.id DESC LIMIT 100",
            (pid, pid, now)).fetchall()
        out = []
        for r in rows:
            if r[12]:
                continue
            rewards = json.loads(r[7])
            has_reward = bool(rewards.get("gold") or rewards.get("gems") or rewards.get("items"))
            out.append({"id": r[0], "kind": r[1], "title": r[2], "body": r[3], "title_key": r[4], "body_key": r[5],
                        "params": json.loads(r[6]), "rewards": rewards, "has_reward": has_reward,
                        "created_at": r[8], "expires_at": r[9], "read": bool(r[10]), "claimed": bool(r[11])})
        return out

    def mailbox(self, pid: str, now: float) -> dict:
        with self.lock:
            self._ensure_welcome(pid, now)
            mails = self._visible(pid, now)
        unread = sum(1 for m in mails if not m["read"] or (m["has_reward"] and not m["claimed"]))
        return {"mails": mails, "unread": unread}

    def _state(self, mail_id: int, pid: str, **fields) -> None:
        self.db.execute("INSERT INTO mail_state (mail_id, player_id) VALUES (?, ?) ON CONFLICT DO NOTHING", (mail_id, pid))
        for k, v in fields.items():
            self.db.execute(f"UPDATE mail_state SET {k} = ? WHERE mail_id = ? AND player_id = ?", (v, mail_id, pid))

    def read(self, pid: str, mail_id: int, now: float) -> None:
        with self.lock:
            if not any(m["id"] == mail_id for m in self._visible(pid, now)):
                raise CommunityError(404, "no_mail", "沒有這封信")
            self._state(mail_id, pid, read=1)
            self.db.commit()

    def claim(self, pid: str, mail_ids: list, now: float, grant) -> dict:
        """領信裡的獎勵；mail_ids 空的代表全部領。grant(total) 把獎勵加進存檔（在同一把鎖裡）。"""
        with self.lock:
            mails = {m["id"]: m for m in self._visible(pid, now)}
            ids = list(mails) if not mail_ids else [int(i) for i in mail_ids]
            total = {"gold": 0, "gems": 0, "items": {}}
            got = []
            for i in ids:
                m = mails.get(i)
                if m is None:
                    if mail_ids:
                        raise CommunityError(404, "no_mail", "沒有這封信")
                    continue
                if not m["has_reward"] or m["claimed"]:
                    if mail_ids and len(mail_ids) == 1:
                        raise CommunityError(409, "already_claimed", "已經領過了")
                    continue
                r = m["rewards"]
                total["gold"] += int(r.get("gold", 0))
                total["gems"] += int(r.get("gems", 0))
                for k, n in r.get("items", {}).items():
                    total["items"][k] = total["items"].get(k, 0) + int(n)
                got.append(i)
            if not got:
                raise CommunityError(409, "nothing_to_claim", "沒有可以領的獎勵")
            grant(total)
            for i in got:
                self._state(i, pid, read=1, claimed=1)
            self.db.commit()
            return {"reward": total, "claimed": got}

    def delete_mail(self, pid: str, mail_id: int, now: float) -> None:
        with self.lock:
            m = next((x for x in self._visible(pid, now) if x["id"] == mail_id), None)
            if m is None:
                raise CommunityError(404, "no_mail", "沒有這封信")
            if m["has_reward"] and not m["claimed"]:
                raise CommunityError(409, "claim_first", "先領獎勵再刪除")
            self._state(mail_id, pid, read=1, deleted=1)
            self.db.commit()

    # --- 排行榜 ---------------------------------------------------------------

    def _scope_ids(self, pid: str, scope: str) -> list | None:
        if scope == "global":
            return None
        if scope == "friends":
            ids = [r[0] for r in self.db.execute("SELECT b FROM friends WHERE a = ? AND state = 'accepted'", (pid,)).fetchall()]
            return ids + [pid]
        if scope == "guild":
            row = self.db.execute("SELECT guild_id FROM guild_members WHERE player_id = ?", (pid,)).fetchone()
            if not row:
                return [pid]
            return [r[0] for r in self.db.execute("SELECT player_id FROM guild_members WHERE guild_id = ?", (row[0],)).fetchall()]
        raise CommunityError(400, "bad_scope", "沒有這種範圍")

    def ranking(self, pid: str, board: str, scope: str) -> dict:
        if board not in BOARDS:
            raise CommunityError(400, "bad_board", "沒有這個排行榜")
        with self.lock:
            if board == "guild":
                return self._guild_ranking(pid)
            ids = self._scope_ids(pid, scope)
            col, at = board, board + "_at"
            where, args = f"WHERE {col} > 0", []
            if ids is not None:
                where += " AND player_id IN (%s)" % ",".join("?" * len(ids))
                args = list(ids)
            rows = self.db.execute(
                f"SELECT player_id, nickname, {col}, {at} FROM ranks {where} ORDER BY {col} DESC, {at} ASC, player_id ASC LIMIT {TOP_N}",
                args).fetchall()
            top = [{"rank": i + 1, "player_id": r[0], "nickname": r[1], "value": int(r[2]), "me": r[0] == pid} for i, r in enumerate(rows)]
            mine = self.db.execute(f"SELECT {col}, {at}, nickname FROM ranks WHERE player_id = ?", (pid,)).fetchone()
            me = None
            if mine and int(mine[0]) > 0:
                ahead = self.db.execute(
                    f"SELECT COUNT(*) FROM ranks {where} AND ({col} > ? OR ({col} = ? AND ({at} < ? OR ({at} = ? AND player_id < ?))))",
                    args + [mine[0], mine[0], mine[1], mine[1], pid]).fetchone()[0]
                me = {"rank": int(ahead) + 1, "player_id": pid, "nickname": mine[2], "value": int(mine[0]), "me": True}
            total = self.db.execute(f"SELECT COUNT(*) FROM ranks {where}", args).fetchone()[0]
            return {"board": board, "scope": scope, "top": top, "me": me, "total": int(total)}

    def _guild_ranking(self, pid: str) -> dict:
        rows = self.db.execute(
            "SELECT g.id, g.name, COUNT(r.id) AS kills, (SELECT COUNT(*) FROM guild_members m WHERE m.guild_id = g.id) AS members "
            "FROM guilds g LEFT JOIN raids r ON r.group_type = 'guild' AND r.group_id = g.id AND r.state = 'killed' "
            "GROUP BY g.id ORDER BY kills DESC, members DESC, g.created_at ASC").fetchall()
        mine = self.db.execute("SELECT guild_id FROM guild_members WHERE player_id = ?", (pid,)).fetchone()
        top, me = [], None
        for i, r in enumerate(rows):
            entry = {"rank": i + 1, "guild_id": r[0], "nickname": r[1], "value": int(r[2]), "members": int(r[3]),
                     "me": bool(mine and mine[0] == r[0])}
            if i < TOP_N:
                top.append(entry)
            if entry["me"]:
                me = entry
        return {"board": "guild", "scope": "global", "top": top, "me": me, "total": len(rows)}

    # --- 刪除帳號 -------------------------------------------------------------

    def export_player(self, pid: str) -> dict:
        """玩家自己的所有資料（給「下載我的資料」用）。不含登入憑證和 Google 帳號本身，只標示有沒有綁定。"""
        with self.lock:
            db = self.db
            row = db.execute("SELECT profile, created_at, updated_at FROM players WHERE id = ?", (pid,)).fetchone()
            friends = [{"player_id": r[0], "state": r[1], "since": r[2]} for r in
                       db.execute("SELECT b, state, created_at FROM friends WHERE a = ? ORDER BY created_at", (pid,)).fetchall()]
            guild = db.execute("SELECT g.id, g.name, gm.joined_at FROM guild_members gm JOIN guilds g ON g.id = gm.guild_id "
                               "WHERE gm.player_id = ?", (pid,)).fetchone()
            battles = [{"stage": r[0], "cleared": bool(r[1]), "duration_sec": r[2], "reward": r[3], "at": r[4]} for r in
                       db.execute("SELECT stage, cleared, duration_sec, reward, created_at FROM battles WHERE player_id = ? "
                                  "ORDER BY created_at", (pid,)).fetchall()]
            mails = [{"id": r[0], "kind": r[1], "title": r[2], "body": r[3], "created_at": r[4]} for r in
                     db.execute("SELECT id, kind, title, body, created_at FROM mail WHERE player_id = ? ORDER BY created_at",
                                (pid,)).fetchall()]
            raids = [{"raid_id": r[0], "damage": r[1], "attempts": r[2]} for r in
                     db.execute("SELECT raid_id, damage, attempts FROM raid_damage WHERE player_id = ?", (pid,)).fetchall()]
            google = db.execute("SELECT linked_at FROM google_links WHERE player_id = ?", (pid,)).fetchone()
            code = db.execute("SELECT code FROM codes WHERE player_id = ?", (pid,)).fetchone()
        return {
            "player_id": pid,
            "created_at": row[1] if row else None,
            "updated_at": row[2] if row else None,
            "profile": json.loads(row[0]) if row else {},
            "friend_code": code[0] if code else "",
            "google_linked_at": google[0] if google else None,
            "friends": friends,
            "guild": {"id": guild[0], "name": guild[1], "joined_at": guild[2]} if guild else None,
            "mail": mails,
            "raids": raids,
            "battles": battles,
        }

    def delete_player(self, pid: str) -> None:
        with self.lock:
            for leave in (self.social.leave_guild, self.social.leave_party):
                try:
                    leave(pid)
                except Exception:  # noqa: BLE001 - 沒在公會或隊伍裡就略過
                    pass
            for sql in (
                "DELETE FROM friends WHERE a = ? OR b = ?",
                "DELETE FROM party_invites WHERE player_id = ? OR from_id = ?",
            ):
                self.db.execute(sql, (pid, pid))
            for table in ("codes", "raid_damage", "raid_sessions", "raid_daily", "raid_claims", "mail_state",
                          "tokens", "battle_sessions", "google_links", "battles", "ranks"):
                self.db.execute(f"DELETE FROM {table} WHERE player_id = ?", (pid,))
            self.db.execute("DELETE FROM mail WHERE player_id = ?", (pid,))
            self.db.execute("DELETE FROM players WHERE id = ?", (pid,))
            self.db.commit()
