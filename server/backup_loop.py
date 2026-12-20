"""定時備份資料庫（docker-compose 的 backup 服務用）：每隔 N 小時做一次線上備份，只留最近 K 份。

    python3 server/backup_loop.py --db /data/earth_defense.db --dest /backups --keep 14 --every-hours 24 [--once]
"""
from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import admin  # noqa: E402


def run_once(db: str, dest: str, keep: int) -> Path:
    ext = "dump" if admin.dbmod.is_postgres_url(db) else "db"  # PostgreSQL 的備份用 pg_restore 還原
    out = Path(dest) / time.strftime(f"earth_defense-%Y%m%d-%H%M%S.{ext}", time.gmtime())
    admin.backup(db, str(out))
    files = sorted(Path(dest).glob(f"earth_defense-*.{ext}"))
    for old in files[:-keep] if keep > 0 else []:
        old.unlink()
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", required=True)
    ap.add_argument("--dest", required=True)
    ap.add_argument("--keep", type=int, default=14)
    ap.add_argument("--every-hours", type=float, default=24)
    ap.add_argument("--once", action="store_true")
    args = ap.parse_args()
    while True:
        if admin.dbmod.is_postgres_url(args.db) or Path(args.db).exists():
            print("備份完成：", run_once(args.db, args.dest, args.keep), flush=True)
        else:
            print("資料庫還不存在，下次再備份", flush=True)
        if args.once:
            return
        time.sleep(args.every_hours * 3600)


if __name__ == "__main__":
    main()
