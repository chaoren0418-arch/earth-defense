# 0.13.4 評估：REN 12/24 看網頁版 0.13.3 後的修改

日期：2026-12-24　分支：feature/feedback-1224（從 main 930f670 開）

## REN 提的和這一版的處理

| REN 說的 | 原因 | 這一版 |
|---|---|---|
| 起始頁只有圖，沒有遊戲名稱和 logo | 啟動圖 boot_splash.png 是一張固定的圖，Godot 開機和網頁版載入時都用它，裡面沒有字 | 新的共用元件 `GameLogo`（scripts/ui/game_logo.gd），登入頁和起始頁都用它。起始頁用 tools/art/bake_boot_splash.sh 把元件拍下來疊到圖上，放在下方草地 |
| 地球保衛戰的 logo 太土 | 舊 logo 是 scripts/ui/logo_emblem.gd 程式畫的牌子 | 重做的規格在第十六批 A 組（docs/ART_BATCH16.md，分支 docs/art-batch16-logo-audit）。Muse 的新圖到之前，先用規格附的文字草稿 `logo_draft_zh_tw`（docs/art_ref/logo_text_draft.png）：明亮的橘黃糖果字，不再有牌子、緞帶、翅膀 |
| 怪物中間有黑色陰影 | 早期給 Muse 的規格（第三、七、十二批）要怪物肚子留一塊暗區放白色血量數字。0.13.1 起數字已有粗黑框，不需要了 | 24 隻怪物用 tools/art/clean_belly.py 去掉暗區（見下）。戰鬥中的血量數字照樣清楚（對照圖 05） |
| 怪物名稱下方 3 個圖示要置中 | 以前在「詳情」左邊那塊範圍內置中，看起來偏左 | 改成以畫面中線置中，太長才往左讓開「詳情」 |
| 屬性相剋看不懂 | 「敵人 ← 剋它 +25%」 | 關卡詳情：左邊是長龍的屬性和「地屬性」，右邊寫「懼怕 [風圖示] 風屬性」，下面「傷害 +25%」。武器詳情：「剋制 [水圖示] 水屬性」。拿掉箭頭和「敵人／剋它／這把」 |

### 另外查到的：關卡標題和怪物對不上

橫幅「第 N 關．○○來襲」以前一律寫**這一章的關主**，但關主只在每章的關主關出現。200 關裡有 180 關標題寫的是不會出現的怪物（例如第 2 關寫九尾燈狐、出現的是圓滾狸）。改成寫這一關真的會出現的主角，和中間的大圖同一隻。

### 網頁版 404 轉址

tools/web/404.html：舊版網址（已刪掉的 earth-defense-<舊版>.html）一律轉回根目錄，再轉到最新版。build_web.sh 會把它放進 build/web，下次發布時連同 index.html 一起放上 gh-pages（這一版沒有發布）。

## 怪物黑影

24 隻有暗區的怪物重算（從 0.13.3 的原圖，tools/art/clean_belly.py，需要 numpy、scipy、Pillow）：

- 柔邊的暗影（圓滾狸、河童、沙丘小鬼、雪球怪、火蠑螈、霓虹幽靈、瀑潭水猴）：找出暗區，用周圍的身體顏色平滑補上，再把裡面的描邊線畫回去。
- 邊緣清楚的深藍橢圓（其他 13 隻）：只補橢圓本身。
- 冰雪巨猿、冰晶狼、冰簾雪姬、木靈：先補橢圓，再補外圍一圈暗影。

對照圖：earth-defense/feedback-1224/06_monsters_belly.jpg。黑影都沒了，但有幾隻補上的地方看得出一片比較糊的顏色：

- 已在第十六批 F 組重畫的：瀑潭水猴、冰簾雪姬（另外 10 隻也在重畫，到了直接取代）。
- **沒有列進第十六批、建議重畫的**：`monster_kodama` 木靈（肚子一片糊綠）、`monster_hen_hut_hag` 雞腳屋婆婆（衣服下半糊掉）、`monster_tentacle_lord` 觸手船長（胸口一片糊紫）、`monster_headless_rider` 無頭騎士（身體一片糊綠）。

關主、副本關主、討伐巨獸、身體節點沒有暗區，不動。

## 檢查

| 項目 | 結果 |
|---|---|
| tools/testing/run_checks.sh（9 項） | 全部通過 |
| 數值對照 20 項、伺服器測試 | 通過 |
| 點擊審查 | 453＋59 步，0 項失敗 |
| 畫面巡覽 ui_tour | 大廳 44 張、戰鬥 19 張，0 個錯誤 |
| 多語系檢查 build_i18n.py --check | 0 個錯誤（新字串：stage.fears、stage.beats、stage.fears_dmg、element.attr；拿掉 stage.enemy、stage.counter、stage.counter_mine） |
| 網頁版匯出 | 匯出檔裡的載入圖已有 logo，404.html 在 build/web；check_export 登入、大廳、戰鬥正常 |

前後對照圖在專案檔案 earth-defense/feedback-1224/（左 0.13.3、右這一版）：起始頁、登入、大廳、關卡詳情、戰鬥、怪物、武器詳情。

## Muse 新 logo 到了要做的

1. `logo_zh_tw.webp` 放進 assets/art：GameLogo 會優先用它（登入頁直接換）。
2. 第十六批新的 `boot_splash`（拿掉大紅龍）到了：把 tools/art/compose_splash.py 的位置改成上方 Y 120～700，跑 `GODOT=... bash tools/art/bake_boot_splash.sh`（底圖改成新的啟動圖）。
3. 刪掉 `logo_draft_zh_tw.webp`。

## 沒有驗到的

- 手機實機和真的瀏覽器（雲端瀏覽器沒有 WebGL2）。
- 沒有發布網頁版、沒有打包 APK（REN 說安裝檔不急，網頁版等 REN 說）。

## 版本

0.13.4（Android 版本碼 29）。PR 不合併，等 REN 說。
