# 部署與營運手冊（遊戲伺服器）

REN 提供雲端主機後，照這份文件就能上線。伺服器只用 Python 標準函式庫，資料庫是單一 SQLite 檔案，一台主機就能跑。

## 1. 需要準備的東西

| 項目 | 說明 | 誰準備 |
|---|---|---|
| 一台 Linux 雲端主機 | 2 核心、2 GB 記憶體就夠開服；硬碟 20 GB 以上 | REN |
| 網域 | 例如 `api.<遊戲網域>`，DNS 的 A 紀錄指到主機 IP | REN |
| Google 登入的用戶端 ID | 見 [GOOGLE_SIGN_IN.md](GOOGLE_SIGN_IN.md) | REN（我可以照文件協助設定） |
| Docker | 主機上安裝 Docker 與 docker compose 外掛 | 部署時安裝 |

## 2. 用 Docker 部署（建議）

```
git clone https://github.com/chaoren0418-arch/earth-defense.git && cd earth-defense
cp deploy/env.example deploy/.env      # 填 DOMAIN、GOOGLE_CLIENT_IDS
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
curl https://<網域>/api/v1/ready         # 回 {"ok": true} 就是好了
```

會啟動三個服務：

| 服務 | 做什麼 |
|---|---|
| `server` | 遊戲伺服器（容器內 8787 埠，不對外開） |
| `caddy` | 對外的 80／443 埠，自動申請與續約 HTTPS 憑證，轉給 `server` |
| `backup` | 每天備份一次資料庫到 `deploy/backups/`，保留最近 14 份 |

遊戲端：`project.godot` 的 `earth_defense/server_url` 填 `https://<網域>`，重新匯出 APK。

### 更新版本

```
git pull
docker compose -f deploy/docker-compose.yml --env-file deploy/.env up -d --build
```

資料庫在 Docker 的 `gamedata` 磁碟區，更新程式不會動到。伺服器啟動時會自動建立新版本需要的表格。

## 3. 不用 Docker（systemd）

1. 程式放到 `/opt/earth-defense`，建立使用者 `earth` 和資料夾 `/var/lib/earth-defense`（擁有者 `earth`）。
2. `deploy/earth-defense.service` 複製到 `/etc/systemd/system/`，Google 用戶端 ID 寫在 `/etc/earth-defense.env`
   （`EARTH_DEFENSE_GOOGLE_CLIENT_IDS=...`），然後 `sudo systemctl enable --now earth-defense`。
3. 前面放 Caddy（`deploy/Caddyfile`，把 `server:8787` 改成 `127.0.0.1:8787`）處理 HTTPS。
4. 備份用 cron：`0 4 * * * cd /opt/earth-defense && python3 server/backup_loop.py --db /var/lib/earth-defense/earth_defense.db --dest /var/backups/earth-defense --keep 14 --once`

## 4. 設定（環境變數）

| 變數 | 預設 | 說明 |
|---|---|---|
| `EARTH_DEFENSE_HOST`／`EARTH_DEFENSE_PORT` | 127.0.0.1／8787 | Docker 裡是 0.0.0.0 |
| `EARTH_DEFENSE_DB` | `server/data/earth_defense.db` | 資料庫：SQLite 檔案路徑，或 `postgresql://帳號:密碼@主機:5432/資料庫`（要裝 psycopg） |
| `EARTH_DEFENSE_REGION` | dev | 這台伺服器屬於哪一區（`data/regions.json`）：決定每日重置時間和新帳號的區域代碼 |
| `EARTH_DEFENSE_PG_POOL` | 10 | PostgreSQL 版每份伺服器的連線數 |
| `EARTH_DEFENSE_PG_SYNC` | 0 | 設 1：PostgreSQL 每次寫入都等硬碟同步（較慢；預設和 SQLite 版一樣不等） |
| `EARTH_DEFENSE_GOOGLE_CLIENT_IDS` | 空白 | 沒填時 Google 登入會回「伺服器還沒設定」 |
| `EARTH_DEFENSE_TRUST_PROXY` | 0 | 在 Caddy／nginx 後面時設 1，限流才看得到玩家真正的 IP |
| `EARTH_DEFENSE_AUTH_PER_MIN` | 30 | 每個 IP 每分鐘最多登入幾次 |
| `EARTH_DEFENSE_API_PER_SEC` | 20 | 每個玩家每秒最多幾個請求（可以瞬間 3 倍） |
| `EARTH_DEFENSE_LOG` | json | 每個請求一行 JSON 記錄；`off` 關掉 |

**正式環境絕對不要開** `--test-hooks`、`--trust-client-time`、`--google-test-jwks`（伺服器啟動時有開會印警告）。

## 5. 日常營運（`server/admin.py`）

在主機上執行（Docker：`docker compose -f deploy/docker-compose.yml exec server python3 server/admin.py <指令>`）：

| 指令 | 用途 |
|---|---|
| `stats` | 玩家數、24 小時／7 天活躍、今天戰鬥場數、最高進度 |
| `player <玩家 ID｜好友碼｜暱稱>` | 查一個玩家的存檔、最近 10 場戰鬥、是否停權 |
| `mail --to <玩家｜*> --title ... --body ... [--gems N] [--gold N] [--item chest_rare=1]` | 寄信（`*` 是全服）；先印出內容，加 `--yes` 才寄 |
| `ban <玩家> --reason ...`／`unban <玩家>` | 停權（同時登出所有裝置）／解除 |
| `cleanup` | 清過期登入、用過的開戰憑證、過期信件、90 天前的戰鬥紀錄（建議每週一次） |
| `backup <檔案>` | 立即備份（不用停伺服器） |

### 還原備份

```
docker compose -f deploy/docker-compose.yml stop server
docker run --rm -v deploy_gamedata:/data -v "$PWD/deploy/backups":/b alpine cp /b/<備份檔>.db /data/earth_defense.db
docker compose -f deploy/docker-compose.yml start server
```

（還原前先把目前的資料庫也另存一份。`deploy_gamedata` 是 compose 建的磁碟區名稱，可用 `docker volume ls` 確認。）

## 6. 監控

- `GET /api/v1/ready`：資料庫可以用才回 200，給雲端的健康檢查或外部監控（例如 UptimeRobot）每分鐘打一次。Docker 也用它做健康檢查。
- 記錄：`docker compose logs server`，每個請求一行 JSON（時間、路徑、狀態碼、毫秒、玩家 ID 雜湊；不記請求內容，不記 IP）。
  伺服器內部錯誤會記完整的錯誤堆疊，玩家只看到「伺服器發生錯誤」。
- 要注意的訊號：狀態碼 500 出現、429（被限流）突然變多、`/battles/result` 的 422（防作弊擋下）某個玩家特別多。

## 7. 容量（壓力測試結果）

4 核心的測試機、單一伺服器程式（`tools/testing/load_test.py`，結果在 `docs/balance/phase5_load_*.json`）：

| 同時玩家（假玩家每 0.1 秒左右就打一個 API，比真人密集很多） | 每秒請求 | 回報戰鬥結果的延遲（中位數／95%） |
|---|---|---|
| 50 | 約 830 | 26 ms／78 ms |
| 200 | 約 850（已滿載） | 160 ms／506 ms |

真人玩一場約 60～90 秒，連打關、看任務加起來大約每 10 秒一個請求，換算一台主機大約可以同時服務數千人。

2026-12-20 重測（`docs/balance/phase11_load_*.json`，200 個假玩家）：SQLite 單一程式每秒約 770～840 個請求；
PostgreSQL 單一程式約 340～380；**PostgreSQL 開 3 份伺服器程式共用一個資料庫約 1,090**（人多就加份數、加主機）。

## 7.1 換成 PostgreSQL、開多份伺服器

正式上架前建議換（一台壞了不會停、可以加機器、用代管資料庫的備份和備援）。完整設計見 `docs/MULTI_REGION.md`。

1. `deploy/.env` 填 `PG_PASSWORD`（長一點的亂數）、`REGION`（例如 `asia`）。
2. 從 SQLite 版搬資料（先停 SQLite 版）：見 `deploy/docker-compose.postgres.yml` 開頭的指令（`server/admin.py migrate`）。
3. 啟動：`docker compose -f deploy/docker-compose.postgres.yml --env-file deploy/.env up -d --build --scale server=3`
4. 改用雲端代管 PostgreSQL 時：把 `EARTH_DEFENSE_DB` 指到代管資料庫的網址，拿掉 `db` 服務。
5. 備份：`backup` 服務每天用 pg_dump；還原用 `pg_restore --clean -d <網址> <備份檔>`。

注意：限流是每份伺服器各算各的，開 3 份時同一個玩家的上限等於 3 倍；人多時改用 Redis 或雲端負載平衡的限流。

## 8. 上線前的檢查清單

- [ ] 網域 HTTPS 正常（`curl https://<網域>/api/v1/health`）
- [ ] Google 用戶端 ID 已設定，手機實測 Google 登入
- [ ] `backup` 服務有產生備份檔，並實際還原過一次
- [ ] 遊戲端 `server_url` 改成正式網址、重新匯出並簽章
- [ ] 隱私權政策（[草稿](PRIVACY_POLICY_DRAFT.md)）定稿並放到公開網址，填進 Google Play
- [ ] Google Play 的「資料安全性」表單、帳號刪除網址（遊戲內設定頁可以刪除帳號）
