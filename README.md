# 地球保衛戰 (Earth Defense)

直向 2D 休閒射擊防守手遊,結合倖存者類的 Roguelike 抽卡強化。首發平台為 Android (Google Play)。

## 遊戲設計

| 項目 | 設計 |
|---|---|
| 題材 | 外星艦隊與隕石入侵,玩家操作地球軌道防衛砲台 |
| 操作 | 直向畫面,砲台固定在畫面下方,單指左右拖曳移動,自動朝正前方開火;不需要閃躲 |
| 敵人 | 一整條敵人長鏈沿固定的 S 形路線蛇行往下推進,每隻頭上顯示血量,越後面越硬;之後再加入不同種類的敵人與 Boss 母艦 |
| 局內強化 | 鏈上會夾帶特殊的寶箱怪,打倒才能抽卡(三選一);卡牌只從寶箱怪來。技能可重複抽來升級,最多同時持有 6 種 |
| 局外成長 | 金幣升級砲台基礎數值、解鎖新武器 |
| 失敗條件 | 敵人鏈的最前端走到下方防線就直接輸 |
| 營利 | 只放自願觀看的獎勵廣告,不放強制插頁廣告 |

所有題材、美術、關卡、數值與名稱均須原創,不得沿用任何現有遊戲的素材或角色。

## 技術

- 引擎:Godot 4.8(GDScript)
- 畫面:直向 1080×1920,2D
- 輸出:Android AAB

## 開發階段

1. **核心原型**:砲台左右移動與自動射擊、S 形蛇行敵人鏈、寶箱怪抽卡(三選一,先做 5 種卡)、過關與失敗判定(先用幾何圖形佔位,美術可直接替換)
2. **Roguelike 系統**:擴充到 8–10 種技能、多種敵人、第一隻 Boss
3. **局外內容**:主選單、關卡推進、金幣升級、存檔
4. **美術與音效**:替換佔位圖、特效、音樂、打擊感調整
5. **營利與上架準備**:AdMob 獎勵廣告、隱私權政策、商店素材
6. **測試上架**:封閉測試、修正、正式發布

## 目前狀態

成型版 0.6.2：六個階段都完成，可以試玩（Android APK 或瀏覽器）。評估見 [docs/PHASE_REVIEW_06.md](docs/PHASE_REVIEW_06.md)
（各階段：[01](docs/PHASE_REVIEW_01.md)、[02](docs/PHASE_REVIEW_02.md)、[03](docs/PHASE_REVIEW_03.md)、[04](docs/PHASE_REVIEW_04.md)、[05](docs/PHASE_REVIEW_05.md)）。
玩法與所有數字規則見 [docs/GAME_GUIDE.md](docs/GAME_GUIDE.md)；每個畫面的點擊審查見 [docs/FLOW_AUDIT.md](docs/FLOW_AUDIT.md)（截圖在 `docs/screenshots/audit/`）。
第一～六階段都已合併進 `main`。
目前先做繁體中文版，其他語言之後依 [翻譯規則](i18n/TRANSLATION_GUIDE.md) 交給 Muse。
部署見 [docs/DEPLOY.md](docs/DEPLOY.md)，活動設計見 [docs/DESIGN_EVENTS.md](docs/DESIGN_EVENTS.md)，Google 登入見 [docs/GOOGLE_SIGN_IN.md](docs/GOOGLE_SIGN_IN.md)，美術規格見 [docs/ART_HANDOFF.md](docs/ART_HANDOFF.md)。

## 如何試玩

### 瀏覽器（網頁版）

1. `GODOT=/path/to/godot tools/web/build_web.sh` 匯出到 `build/web/`（檔名帶版本號，`index.html` 是轉址頁，避免瀏覽器快取舊版），並打包成 `build/earth-defense-web-<版本>.zip`（需要 Godot 4.8 的網頁匯出範本）。
2. 在 `build/web/`（或解壓後的資料夾）執行 `python3 serve.py`，瀏覽器開 `http://localhost:8060`。直接雙擊 `index.html` 不能玩。
3. 直式畫面，電腦上置中顯示；滑鼠點按鈕、按住拖曳或用 ← → 移動砲台。手機瀏覽器用手指拖曳。
4. 用的是不需要多執行緒的版本，放到任何靜態網站主機都能跑（不需要特別的伺服器標頭）。

### Godot 編輯器

1. 用 Godot 4.8 開啟專案資料夾（選 `project.godot`），第一次開啟會自動匯入。
2. 按右上角的播放鍵（或 F5）執行，從登入畫面開始。
3. 操作：滑鼠按住左右拖曳，或用方向鍵、A/D 鍵移動砲台。手機上是單指左右拖曳。
4. 沒有設定伺服器時，進度存在本機；要連伺服器見下方。

## 伺服器（帳號與存檔）

只用 Python 標準函式庫，不用安裝套件：

```
python3 server/app.py --port 8787
```

正式部署（Docker、HTTPS、備份、營運工具）見 [docs/DEPLOY.md](docs/DEPLOY.md)。

遊戲端在 `project.godot` 的 `earth_defense/server_url` 填網址，或執行時設環境變數 `EARTH_DEFENSE_SERVER=http://127.0.0.1:8787`。
伺服器決定金幣與進度（防作弊），斷線時遊戲會改成離線模式，連回來後再同步。語言包也由伺服器的 `/packs/` 提供下載。

## 多語系

- 所有介面文字只寫在 `i18n/strings.csv`，程式與場景裡只用 key，圖片裡不放字。
- 改完字串表執行 `python3 tools/i18n/build_i18n.py`（產生 `i18n/po/`），`--check` 會檢查缺翻譯、參數不一致、程式用到但表裡沒有的 key、以及寫死在程式裡的中文。
- 語系設定在 `i18n/locales.json`（數字格式、複數規則、字型包、右到左）。
- 中日韓字型不放進主程式，各自做成語言包：`GODOT=<godot 執行檔> python3 tools/fonts/build_fonts.py`，產生到 `dist/packs/`。
- 新增一種語言：字串表加一欄、`locales.json` 加一筆、需要新文字系統時在 `tools/fonts/sources.json` 加字型來源。

## 專案結構

| 路徑 | 內容 |
|---|---|
| `scenes/` | 場景：登入、大廳、戰鬥、砲台、子彈、迴旋刃、鏈上的敵人 |
| `scripts/screens/` | 登入與大廳畫面 |
| `scripts/core/` | 多語系、存檔、帳號連線、畫面切換 |
| `scripts/data/` | 武器、卡牌、關卡數值公式（讀 `data/balance.json`） |
| `scripts/ui/` | 戰鬥介面、抽卡、語言選單、共用介面元件 |
| `data/balance.json` | 所有數值，遊戲與伺服器共用，調難度改這裡 |
| `server/` | 帳號存檔伺服器、營運工具（`admin.py`）與測試 |
| `deploy/` | Docker、docker compose（含 HTTPS 與備份）、systemd 設定 |
| `i18n/` | 字串表、語系設定、產生的翻譯檔、核心字型 |
| `tools/` | 字串、字型、平衡與經濟模擬、截圖、音效與音樂合成、一鍵檢查的工具 |
| `assets/music/` | 背景音樂（大廳、戰鬥、關主），同名 .ogg 覆蓋即可換成正式音樂 |
| `assets/art/` | 美術素材，檔名對上就會自動換掉佔位圖形 |
| `tests/` | 自動測試 |

## 自動測試

一次跑完全部（匯入、伺服器、數值一致性、多語系、開發／連線／離線三種流程測試），輸出有 GDScript 錯誤也算失敗：

```
GODOT=<godot 執行檔> tools/testing/run_checks.sh
```

個別測試：

```
godot --headless --fixed-fps 60 --script res://tests/flow_test.gd       # 登入→大廳→戰鬥→結算→升級
godot --headless --script res://tests/i18n_test.gd                      # 翻譯齊全、數字格式、語言包
python3 -m unittest discover -s server/tests                            # 伺服器（設 GODOT 會一起比對兩邊的數值公式）
GODOT=<godot> python3 tools/run_balance.py --stages 1-200/10 --offsets=0,-10 --difficulties normal,hard,hell   # 200 關平衡模擬
xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/screenshots.gd   # 12 個畫面截圖
xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/perf_probe.gd    # 效能與觸控
xvfb-run -s "-screen 0 1080x1920x24" godot --path . --rendering-driver opengl3 --script res://tools/screenshots_phase4.gd  # 任務、設定、信箱、排行榜截圖
python3 tools/balance/economy_report.py                                   # 任務與登入獎勵讓砲台超前多少（30 天經濟模擬）
python3 tools/music/make_music.py                                         # 重新合成佔位背景音樂（需要 numpy、ffmpeg）
```

## Android

`tools/android/build_apk.sh` 匯出除錯版 APK（需要 Android SDK 的 build-tools 與 platform-tools、JDK 17 以上、Godot 4.8 匯出範本，說明在腳本開頭）。
套件名稱 `org.earthdefense.game` 是暫用的，上架前要換。

連伺服器測試（含社交、討伐、Google 綁定）：

```
TOK=$(python3 tools/testing/google_test_token.py /tmp/jwks.json test.apps flow-user)
EARTH_DEFENSE_GOOGLE_CLIENT_IDS=test.apps python3 server/app.py --port 8787 --trust-client-time --test-hooks --google-test-jwks /tmp/jwks.json &
EARTH_DEFENSE_SERVER=http://127.0.0.1:8787 EARTH_DEFENSE_GOOGLE_TEST_TOKEN=$TOK godot --headless --fixed-fps 60 --script res://tests/flow_test.gd
```

`--trust-client-time`、`--test-hooks`、`--google-test-jwks` 都只給自動測試用，正式環境不要開。
