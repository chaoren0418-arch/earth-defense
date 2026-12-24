# 地球保衛戰聲音第一批（89 檔，真實錄音版）

使用者已認可 v2 真錄音定風格樣本，本批補齊第一批全部：
**音效 81 + 配樂 3 + 環境聲 3 + 結算音樂 2 = 89 檔**（自己加總核對規格表與
`docs/audio_files.json` batch 1 一致）。

全部音色來自 **CC0 真實錄音**：零電子合成、零 AI 生成音樂、零物理建模。
只做剪輯、逐音編排與混音（力度/時值人性化、EQ、limiter、響度）。
逐檔來源見 `SOURCES.csv`（356 行，89 檔全覆蓋，license 全為 CC0）。

已推 `art/skeleton-v1` 分支 `tools/audio_batch1/`（base64 打包，見下方解碼說明）。

## 沿用已認可 v2 樣本（原檔未改，sha256 相同）
`music/battle_forest.ogg`、`music/amb_forest.ogg`、`music/jingle_win.ogg`、
`sfx/chest_open_1.wav`、`sfx/w_bow_light_1~4.wav`（共 8 檔）。
其餘 81 檔為本批新做（音效 76 + 配樂 2 + 環境 2 + 結算 1）。

## 新做配樂 / 環境 / 結算
| 檔 | 長度 | 規格 | 真錄音聲源 |
|---|---|---|---|
| `music/battle_snow.ogg` | 68.57 秒（84 BPM × 24 小節） | OGG 立體聲，−16.0 LUFS，TP −4.7 dBTP，959 KiB | 半速大鼓（第 1、3 拍）、木魚碎拍、小沙鈴、鐘琴、手搖銅鈴、風鈴、大提琴/中提琴長音墊底、小提琴主旋律（近二胡）；前 8 小節鐘琴＋大鼓 → 8 小節小提琴 → 8 小節全進；尾音繞回無縫循環 |
| `music/battle_volcano.ogg` | 48.0 秒（140 BPM × 28 小節） | OGG 立體聲，−16.0 LUFS，TP −6.8 dBTP，843 KiB | 大鼓＋中/低鼓群、第 2/4 拍鐵砧、大鑼、邦哥鼓、大提琴＋低音提琴短弓十六分驅動、長號＋低音號三音動機、高音直笛短句（近嗩吶）；8 小節鼓＋低弦 → 8 小節銅管 → 4 小節心跳鼓 → 8 小節全爆開；無縫循環 |
| `music/amb_snow.ogg` | 40.0 秒 | OGG 立體聲，−26.1 LUFS，480 KiB | Freesound CC0 灌木冷風實地錄音（felix.blume 711106，取與森林不同的段落）＋陣風音量起伏＋三處雪落下踩雪聲，3 秒等功率繞回循環 |
| `music/amb_volcano.ogg` | 40.0 秒 | OGG 立體聲，−26.1 LUFS，479 KiB | 營火噼啪實地錄音（FunWithSound 588401）＋地熱泥漿冒泡（Breviceps 456806）＋冰島地熱泉冒泡（rucisko 343743），泥漿錄音低頻層做地鳴，3 秒繞回循環 |
| `music/jingle_lose.ogg` | 6.0 秒 | OGG 立體聲，−14.0 LUFS，TP −4.5 dBTP，131 KiB | 0 秒悶大鼓＋框鼓 → 大提琴下行四音（A–F–D–B，節奏漸慢）＋撥弦/中提琴 → Dan Tranh 往上勾兩音停在未結束音（「再一次？」） |

## 新做音效（76 檔，WAV PCM16 單聲道 44.1k，峰值 −3 dBFS）
- 介面 8：木魚輕敲（ui_tap×3）、竹響棒＋輕風（ui_tab×2）、厚書蓋上（ui_close）、
  木筒鼓兩下（ui_deny，第二下降三度）、大鼓＋拍子木（ui_start）。
- 購買/養成 7：銅錢倒木櫃台＋木印章（buy×2）、銅錢相碰（coin×3）、
  鐵砧＋Dan Tranh 上行三音（upgrade_ok×2）。
- 寶箱/獎勵 8：鑰匙＋木箱撞擊漸重（chest_shake×3）、吊鈸倒放抽氣→大鼓＋大鑼＋
  箏刮奏＋風鈴＋銅錢（chest_open_epic）、Dan Tranh 五聲音階上行四音（reward_pop×4）。
- 武器 15：薄鐵片旋轉劃風（w_throw_star×4）、刀刃劃風（w_blade_light×4）、
  長刀出鞘→一刀（w_blade_draw×2）、大鼓＋落石碎石（w_quake×2）、
  真火點燃呼聲＋火把（w_staff_fire×3，kingsrow/ldezem 實錄）。
- 寵物 9：火柴點燃（pet_fire×3，三位錄音者）、水花＋水泡（pet_water×3）、
  乾樹枝折斷＋手搖鈴高頻（pet_thunder×3）。
- 命中/打倒 22：厚布袋悶響（hit_pierce×4）、刀切瓜菜＋劃風（hit_slash×4）、
  水泡＋指鈸（hit_magic×4）、刀劍互擊＋小框鼓（hit_crit×3）、
  真鞭炮＋大鼓＋碎石（explode×3，LukaCafuka 實錄）、拔木塞＋布包＋木筒鼓（kill×4）、
  木箱裂開＋銅錢＋小鈸（kill_chest）、大鼓兩下＋大鑼＋長風（boss_kill）。
- 戰鬥事件 5：拍子木兩下＋大鼓（battle_start）、大鼓慢兩下＋吊鈸滾奏＋低鳴
  （boss_warn）、厚紙牌三連甩＋風鈴（card_open）、紙牌拍桌＋箏兩音（card_pick）、
  吸氣（劃風倒放）→真火衝出＋大鼓（cskill_fire）。

## 試聽 preview/（m4a AAC 192 kbps，共 13 檔）
聲音間隔 0.6 秒（01、00 依遊戲時序）。
- `00_模擬戰鬥.m4a` 30 秒：森林配樂＋環境＋開戰、弓箭/命中/打倒/暴擊、選卡、
  火球＋鞭炮、雙刀＋火寵、寶箱三晃→開箱→獎勵四格→銅錢，像真的在玩。
- `01_開寶箱.m4a`：寶箱晃三下（0/0.28/0.56 秒）→ 0.95 秒開箱 → 獎勵四格 → 史詩寶箱。
- `02_介面.m4a`：ui_tap×3、ui_tab×2、ui_close、ui_deny、ui_start。
- `03_購買和升級.m4a`：buy×2、coin×3、upgrade_ok×2。
- `04_武器.m4a`：弓×4、飛鏢×4、雙刀×4、居合×2、巨杵×2、火杖×3、弓連射 8 發。
- `05_寵物.m4a`：火×3、水×3、雷×3。
- `06_命中和打倒.m4a`：穿刺×4、斬擊×4、魔法×4、暴擊×3、爆炸×3、打倒×4、寶箱怪、關主。
- `07_戰鬥事件.m4a`：開戰、關主警告、翻卡、選卡、烈焰彈。
- `08_森林.m4a` / `09_雪地.m4a` / `10_火山.m4a`：配樂＋環境照遊戲比例混好，播一輪半聽循環接點。
- `11_通關.m4a` / `12_失守.m4a`：4 秒戰鬥音樂淡出接結算音樂，聽銜接。

## 授權（逐檔見 SOURCES.csv）
2026-12-24 逐庫/逐頁驗證，全部 CC0：
- VCSL、VSCO-2-CE：GitHub LICENSE 為 CC0 1.0（真樂器逐音錄音）。
- lavenderdotpet/CC0-Public-Domain-Sounds：LICENSE 為 CC0 1.0，只用規格允許的
  `kenney_rpgaudio`、`kenney_impactsounds`、`80-CC0-RPG-SFX`、`100-CC0-wood-metal-SFX`、
  `40-cc0-water-splash-slime-sfx`、`75-cc0-breaking-falling-hit-sfx`、
  `Micro Pack - Organic Wooshes`、`Micro Pack - Kitchen Knives`。
  未用 retro/digital/sci-fi/synth/arcade 類資料夾與 `warfork-cc0`；也未用來源不明的
  `spell_fire_*`（無法確認是真錄音，改用 Freesound 真火實錄）。
- Freesound 逐頁確認 Creative Commons 0：真火 kingsrow（181577/181578）、
  火把/火柴 ldezem（386379/386201）、火柴 Fission9（464052）、kingsrow（181581）、
  鞭炮 LukaCafuka（750677–750679）、營火 FunWithSound（588401）、
  地熱泥漿 Breviceps（456806）、地熱泉 rucisko（343743）、木塞 mfearnley（434143）、
  HenKonen（757257）、冷風 felix.blume（711106），及 v2 已驗的鳥鳴/溪流/弓弦。
  註：Freesound 原始檔需登入下載，本批取官方 HQ preview（同一 CC0 錄音）；
  正式量產前建議登入取得原始 WAV 再換版。

## 缺席 / 替代
**無缺席項目**：89 檔全數完成，沒有用合成音充數。
樂器/聲源本體以近似真錄音替代（皆為真實錄音，非合成）：
- 太鼓 → 大鼓＋框鼓/中低鼓（真鼓皮）；古箏 → Dan Tranh 越南箏（含真刮奏）；
  竹笛 → 巴洛克直笛；二胡 → 小提琴；嗩吶 → 高音直笛短音；法螺 → 迪吉里杜管低鳴。
- 岩漿冒泡 → 地熱泥漿/溫泉冒泡實錄；地鳴 → 同一泥漿錄音的低頻層（未用雷聲：
  候選雷雨錄音授權頁未明示 CC0，故不用）。
- 靜電 → 乾樹枝折斷＋手搖鈴高頻；切西瓜/高麗菜 → 刀切錄音；
  箭插稻草靶 → 厚布袋悶響；魔法氣爆 → 水泡破裂＋指鈸。
- 編輯手法揭露：ui_deny 第二下為同一木筒鼓錄音播放速率降三度；
  chest_open_epic 開頭抽氣為真吊鈸錄音倒放；cskill_fire 吸氣為真劃風錄音倒放。

## 驗收
`tools/sfx/check_audio.py <本資料夾> --batch 1`（feature/audio-redesign 原程式）：
**檢查 89 個檔，0 個錯誤、0 個提醒。**
（本機缺 soundfile 套件，以 ffmpeg 相容層執行原程式，未改其檢查邏輯。）
`manifest.json` 含 89 檔 path/sha256/bytes/seconds/sample_rate/channels。
重建：`build_batch1.py`（素材下載清單與混音；素材快取在 hidden_files 工作區）。

## 解碼（Claude 整合用）
- 正式檔：`sfx/*.wav.b64`、`music/*.ogg.b64` —— 去掉 `.b64` 後綴、base64 解碼即原檔，
  以 `manifest.json` 的 `files`（89 筆）驗 sha256/bytes。
- 試聽：`preview/*.m4a.b64` 同法解碼，驗 `manifest.json` 的 `preview`（13 筆）。
  例外：`preview/09_雪地.m4a` 的 base64 超過單包上限，拆成
  `09_雪地.m4a.b64.part1` + `.part2`，**依序串接後**再 base64 解碼。
- `SOURCES.csv`：逐檔來源與授權（全 CC0）。`build_batch1.py` 未推（本機重建用）。
