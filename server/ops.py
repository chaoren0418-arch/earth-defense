"""營運用的共用元件：限流、請求記錄、封鎖名單、資料庫版本。

限流（RateLimiter）
    令牌桶：每個 key（IP 或玩家）每秒補 rate 個令牌、最多存 burst 個，每個請求用掉一個；用完回 429。
    登入類的 API 用 IP 當 key、給得比較緊（防灌帳號）；其他 API 用玩家當 key。
    只存在記憶體裡，伺服器重開就清空；一台伺服器時這樣就夠，之後多台要改用 Redis 之類的共用儲存。
請求記錄（RequestLog）
    每個請求一行 JSON 印到標準輸出（容器或 systemd 會收集）：時間、方法、路徑、狀態碼、毫秒、玩家 ID 的雜湊。
    不記錄請求內容、IP 只記雜湊（個資最小化）。伺服器內部錯誤另外記完整的錯誤堆疊。
"""
from __future__ import annotations

import hashlib
import json
import sys
import threading
import time
import traceback


class RateLimiter:
    def __init__(self, rate: float, burst: float, clock=time.monotonic, max_keys: int = 100_000):
        self.rate, self.burst, self.clock, self.max_keys = float(rate), float(burst), clock, max_keys
        self._buckets: dict[str, tuple[float, float]] = {}
        self._lock = threading.Lock()

    def allow(self, key: str) -> tuple[bool, float]:
        """回傳（是否放行、要等幾秒才有下一個令牌）。"""
        now = self.clock()
        with self._lock:
            tokens, last = self._buckets.get(key, (self.burst, now))
            tokens = min(self.burst, tokens + (now - last) * self.rate)
            if tokens >= 1.0:
                self._buckets[key] = (tokens - 1.0, now)
                ok, wait = True, 0.0
            else:
                self._buckets[key] = (tokens, now)
                ok, wait = False, (1.0 - tokens) / self.rate
            if len(self._buckets) > self.max_keys:
                self._prune(now)
            return ok, wait

    def _prune(self, now: float) -> None:
        # 補滿的桶等於沒用過，可以丟掉
        full_after = self.burst / self.rate
        for k in [k for k, (_t, last) in self._buckets.items() if now - last > full_after]:
            del self._buckets[k]


def short_hash(text: str) -> str:
    return hashlib.sha256(text.encode()).hexdigest()[:12] if text else ""


class RequestLog:
    def __init__(self, stream=None, enabled: bool = True):
        self.stream = stream or sys.stdout
        self.enabled = enabled
        self._lock = threading.Lock()

    def write(self, **fields) -> None:
        if not self.enabled:
            return
        fields.setdefault("ts", round(time.time(), 3))
        line = json.dumps(fields, ensure_ascii=False, separators=(",", ":"))
        with self._lock:
            self.stream.write(line + "\n")
            self.stream.flush()

    def error(self, path: str, exc: BaseException) -> None:
        self.write(level="error", path=path, error=type(exc).__name__,
                   trace="".join(traceback.format_exception(type(exc), exc, exc.__traceback__))[-4000:])


SCHEMA = """
CREATE TABLE IF NOT EXISTS bans (player_id TEXT PRIMARY KEY, reason TEXT NOT NULL, created_at REAL NOT NULL);
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
"""

# 資料庫結構的版本。之後改表格時加一版，並在 app.Store 裡寫升級步驟。
SCHEMA_VERSION = 5
