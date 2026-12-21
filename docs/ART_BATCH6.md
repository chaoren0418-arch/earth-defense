# 第六批美術規格：首頁兩側功能圖示 10 個

REN 看過 0.11.2 後要求（2026-12-21）：首頁左右兩側的功能（信箱、排行榜、每日挑戰……）要有**正式設計的圖示**，不要只是文字按鈕。0.11.3 已經把這 10 個位置改成「上面圖示、下面短字」，目前用程式畫的代替圖，Muse 的圖一推上來就自動換上，**不用改程式**。

## 0. 共同規則（和前幾批相同）

| 項目 | 規定 |
|---|---|
| 畫風 | Q 版可愛、圓潤、**深色同色系粗描邊**（256 畫布約 5～6px）、兩階陰影、一個小高光。要和底部分頁列已經交的圖示（商城、角色、寵物、戰鬥、武器、活動）放在一起像同一套。 |
| 文字 | **圖裡不能有任何文字、數字、字母**，信封、獎盃、日曆上都不能寫字，日曆格子只畫色塊。按鈕下面的字由程式寫（繁中，之後會翻譯）。 |
| 原創 | 不能像任何現有遊戲、App 的圖示（特別是知名手遊大廳的同類圖示）；不要宗教符號、不要國旗、不要真實品牌。 |
| 去背 | 透明背景，**只去輪廓外面**；描邊以內 100% 不透明。 |
| 格式 | **PNG 或 WebP（品質 90 以上），256×256**，四邊留約 6% 空白，主體置中。 |
| 交付 | 推到 `art/skeleton-v1` 分支的新資料夾 `tools/art_batch6/`，附 `manifest.json`（path + sha256），在 Issue #10 留言。 |

## 1. 用途和顯示大小

- 首頁（戰鬥分頁）左邊一直排 5 個、右邊一直排 3 個，開始戰鬥按鈕左右各 1 個。
- **遊戲裡實際顯示約 86×86（1080×1920 畫面）**，手機上約 40～50 個點。所以：**縮小到 48px 還要一眼認得出是什麼**，細節不要多，主體輪廓要大、要簡單。
- 背景是很花的場景插圖（草地、房子、樹、天空，顏色亂），按鈕**沒有外框、沒有底板**，圖示要自己撐得住：所以每個圖示都要有**自己的圓形徽章底**（見第 2 節），外面一圈深色粗描邊，和場景分得開。
- 有些圖示右上角會蓋一顆程式畫的紅色數字（例如任務 3、信箱 2），**右上角約 25% 的地方不要放重要細節**。

## 2. 統一外型（10 個都一樣）

1. **圓形徽章底**：直徑約佔畫布 88%，主色見各圖示（第 3 節），由上往下「亮→主色→暗一階」的漸層，上緣一道淺色弧形高光。
2. **徽章外圈**：深色描邊（主色的最暗色，接近黑但帶色相），約 6px；描邊外面再一圈約 3px 的淺色細邊（主色加白），讓它在深色和花背景都浮起來。
3. **主體圖案**：白色或淺色（奶油白、淺金）為主，放在徽章中間，約佔徽章 60～70%，帶自己的深色描邊和一階陰影；可以稍微**超出徽章上緣或右緣一點點**（像貼紙跳出來），增加活潑感，但不要超出畫布的 6% 留白。
4. 光源一律左上；陰影落在右下。
5. 10 個主色明顯不同（見下表），玩家靠顏色也能記住位置。

## 3. 清單

| 檔名（素材 ID） | 按鈕字 | 位置 | 徽章主色 | 主體圖案（一定要有的辨識特徵） | 不要 |
|---|---|---|---|---|---|
| `home_stage_list` | 選關 | 左 1 | 天藍 #3F9EF2 | 一張攤開、邊緣捲起的**冒險地圖**，上面一條紅色虛線路徑，終點插一支**紅色圖釘**（圓頭）。 | 不要畫指南針文字（N/S）、不要國家輪廓 |
| `home_missions` | 任務 | 左 2 | 橘 #F29E33 | 一張**卷軸／任務單**，上面三條橫線（代表條目），前兩條前面有**綠色打勾**，右下角一支小羽毛筆。 | 不要寫字 |
| `home_mail` | 信箱 | 左 3 | 水藍 #59BFF2 | 一個**白色信封**（封口三角朝下），封口中間一顆**紅色愛心形封蠟**，信封後面微微露出一張淺黃信紙。 | 不要郵票上的文字、不要 @ 符號 |
| `home_ranking` | 排行榜 | 左 4 | 金黃 #FFC733 | 一座**金色獎盃**（兩個圓把手、杯身一顆星形浮雕），底座下面是**三階頒獎台**（中間最高），台上不寫 1、2、3，只用金銀銅三色區分。 | 不要數字 |
| `home_social` | 社交 | 左 5 | 草綠 #73CC73 | **兩個圓圓的 Q 版小人頭像**一前一後並排（前面大、後面小一點），臉上只有簡單豆豆眼和微笑，旁邊一顆小愛心或對話泡泡（泡泡裡只畫三個點）。 | 不要像任何社群平台的 logo |
| `home_daily` | 每日挑戰 | 右 1 | 桃紅 #F26673 | 一本**撕頁日曆**（上方兩個掛環），日曆頁上畫一顆**大金星**代替日期數字，旁邊一個小鬧鐘或太陽。 | 不要日期數字、不要星期文字 |
| `home_raid` | 團隊討伐 | 右 2 | 紫 #BF59F2 | **兩把交叉的劍**（一把冷兵器長劍＋一把太刀也可以），交叉點後面一個**妖怪頭的剪影**（有角、兩顆發光眼），表示大家一起打大魔王。 | 不要槍、不要血 |
| `home_shop` | 商城 | 右 3 | 亮橘 #FF8C4D | 一個**小攤位**：上面紅白條紋的**波浪遮陽棚**，棚下一個敞開的木箱，箱裡露出一顆藍寶石和兩枚金幣。 | 不要招牌字、不要錢幣符號（$、¥） |
| `home_hall` | 挑戰大廳 | 開始戰鬥左邊 | 寶藍 #668CFF | 一座 Q 版**石砌城門／塔樓**（城垛、拱門），拱門上掛一面**小三角旗**（旗上只畫一個星形），門口一道光。 | 不要國旗、不要文字旗 |
| `home_dungeons` | 副本 | 開始戰鬥右邊 | 土褐 #8C7366 | 一個**山洞地下城入口**：石頭拱門、裡面一片黑，黑暗中**一對發光的黃眼睛**，門邊一支火把（小火焰）。要可愛不要恐怖。 | 不要骷髏、不要血 |

## 4. 英文提示詞（給生圖工具參考，每個圖示一句）

共同前綴：`cute chibi game UI icon, round circular badge, thick dark outline, two-step cel shading, small highlight, high contrast, vivid colors, transparent background, centered, no text, no letters, no numbers, 256x256`

- `home_stage_list`: `sky blue badge, an unrolled adventure map with curled edges, red dashed path, round red pin at the end`
- `home_missions`: `orange badge, a quest scroll with three blank lines, green check marks on two of them, small quill pen`
- `home_mail`: `light blue badge, white envelope with red heart-shaped wax seal, pale yellow letter peeking out`
- `home_ranking`: `golden yellow badge, golden trophy cup with star emboss, three-step podium in gold silver bronze colors`
- `home_social`: `grass green badge, two round chibi friend heads side by side smiling, small speech bubble with three dots`
- `home_daily`: `pink red badge, tear-off calendar with two rings, big gold star instead of a date, tiny alarm clock`
- `home_raid`: `purple badge, two crossed swords, cute horned monster head silhouette with glowing eyes behind`
- `home_shop`: `bright orange badge, little market stall with red and white wavy awning, open wooden crate with blue gem and gold coins`
- `home_hall`: `royal blue badge, chibi stone gate tower with battlements and arch, small triangle flag with a star`
- `home_dungeons`: `earthy brown badge, cave dungeon entrance stone arch, dark inside with a pair of cute glowing yellow eyes, small torch`

## 5. 驗收方式

交圖後程式會：
1. 放進 `assets/art/`，首頁 10 個位置自動換上；
2. 用 1080×1920 截圖，縮到手機大小檢查：每個圖示 48px 認得出來、10 個顏色分得開、右上角紅色數字不會蓋住重點；
3. 在花背景上檢查外圈描邊夠不夠浮起來。

不合格的會在 Issue #10 逐張說明要怎麼改。
