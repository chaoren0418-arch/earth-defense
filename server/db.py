"""資料庫連線：同一套程式可以接 SQLite（預設，單機一個檔案）或 PostgreSQL（正式上線、人多時）。

用法：
    db = connect("server/data/earth_defense.db")          # SQLite 檔案
    db = connect(":memory:")                              # SQLite 記憶體（測試）
    db = connect("postgresql://user:pass@host:5432/name") # PostgreSQL（需要 pip install "psycopg[binary]"）

程式其他地方一律寫「兩邊都通」的 SQL：
  - 參數用 ?（接 PostgreSQL 時自動換成 %s）
  - 「有就略過／有就更新」用 INSERT ... ON CONFLICT (...) DO NOTHING / DO UPDATE（兩邊都支援），
    不要用 SQLite 專用的 INSERT OR IGNORE / INSERT OR REPLACE
  - 要拿新增那一列的自動編號，用 INSERT ... RETURNING id
  - 建表時寫 SQLite 的型別（TEXT、INTEGER、REAL、INTEGER PRIMARY KEY AUTOINCREMENT），
    接 PostgreSQL 時 ddl() 會自動換成 TEXT、BIGINT、DOUBLE PRECISION、BIGSERIAL
PostgreSQL 版可以多條連線同時處理請求（連線池，預設 10 條，EARTH_DEFENSE_PG_POOL 調整），
每個請求是一個交易（SERIALIZABLE），撞到同時改同一筆資料時整個請求自動重做，所以可以開多個伺服器行程、多台主機共用一個資料庫。
伺服器測試可以整套改接 PostgreSQL 跑：設定 EARTH_DEFENSE_TEST_POSTGRES=postgresql://...，
測試裡用 ":memory:" 的地方會各自拿到一個全新的 PostgreSQL schema（見 tools/testing/run_server_tests_pg.sh）。
"""
from __future__ import annotations

import os
import queue
import re
import secrets
import sqlite3
import threading
from pathlib import Path

TEST_POSTGRES_ENV = "EARTH_DEFENSE_TEST_POSTGRES"


def is_postgres_url(spec: str) -> bool:
    return str(spec).startswith(("postgresql://", "postgres://"))


def redact(spec: str) -> str:
    """印到紀錄裡的資料庫位置：PostgreSQL 網址的密碼換成 ***。"""
    return re.sub(r"(://[^:/@]+):[^@]*@", r"\1:***@", str(spec))


def _pg_sql(sql: str) -> str:
    # % 是 psycopg 的參數符號，原本 SQL 裡的 % 要寫成 %%；? 換成 %s（本專案的 SQL 字串裡沒有用到字面上的 ?）
    return sql.replace("%", "%%").replace("?", "%s")


_DDL_RULES = [
    (re.compile(r"\bINTEGER PRIMARY KEY AUTOINCREMENT\b", re.I), "BIGSERIAL PRIMARY KEY"),
    (re.compile(r"\bREAL\b"), "DOUBLE PRECISION"),
    (re.compile(r"\bINTEGER\b"), "BIGINT"),
]


def ddl(script: str, dialect: str) -> str:
    if dialect != "postgres":
        return script
    for pat, rep in _DDL_RULES:
        script = pat.sub(rep, script)
    return script


class Database:
    """SQLite：一條連線、一把鎖（app.Store._lock），介面和 sqlite3.Connection 一樣用 execute(sql, args).fetchone()、commit()。"""

    dialect = "sqlite"
    is_postgres = False
    concurrent = False  # 同時只能一個請求寫入，所以伺服器用一把鎖排隊

    def __init__(self, conn, label: str):
        self.conn = conn
        self.label = label

    def execute(self, sql: str, args=()):
        return self.conn.execute(sql, args)

    def executescript(self, script: str) -> None:
        self.conn.executescript(script)

    def lock_row(self) -> str:
        return ""

    def commit(self) -> None:
        self.conn.commit()

    def rollback(self) -> None:
        self.conn.rollback()

    # 一個請求就是一段：SQLite 版沿用原本的做法（每個動作自己 commit），請求結束時把沒 commit 的丟掉
    def begin_request(self) -> None:
        pass

    def end_request(self, ok: bool) -> None:
        self.conn.rollback()

    def close(self) -> None:
        self.conn.close()


class _NoLock:
    """PostgreSQL 版不需要行程內的大鎖：資料庫自己處理同時寫入。"""

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False

    def acquire(self, *a, **k):
        return True

    def release(self):
        pass


class Retry(Exception):
    """這個請求撞到同時修改（或死結），整個請求要重做。"""


class PgDatabase:
    """PostgreSQL：連線池。請求進來時借一條連線，整個請求是一個交易：
      - 程式裡的 commit() 在請求中只是「存檔點」（SAVEPOINT）；請求出錯時退回最後一個存檔點再 commit，
        和 SQLite 版「commit 過的保留、後面的丟掉」一樣。
      - 同時改同一個玩家：update_profile 用 SELECT ... FOR UPDATE 鎖住那個玩家的那一列，後到的請求排隊。
      - 好友、公會、隊伍、討伐、信箱（會動到別人的資料）：進去前先拿「群組鎖」（pg_advisory_xact_lock），
        所有伺服器行程同一時間只有一個請求在改社交資料（社交請求比戰鬥少很多，不會變成瓶頸）。
      - 兩個請求同時新增同一筆（例如同一台裝置同時第一次登入），撞到唯一鍵或死結時整個請求重做（app.Handler）。
    請求以外（啟動建表、營運工具、測試直接呼叫）用一條自己的連線，每次 commit 就真的寫入。
    """

    dialect = "postgres"
    is_postgres = True
    concurrent = True

    def __init__(self, url: str, schema: str | None, pool_size: int):
        import psycopg

        self._psycopg = psycopg
        self.url, self.schema = url, schema
        self.label = "postgres" + (f" schema={schema}" if schema else "")
        self._local = threading.local()
        self._default = self._new_conn(serializable=False)
        if schema:
            self._default.execute(f'CREATE SCHEMA IF NOT EXISTS "{schema}"')
            self._default.execute(f'SET search_path TO "{schema}"')
            self._default.commit()
        self._pool: queue.LifoQueue = queue.LifoQueue()
        self._pool_size = max(1, pool_size)
        self._made = 0
        self._made_lock = threading.Lock()

    def _new_conn(self, serializable: bool):  # serializable：請求用的連線（目前用 READ COMMITTED＋列鎖／群組鎖，見類別說明）
        psycopg = self._psycopg
        conn = psycopg.connect(self.url, autocommit=False)
        if serializable:
            conn.isolation_level = psycopg.IsolationLevel.READ_COMMITTED
        # 和 SQLite 的 synchronous=NORMAL 同一個取捨：commit 不等硬碟同步（快很多）；資料庫程式或主機當掉時
        # 可能少掉最後零點幾秒的寫入，但資料不會壞。要每筆都等硬碟，設 EARTH_DEFENSE_PG_SYNC=1。
        if os.environ.get("EARTH_DEFENSE_PG_SYNC", "") != "1":
            conn.execute("SET synchronous_commit TO off")
        if self.schema:
            conn.execute(f'SET search_path TO "{self.schema}"')
        conn.commit()
        return conn

    # --- 連線池 -----------------------------------------------------------------

    def _acquire(self):
        try:
            return self._pool.get_nowait()
        except queue.Empty:
            pass
        with self._made_lock:
            if self._made < self._pool_size:
                self._made += 1
                return self._new_conn(serializable=True)
        return self._pool.get()  # 連線都在用：排隊等一條

    def _release(self, conn) -> None:
        if conn.closed or conn.broken:
            with self._made_lock:
                self._made -= 1
            return
        self._pool.put(conn)

    def _conn(self):
        return getattr(self._local, "conn", None) or self._default

    def begin_request(self) -> None:
        self._local.conn = self._acquire()
        self._local.saved = False

    def end_request(self, ok: bool) -> None:
        """ok：請求正常完成（commit 全部）；否則退回最後一個存檔點再 commit。撞到同時修改時丟出 Retry。"""
        conn = getattr(self._local, "conn", None)
        if conn is None:
            return
        self._local.conn = None
        errors = self._psycopg.errors
        try:
            if not ok:
                if self._local.saved and conn.info.transaction_status == self._psycopg.pq.TransactionStatus.INTRANS:
                    conn.execute("ROLLBACK TO SAVEPOINT committed")
                else:
                    conn.rollback()
            conn.commit()
        except (errors.SerializationFailure, errors.DeadlockDetected, errors.UniqueViolation) as e:
            conn.rollback()
            raise Retry() from e
        except Exception:
            conn.rollback()
            raise
        finally:
            self._release(conn)

    def retryable(self, exc: BaseException) -> bool:
        errors = self._psycopg.errors
        while exc is not None:
            if isinstance(exc, (Retry, errors.SerializationFailure, errors.DeadlockDetected, errors.UniqueViolation)):
                return True
            exc = exc.__cause__ or exc.__context__
        return False

    # --- 和 SQLite 版同樣的介面 ----------------------------------------------------

    def execute(self, sql: str, args=()):
        return self._conn().execute(_pg_sql(sql), tuple(args))

    def executescript(self, script: str) -> None:
        conn = self._conn()
        # 好幾個伺服器行程同時啟動時，建表要排隊（不然同時 CREATE TABLE IF NOT EXISTS 會撞名）；鎖到這個交易 commit 為止
        conn.execute("SELECT pg_advisory_xact_lock(%s)", (SCHEMA_LOCK_KEY,))
        for stmt in ddl(script, "postgres").split(";"):
            if stmt.strip():
                conn.execute(stmt)

    def lock_row(self) -> str:
        """加在「讀出來要改的那一列」的 SELECT 後面：鎖住這一列，同時改同一個玩家的請求排隊，不用重做。"""
        return " FOR UPDATE"

    def commit(self) -> None:
        if getattr(self._local, "conn", None) is not None:
            self._local.conn.execute("SAVEPOINT committed")
            self._local.saved = True
        else:
            self._default.commit()

    def rollback(self) -> None:
        conn = getattr(self._local, "conn", None)
        if conn is not None and self._local.saved:
            conn.execute("ROLLBACK TO SAVEPOINT committed")
        else:
            self._conn().rollback()

    def close(self) -> None:
        while True:
            try:
                self._pool.get_nowait().close()
            except queue.Empty:
                break
        self._default.close()


def _connect_postgres(url: str, schema: str | None = None) -> PgDatabase:
    try:
        import psycopg  # noqa: F401  （只有接 PostgreSQL 才需要）
    except ImportError as e:  # pragma: no cover - 只在沒裝套件時發生
        raise RuntimeError('要接 PostgreSQL 請先安裝：pip install "psycopg[binary]"') from e
    return PgDatabase(url, schema, int(os.environ.get("EARTH_DEFENSE_PG_POOL", "10")))


def connect(spec: str | Path):
    spec = str(spec)
    if is_postgres_url(spec):
        return _connect_postgres(spec)
    test_pg = os.environ.get(TEST_POSTGRES_ENV, "")
    if spec == ":memory:" and test_pg:
        # 測試整套改接 PostgreSQL：每個「記憶體資料庫」都是一個全新的 schema，彼此不影響
        return _connect_postgres(test_pg, schema="t_" + secrets.token_hex(6))
    if spec != ":memory:":
        Path(spec).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(spec, check_same_thread=False)
    if spec != ":memory:":
        # WAL：讀寫可以同時進行；synchronous=NORMAL：每次寫入不用等硬碟同步，伺服器程式當掉不會遺失資料，
        # 只有整台主機突然斷電時可能少掉最後幾筆（每天的備份另外保護）
        conn.execute("PRAGMA journal_mode=WAL")
        conn.execute("PRAGMA synchronous=NORMAL")
    conn.execute("PRAGMA busy_timeout=5000")
    return Database(conn, spec)


class AdvisoryLock:
    """PostgreSQL 的群組鎖：所有伺服器行程共用，拿到之後到這個交易結束（commit／rollback）才放開。"""

    def __init__(self, database: "PgDatabase", key: int):
        self.database, self.key = database, key

    def __enter__(self):
        self.database.execute("SELECT pg_advisory_xact_lock(?)", (self.key,))
        return self

    def __exit__(self, *exc):
        return False


SOCIAL_LOCK_KEY = 7301
SCHEMA_LOCK_KEY = 7300


def new_lock(database):
    """Store 用的鎖：SQLite 一把行程內的鎖；PostgreSQL 不用（玩家那一列用 FOR UPDATE 鎖）。"""
    return _NoLock() if database.concurrent else threading.RLock()


def new_group_lock(database, store_lock):
    """好友、公會、討伐、信箱用的鎖：SQLite 就是同一把行程內的鎖；PostgreSQL 是所有行程共用的群組鎖。"""
    return AdvisoryLock(database, SOCIAL_LOCK_KEY) if database.concurrent else store_lock
