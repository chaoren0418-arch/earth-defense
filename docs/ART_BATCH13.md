# 第十三批美術規格：每隻妖怪自己的身體節點（37 張）＋特殊節點疊加層（3 張）＋裝備箱（2 張）

REN 2026-12-23 10:11～10:12 的意見：
- 「身體的節點……為什麼每個都是橢圓形，像豌豆一樣？只是顏色不同，應該要做多種特色的身體節點的美術。」
- 「身體節點的配色應該要跟主題的妖怪做相似一點，不要說妖怪是紅色的，但是身體節點是綠色的，那就顯得很突兀。」

現在的問題（請看 `assets/art/chain_seg_*.webp`）：13 張節點的輪廓幾乎都是同一個橢圓，只換顏色和花紋；關主、副本關主、討伐巨獸都沒有自己的身體，接的是那一區一般怪的身體（例如金蟾蜍、岩漿百足後面接綠色龜殼）。

這一批：**每隻妖怪、關主、副本關主、討伐巨獸都有自己的身體節點，輪廓要真的不同**（甲殼、骨節、鱗片、毛球、雲團、金幣堆、水晶、岩塊……），顏色取自那隻妖怪自己的原圖。程式已經先用改色的舊節點頂著，這批圖推上來按檔名自動換上，**不用改程式**。

## 0. 共同規則

| 項目 | 規定 |
|---|---|
| 尺寸 | **344×160，透明背景**（和現在的 `chain_seg_*.webp` 一樣），PNG 或 WebP（品質 90 以上）。 |
| 方向 | 圖的**上方＝往鏈頭的方向**（前進方向），左右兩端＝身體的兩側。程式會把圖轉到路線的方向。 |
| 疊法 | 一隻怪＝3 節（前、中、後），一節壓一節：**每節上緣約 40% 會被前一節蓋住**，所以特色要放在**左右兩端和下半部**（例如兩側長出的刺、鰭、毛簇、腳、燈籠）。 |
| 輪廓 | **不能是橢圓**。每張的外形要和別張分得出來（剪影測試：全部塗黑並排，要能認出哪張是誰）。可以有凹凸、尖角、毛邊、突出物，但整體佔滿畫布寬度 85～100%、高度 70～100%。 |
| 數字區 | 中間 **180×70** 的地方會壓白色血量數字（粗黑框），這一塊要**平順、偏中暗色調**，不要放高光、細紋、圖案或亮點。 |
| 銜接 | 要像那隻妖怪頭後面自然長出來的身體：同材質、同主色、同描邊顏色和粗細。前一節蓋後一節時看起來是連續的（同一種花紋不要每節錯位太多）。 |
| 畫風 | 和現有的妖怪頭一樣：Q 版、深色同色系粗描邊（約 6px）、兩階陰影、左上光源。 |
| 不要 | 文字、數字、字母、真實品牌、宗教符號；不要畫血量條；不要畫影子（程式會畫）。 |
| 交付 | 推到 `art/skeleton-v1` 的新資料夾 `tools/art_batch13/`，附 `manifest.json`（path、sha256、width、height、bytes），在 Issue #10 留言。可以分次交，順序照第 1～5 節。 |

色碼是從各妖怪原圖（`assets/art/monster_*.webp`、`dungeon_boss_*.webp`、`raid_boss_*.webp`）取的：**主色**佔身體大部分，**輔色**用在花紋、突出物、邊緣。描邊用主色的深色版。

## 1. 八區一般怪（8 張，**重畫**現有的，檔名不變）

| 檔名 | 對應原圖 | 主色／輔色 | 輪廓和材質 |
|---|---|---|---|
| `chain_seg_tanuki.png` | `monster_tanuki` 草原狸貓 | #B98446／#493426 | 狸貓尾巴的一圈：蓬鬆毛邊（外緣一撮一撮的毛），中間一條深棕色環紋，兩側毛簇往外翹。 |
| `chain_seg_kodama.png` | `monster_kodama` 森林樹精 | #907E3A／#A7AB4C | 一段樹幹：外緣是凹凸的樹皮，兩側長出小樹枝和葉子、上面有苔蘚，下緣一顆小紅蘑菇。 |
| `chain_seg_kappa.png` | `monster_kappa` 海灘河童 | #3BA877／#A8CA84 | 龜殼的一段：上面一排六角甲片，邊緣是波浪狀的殼緣，兩側各一片小鰭狀殼尖。 |
| `chain_seg_ghoul.png` | `monster_ghoul` 沙漠沙鬼 | #E5A254／#F1C790 | 纏繃帶的身體：一圈一圈斜纏的繃帶，兩側有繃帶鬆脫飄出的布條尾巴，下緣有沙粒。 |
| `chain_seg_water_monkey.png` | `monster_water_monkey` 瀑布水猴 | #69898A／#9EBBB5 | 濕毛的一圈：毛尖往下滴的長毛，兩側掛著綠色水草（#3FA066），外緣幾顆水珠。 |
| `chain_seg_snowball.png` | `monster_snowball` 雪地雪球怪 | #EEF4FA／#C42C27 | 三顆小雪球擠在一起的形狀（外形是三個圓弧凸起），中間一條紅色針織圍巾帶子，兩端垂下流蘇。 |
| `chain_seg_salamander.png` | `monster_salamander` 火山火蜥蜴 | #F05A2F／#F2C254 | 有鱗片的一節：上背一排鋸齒狀背鰭，兩側燃著小火焰，腹側黃色鱗。 |
| `chain_seg_poltergeist.png` | `monster_poltergeist` 城市騷靈 | #8B72D3／#9ECEF3 | 半透明的鬼魂身體（本體 85% 不透明），兩側飄成尾巴狀，上面幾格發亮的藍色小窗格（城市霓虹）。 |

## 2. 二十個章節關主（20 張，新的）

| 檔名 | 對應原圖 | 主色／輔色 | 輪廓和材質 |
|---|---|---|---|
| `chain_seg_fox_lantern.png` | `monster_fox_lantern` 燈籠狐 | #EA681C／#F9CD97 | 一束蓬鬆狐尾（毛尖白色），兩側各掛一顆小紅燈籠（#E53935，發光）。 |
| `chain_seg_nian_lion.png` | `monster_nian_lion` 年獸獅 | #BA190E／#F1B648 | 火紅鬃毛一圈（一撮撮捲毛），中間一條金色鈴鐺串，兩側鬃毛尖往外翻。 |
| `chain_seg_crow_tengu.png` | `monster_crow_tengu` 烏鴉天狗 | #362F38／#B8221A | 黑羽毛疊成的一節（羽毛尖朝下後），兩側羽毛張開，中間一條紅色繩結。 |
| `chain_seg_hen_hut_hag.png` | `monster_hen_hut_hag` 雞腳屋婆婆 | #8E5A3B／#D1A87A | 小木屋的一段：木板牆＋上緣茅草屋簷，兩側下方各一隻黃色雞腳（#E8B23A）。 |
| `chain_seg_antler_king.png` | `monster_antler_king` 鹿角王 | #9C4B19／#ECC38B | 鹿毛的一節（背上白色斑點），兩側長出分岔的小鹿角，角上有小花。 |
| `chain_seg_sea_monk.png` | `monster_sea_monk` 海和尚 | #3C485C／#569EB7 | 濕滑的深色身體，下半部被一圈浪花（白色泡沫＋藍色浪）包住，兩側浪尖捲起。 |
| `chain_seg_tentacle_lord.png` | `monster_tentacle_lord` 觸手領主 | #97418C／#DB84AF | 兩條觸手交纏成的一節，下緣一排粉色吸盤，兩側觸手尖捲起。 |
| `chain_seg_riddle_sphinx.png` | `monster_riddle_sphinx` 謎語獅身 | #E7A015／#2E4E8F | 金色石塊雕成的一節：金藍相間的條紋（像頭巾），兩側方形石雕耳飾。 |
| `chain_seg_smoke_genie.png` | `monster_smoke_genie` 煙燈精靈 | #558FBA／#F1B648 | 一團藍色煙霧（外形是捲曲的雲煙），中間一圈金色手環。 |
| `chain_seg_jackal_envoy.png` | `monster_jackal_envoy` 胡狼使者 | #363430／#CFA741 | 黑色身體，中間一圈寬金色項圈（上面藍色寶石 #2D6CB5），兩側金色護片尖角。 |
| `chain_seg_falls_jiao.png` | `monster_falls_jiao` 瀑布蛟 | #1262A2／#CDBFA8 | 龍鱗的一節：背上藍鱗、腹側米色橫紋，兩側一對金色小鰭（#E0B04A），外緣幾滴水花。 |
| `chain_seg_mist_kelpie.png` | `monster_mist_kelpie` 霧水馬 | #3B80B1／#A6D0DD | 水做的馬鬃：一圈捲成浪花狀的鬃毛，兩側鬃尾往外飄，邊緣半透明水霧。 |
| `chain_seg_icicle_princess.png` | `monster_icicle_princess` 冰柱公主 | #69B6D8／#B0DDEB | 一叢冰晶：外緣是長短不一的冰柱尖，中間平順的冰面，兩側各一根長冰柱。 |
| `chain_seg_ridge_ape.png` | `monster_ridge_ape` 山脊雪猿 | #C2CCD5／#638099 | 一大團白色長毛（蓬鬆的毛邊），兩側毛簇裡露出灰藍色的皮膚（像手肘）。 |
| `chain_seg_frost_wolf.png` | `monster_frost_wolf` 霜狼 | #3A8DC0／#B2DCEB | 冰結的狼毛：背上一排冰晶尖刺，兩側毛尖結冰往後翹。 |
| `chain_seg_flame_djinn.png` | `monster_flame_djinn` 火焰魔神 | #EB6C0B／#F9CB2C | 一圈火焰（外緣是往上竄的火舌），中間是深一點的熔岩色，兩側火焰尾巴。本體不能半透明。 |
| `chain_seg_eight_head_serpent.png` | `monster_eight_head_serpent` 八頭蛇 | #D52F19／#E5B263 | 蛇身一節：背上紅色大鱗片，腹側金黃色橫紋，兩側鱗片邊緣翹起。 |
| `chain_seg_headless_rider.png` | `monster_headless_rider` 無頭騎士 | #274D50／#38B2CB | 深綠色皮革和鐵扣的一節，兩側冒出藍色鬼火（#8ADFE3 發光），下緣一圈排氣管狀的鐵管。 |
| `chain_seg_night_count.png` | `monster_night_count` 夜伯爵 | #4E345D／#911723 | 摺起來的蝙蝠翅膀包成一節（翅膀骨節凸起），兩側翅膀尖，下緣露出紅色披風邊。 |
| `chain_seg_chaos_king.png` | `monster_chaos_king` 混沌王 | #360793／#F6C66C | 一顆宇宙球（深紫裡有小星點），兩側金色小角，外緣一圈淡紫光暈。 |

## 3. 四個副本關主（4 張，新的）

| 檔名 | 對應原圖 | 主色／輔色 | 輪廓和材質 |
|---|---|---|---|
| `chain_seg_dungeon_gold.png` | `dungeon_boss_gold` 金蟾蜍 | #F5BA1F／#AF5D0F | 一疊金幣堆（外形是一枚枚錢幣疊出的凹凸），兩側滑落幾枚金幣，中間平順的大金幣面給數字。 |
| `chain_seg_dungeon_shard.png` | `dungeon_boss_shard` 水晶蟹 | #686CE2／#AEA9EE | 一叢紫色水晶（尖角朝外，大小不一），中間平的晶面，兩側一對小蟹螯殼片。 |
| `chain_seg_dungeon_egg.png` | `dungeon_boss_egg` 偷蛋狐鼬 | #DA8132／#E1B899 | 狐鼬尾巴毛一圈，兩側各抱一顆有斑點的蛋（粉紫色 #D9A6C9），像偷來的蛋。 |
| `chain_seg_dungeon_gear.png` | `dungeon_boss_gear` 熔岩鎧甲 | #2A3243／#F05A2F | 深色鐵甲板一節，甲板縫裡透出橘紅色熔岩光，兩側鉚釘和尖角護片。 |

## 4. 五隻討伐巨獸（5 張，新的；第二階段用同一張）

| 檔名 | 對應原圖 | 主色／輔色 | 輪廓和材質 |
|---|---|---|---|
| `chain_seg_raid_cloud_whale.png` | `raid_boss_cloud_whale` 吞雲巨鯨 | #1E7CBF／#E8EEF5 | 鯨魚的一段：背上藍色、腹側白色橫紋，兩側纏著蓬鬆的白雲團。 |
| `chain_seg_raid_drum_ape.png` | `raid_boss_drum_ape` 雷鼓巨猿 | #223854／#DCA03F | 一面紅色木鼓（#B33A1C）橫放，金色鼓釘一圈，兩側深藍毛簇和小閃電。 |
| `chain_seg_raid_lava_centipede.png` | `raid_boss_lava_centipede` 熔岩百足王 | #2E2D37／#FF6A1F | 黑岩甲殼一節（裂縫透出熔岩光），兩側各三隻尖尖的節足往外伸。 |
| `chain_seg_raid_moss_tortoise.png` | `raid_boss_moss_tortoise` 千年苔龜 | #9C6D09／#89922C | 長滿青苔的龜殼塊，上面小草、小石頭，兩側殼緣有小瀑布水流（#7FC8E8）。 |
| `chain_seg_raid_storm_roc.png` | `raid_boss_storm_roc` 風暴魔鷲 | #54B0A0／#AEE6D1 | 薄荷綠羽毛疊成的一節（羽尖白色），兩側長羽像風刃一樣往外掃。 |

## 5. 特殊節點疊加層（3 張）＋裝備箱（2 張）

特殊怪（鐵甲、護盾、分裂）**不再整節換成固定顏色的圖**，而是「那隻妖怪自己的身體」上面再疊一層，一眼認得出是特殊節點、又不打斷整條身體的配色。

| 檔名 | 畫布 | 說明 |
|---|---|---|
| `seg_overlay_armored.png` | 344×160 透明 | 只有鐵甲的部分：兩條左右橫跨的銀灰色鐵箍（#8C93A0，上緣亮邊），上面 5 顆鉚釘，兩端包住身體的左右邊。其他地方完全透明。中間數字區只能有一條細鐵箍經過。 |
| `seg_overlay_shielded.png` | 344×160 透明 | 只有護盾：沿著外形一圈淺藍色發光邊（#7FD3FF，外亮內淡），上方一道弧形反光。中間 70% 透明（看得到身體）。 |
| `seg_overlay_splitter.png` | 344×160 透明 | 只有裂紋：兩三道從邊緣往中間裂開的橘色發光裂縫（#FF8A2A，裂縫中心亮黃），不要經過中間數字區。 |
| `item_gear_box.png` | 256×256 透明 | 裝備箱：藍色寶箱（和 `item_chest_rare` 同款），箱蓋半開，裡面露出一頂鐵盔的上半部和一點光。 |
| `item_gear_box_epic.png` | 256×256 透明 | 精良裝備箱：紫金寶箱（和 `item_chest_epic` 同款），箱蓋半開，裡面露出有角的紅色頭盔和更亮的光。 |

## 6. 驗收

- 37 張身體全部塗黑並排，剪影分得出來，沒有一張是單純的橢圓。
- 每張和它的妖怪頭並排（程式會拍「頭＋身體」對照圖），顏色、材質看得出是同一隻。
- 手機大小（一節約 120px 寬）時，中間的白色血量數字看得清楚。
- 疊加層蓋在任何一張身體上都看得出「鐵甲／護盾／分裂」，而且看得到底下是哪一隻。
