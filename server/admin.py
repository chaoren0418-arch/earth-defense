"""營運管理工具（在伺服器那台機器上執行，直接讀寫資料庫；伺服器開著也可以用）。

    python3 server/admin.py --db server/data/earth_defense.db stats
    python3 server/admin.py --db ... player <玩家 ID｜好友碼｜暱稱>
    python3 server/admin.py --db ... mail --to <玩家 ID｜*> --title 標題 --body 內容 [--gems 50] [--gold 1000] [--item chest_rare=1] [--days 30]
    python3 server/admin.py --db ... ban <玩家 ID> --reason "外掛"
    python3 server/admin.py --db ... unban <玩家 ID>
    python3 server/admin.py --db ... cleanup          清掉過期的登入、用過或超過一天的開戰憑證、過期信件、90 天前的戰鬥紀錄
    python3 server/admin.py --db ... backup <目的檔>   線上備份（不用停伺服器；PostgreSQL 用 pg_dump）

    python3 server/admin.py --db <SQLite 檔> migrate --to postgresql://...   整個資料庫從 SQLite 搬到 PostgreSQL（先停伺服器）

--db 可以是 SQLite 檔案或 postgresql://...（也可以設環境變數 EARTH_DEFENSE_DB）。

--to "*" 是全服信。寄信前會先印出內容，要加 --yes 才真的寄出（避免手誤）。
"""
from __future__ import annotations

import argparse
import json
import os
import sqlite3
import subprocess
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import app  # noqa: E402
import db as dbmod  # noqa: E402
import community  # noqa: E402
import social  # noqa: E402


def open_all(db: str):
    store = app.Store(db)
    soc = social.Social(store)
    return store, soc, community.Community(store, soc)


def find_player(store, key: str) -> str | None:
    db = store._db
    if db.execute("SELECT 1 FROM players WHERE id = ?", (key,)).fetchone():
        return key
    row = db.execute("SELECT player_id FROM codes WHERE code = ?", (key.upper(),)).fetchone()
    if row:
        return row[0]
    rows = db.execute("SELECT player_id FROM ranks WHERE nickname = ?", (key,)).fetchall()
    if len(rows) == 1:
        return rows[0][0]
    if len(rows) > 1:
        print(f"有 {len(rows)} 個玩家叫「{key}」，請改用玩家 ID：", ", ".join(r[0] for r in rows))
    return None


def cmd_stats(store, _soc, _comm, _args) -> None:
    db = store._db
    now = time.time()
    total = db.execute("SELECT COUNT(*) FROM players").fetchone()[0]
    d1 = db.execute("SELECT COUNT(*) FROM players WHERE updated_at > ?", (now - 86400,)).fetchone()[0]
    d7 = db.execute("SELECT COUNT(*) FROM players WHERE updated_at > ?", (now - 7 * 86400,)).fetchone()[0]
    battles = db.execute("SELECT COUNT(*), SUM(cleared) FROM battles WHERE created_at > ?", (now - 86400,)).fetchone()
    top = db.execute("SELECT MAX(normal), MAX(hard), MAX(hell) FROM ranks").fetchone()
    google = db.execute("SELECT COUNT(*) FROM google_links").fetchone()[0]
    guilds = db.execute("SELECT COUNT(*) FROM guilds").fetchone()[0]
    bans = db.execute("SELECT COUNT(*) FROM bans").fetchone()[0]
    print(f"玩家 {total}（24 小時內有動作 {d1}、7 天內 {d7}；綁 Google {google}；停權 {bans}）")
    print(f"24 小時內戰鬥 {battles[0]} 場、過關 {battles[1] or 0} 場；公會 {guilds} 個")
    print(f"最高進度：普通 {top[0] or 0}、困難 {top[1] or 0}、地獄 {top[2] or 0}")


def cmd_player(store, _soc, _comm, args) -> None:
    pid = find_player(store, args.key)
    if not pid:
        print("找不到這個玩家")
        return
    p = store.get_profile(pid)
    code = store._db.execute("SELECT code FROM codes WHERE player_id = ?", (pid,)).fetchone()
    print(f"玩家 {pid}　暱稱「{p.get('nickname', '')}」　好友碼 {code[0] if code else '-'}")
    print(f"進度 {p['progress']}　砲台 Lv{p.get('turret_level')}　金幣 {p.get('gold')}　寶石 {p.get('gems')}")
    owned = {w: v['level'] for w, v in p['weapons'].items() if v['level'] > 0}
    print(f"武器 {owned}　背包 {p.get('items', {})}")
    print(f"累計 {p.get('stats', {})}")
    print(f"Google 綁定：{'是' if p.get('linked', {}).get('google') else '否'}　停權：{'是' if store.is_banned(pid) else '否'}")
    rows = store._db.execute("SELECT stage, cleared, duration_sec, created_at FROM battles WHERE player_id = ? ORDER BY id DESC LIMIT 10", (pid,)).fetchall()
    for r in rows:
        print(f"  {time.strftime('%m-%d %H:%M', time.localtime(r[3]))}  第 {r[0]} 關  {'過關' if r[1] else '失敗'}  {r[2]:.0f} 秒")


def parse_items(pairs: list) -> dict:
    out = {}
    for pair in pairs or []:
        k, _, n = pair.partition("=")
        out[k] = int(n or 1)
    return out


def cmd_mail(store, _soc, comm, args) -> None:
    to = args.to
    if to != "*":
        pid = find_player(store, to)
        if not pid:
            print("找不到收件人")
            sys.exit(1)
        to = pid
    rewards = community.clean_rewards({"gold": args.gold, "gems": args.gems, "items": parse_items(args.item)})
    asked = parse_items(args.item)
    if set(asked) != set(rewards["items"]):
        print("注意：這些道具不存在或數量超過上限，已拿掉：", sorted(set(asked) - set(rewards["items"])))
    print(f"收件人：{'全服' if to == '*' else to}\n標題：{args.title}\n內容：{args.body}\n獎勵：{json.dumps(rewards, ensure_ascii=False)}\n{args.days} 天後到期")
    if not args.yes:
        print("（沒有寄出：確認無誤後加 --yes 再執行一次）")
        return
    mid = comm.send(to, "notice", title=args.title, body=args.body, rewards=rewards, days=args.days)
    print(f"已寄出，信件編號 {mid}")


def cmd_ban(store, _soc, _comm, args) -> None:
    pid = find_player(store, args.key)
    if not pid:
        print("找不到這個玩家")
        sys.exit(1)
    store.ban(pid, args.reason)
    print(f"已停權 {pid}（原因：{args.reason}），登入憑證已清除")


def cmd_unban(store, _soc, _comm, args) -> None:
    pid = find_player(store, args.key) or args.key
    store.unban(pid)
    print(f"已解除停權 {pid}")


def cmd_cleanup(store, _soc, _comm, _args) -> None:
    db = store._db
    now = time.time()
    with store._lock:
        t = db.execute("DELETE FROM tokens WHERE created_at < ?", (now - app.TOKEN_DAYS * 86400,)).rowcount
        b = db.execute("DELETE FROM battle_sessions WHERE used = 1 OR started_at < ?", (now - 86400,)).rowcount
        r = db.execute("DELETE FROM raid_sessions WHERE used = 1 OR started_at < ?", (now - 86400,)).rowcount
        m = db.execute("DELETE FROM mail WHERE expires_at < ?", (now - 7 * 86400,)).rowcount
        old = db.execute("DELETE FROM battles WHERE created_at < ?", (now - 90 * 86400,)).rowcount
        db.execute("DELETE FROM mail_state WHERE mail_id NOT IN (SELECT id FROM mail)")
        db.commit()
    print(f"清掉過期登入 {t} 筆、開戰憑證 {b} 筆、討伐憑證 {r} 筆、過期信件 {m} 封、90 天前的戰鬥紀錄 {old} 筆")


def backup(src_db: str, dest: str) -> None:
    """線上備份：伺服器開著也能安全複製一份完整的資料庫。
    SQLite：複製成另一個 .db 檔；PostgreSQL：用 pg_dump 存成一個壓縮的備份檔（用 pg_restore 還原）。"""
    Path(dest).parent.mkdir(parents=True, exist_ok=True)
    if dbmod.is_postgres_url(src_db):
        subprocess.run(["pg_dump", "--format=custom", "--no-owner", "--file", dest, src_db], check=True)
        return
    src = sqlite3.connect(src_db)
    dst = sqlite3.connect(dest)
    with dst:
        src.backup(dst)
    dst.close()
    src.close()


def cmd_backup(_store, _soc, _comm, args) -> None:
    backup(args.db, args.dest)
    size = os.path.getsize(args.dest)
    print(f"已備份到 {args.dest}（{size / 1024:.0f} KB）")


# 搬家時要搬的表格（全部）；有自動編號的表格搬完要把編號接上
AUTO_ID_TABLES = ("battles", "mail")


def migrate(src: str, dest: str) -> dict:
    """把整個 SQLite 資料庫搬到 PostgreSQL（目的地要是空的）。回傳每個表格搬了幾列。
    搬之前先停伺服器（或至少先備份），搬完用 --db postgresql://... 重新啟動。"""
    if dbmod.is_postgres_url(src) or not dbmod.is_postgres_url(dest):
        raise SystemExit("migrate 只支援 SQLite 檔案 → postgresql://...")
    if not Path(src).exists():
        raise SystemExit(f"找不到資料庫 {src}")
    old = sqlite3.connect(src)
    tables = [r[0] for r in old.execute("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name")]
    store, _soc, _comm = open_all(dest)  # 在目的地建好所有表格
    db = store._db
    for t in tables:
        if t != "meta" and db.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]:
            raise SystemExit(f"目的地的 {t} 已經有資料，請用空的資料庫")
    counts = {}
    for t in tables:
        if t == "meta":
            continue  # 版本資訊由 Store 自己寫
        cols = [r[1] for r in old.execute(f"PRAGMA table_info({t})")]
        rows = old.execute(f"SELECT {', '.join(cols)} FROM {t}").fetchall()
        sql = f"INSERT INTO {t} ({', '.join(cols)}) VALUES ({', '.join('?' for _ in cols)})"
        for row in rows:
            db.execute(sql, row)
        counts[t] = len(rows)
    for t in AUTO_ID_TABLES:
        if t in tables:
            db.execute(f"SELECT setval(pg_get_serial_sequence('{t}', 'id'), COALESCE((SELECT MAX(id) FROM {t}), 0) + 1, false)")
    db.commit()
    for t, n in counts.items():
        got = db.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
        if got != n:
            raise SystemExit(f"{t} 搬了 {n} 列，目的地卻有 {got} 列")
    store._db.close()
    old.close()
    return counts


def cmd_migrate(_store, _soc, _comm, args) -> None:
    counts = migrate(args.db, args.to)
    print(f"已搬到 {dbmod.redact(args.to)}：" + "、".join(f"{t} {n} 列" for t, n in counts.items() if n))


def main(argv=None) -> None:
    ap = argparse.ArgumentParser(description="地球保衛戰 營運管理工具")
    ap.add_argument("--db", default=os.environ.get("EARTH_DEFENSE_DB", str(app.DEFAULT_DB)))
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("stats")
    p = sub.add_parser("player")
    p.add_argument("key")
    m = sub.add_parser("mail")
    m.add_argument("--to", required=True)
    m.add_argument("--title", required=True)
    m.add_argument("--body", default="")
    m.add_argument("--gold", type=int, default=0)
    m.add_argument("--gems", type=int, default=0)
    m.add_argument("--item", action="append")
    m.add_argument("--days", type=float, default=community.MAIL_DAYS)
    m.add_argument("--yes", action="store_true")
    b = sub.add_parser("ban")
    b.add_argument("key")
    b.add_argument("--reason", required=True)
    u = sub.add_parser("unban")
    u.add_argument("key")
    sub.add_parser("cleanup")
    k = sub.add_parser("backup")
    k.add_argument("dest")
    g = sub.add_parser("migrate")
    g.add_argument("--to", required=True, help="postgresql://...（空的資料庫）")
    args = ap.parse_args(argv)
    if args.cmd != "backup" and not dbmod.is_postgres_url(args.db) and not Path(args.db).exists():
        print(f"找不到資料庫 {args.db}")
        sys.exit(1)
    store, soc, comm = open_all(args.db) if args.cmd not in ("backup", "migrate") else (None, None, None)
    try:
        {"stats": cmd_stats, "player": cmd_player, "mail": cmd_mail, "ban": cmd_ban, "unban": cmd_unban,
         "cleanup": cmd_cleanup, "backup": cmd_backup, "migrate": cmd_migrate}[args.cmd](store, soc, comm, args)
    finally:
        if store is not None:
            store._db.close()


if __name__ == "__main__":
    main()
