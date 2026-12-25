# 地球保衛戰聲音第二批第3包（47檔 + loading 音量拉平版）

製作日期：2026-12-26。未推 GitHub，僅產出於本資料夾。

## 清單核對

`audio_files.json` 共221筆；batch2 共132筆（sfx115、music10、ambience7）。
本包 = batch2 sfx 中非 `w_` 開頭者，正好 **47檔**（`w_` 開頭68檔屬其他包），分類吻合：
介面5（ui_open/toggle/page/equip×2）、購買養成5（claim/star_up/merge_ok/salvage/refresh）、
寶箱孵蛋8（chest_open_rare/gacha_portal/reward_rare/egg_crack×3/egg_hatch/weapon_get）、
寵物6（pet_wind×3/pet_earth×3）、命中7（hit_rock×3/vortex/thunder×3）、
戰鬥事件14（danger/enrage/surge/evolve/cskill_ready/cskill_water/wind/earth/thunder/
raid_lava_centipede/cloud_whale/storm_roc/drum_ape/moss_tortoise）、復活2（revive_offer/revive_ok）。
另加 `music/loading.ogg` 音量拉平版（規格6.2）。

## 鐵則與來源

全部真錄音、逐檔 CC0，零電子合成、零AI、零建模；無缺席，47檔全數有真錄音來源。
來源逐層列於 `SOURCES.csv`（233列，涵蓋48個產出檔，license 全 CC0）。
沿用第一批 registry/快取（VCSL、VSCO-2-CE 與規格允許的 CC0 pack）；
新增 Freesound CC0 均已於原始頁核對授權並記錄編號：近距離乾雷 cognito perceptu
536900/536903/721072、蛋殼 Anthousai 336615/336625/336614、雛鳥 jsbarrett 200331、
紅尾鵟 1888software 575524、碎冰 Aurelon 422619、銅缽 Coleco 59158、
海浪 SecureSubset 817075、鯨魚 KEVOY 82325、風 felix.blume 711106。

替代/揭露：
- refresh_1 竹簾：找不到可用竹風鈴 CC0（候選頁面404），以刮瓜+卡巴薩+劃風替代。
- enrage_1 低吼：以迪吉里杜管短吠替代（可愛版、不恐怖）。
- raid_storm_roc_1 鷹鳴實為紅尾鵟叫聲（真錄音）。
- 海浪/鯨魚：Freesound 原檔過大或 preview 不可得，改用公開 repo 鏡像檔，
  其 CREDITS 註明源自上述 CC0 錄音（SOURCES 已揭露）。
- raid_moss_tortoise_1 木吱聲/刮瓜/碎岩播放速率放慢、gacha_portal_1 劃風倒放、
  loading 拇指琴/Dan Tranh C#/D#/G# 升1半音，均寫入 SOURCES edit 欄。

## 技術規格與驗收

WAV PCM16、44.1kHz單聲道、峰值 −3dBFS±1、≤250KB、長度不超 max_ms、
開頭第一聲≤10ms、結尾最後5ms低於−40dB。
`check_audio.py --batch 2`（以本包47 sfx + loading 過濾清單執行）：
**檢查48個檔，0個錯誤**（含格式/長度/峰值/開頭/結尾/循環接縫/變化版不同檔/manifest sha256/SOURCES授權欄）。

手機喇叭（規格6.1）：低沉聲疊500Hz–3kHz真實聲源層（木擊/拍板/爆竹/木裂等）；
濾掉400Hz以下（4階高通）後最響50ms RMS 損失逐檔量測如下，**47檔全數 ≤8dB**（最差 revive_ok_1 −7.25dB）。

| 檔名 | 分類 | 秒數 | 濾400Hz以下最響50ms損失(dB) |
|---|---|---:|---:|
| ui_open_1.wav | 介面 | 0.26 | -0.00 |
| ui_toggle_1.wav | 介面 | 0.11 | -0.13 |
| ui_page_1.wav | 介面 | 0.15 | -0.12 |
| ui_equip_1.wav | 介面 | 0.24 | -0.08 |
| ui_equip_2.wav | 介面 | 0.24 | -0.29 |
| claim_1.wav | 購買養成 | 0.46 | -0.00 |
| star_up_1.wav | 購買養成 | 1.05 | -0.12 |
| merge_ok_1.wav | 購買養成 | 0.82 | -0.05 |
| salvage_1.wav | 購買養成 | 0.40 | -0.34 |
| refresh_1.wav | 購買養成 | 0.40 | -0.15 |
| chest_open_rare_1.wav | 寶箱孵蛋 | 1.55 | -4.49 |
| gacha_portal_1.wav | 寶箱孵蛋 | 0.88 | -0.19 |
| reward_rare_1.wav | 寶箱孵蛋 | 0.78 | -0.04 |
| egg_crack_1.wav | 寶箱孵蛋 | 0.19 | -0.01 |
| egg_crack_2.wav | 寶箱孵蛋 | 0.19 | -0.01 |
| egg_crack_3.wav | 寶箱孵蛋 | 0.19 | -0.00 |
| egg_hatch_1.wav | 寶箱孵蛋 | 1.35 | 0.00 |
| weapon_get_1.wav | 寶箱孵蛋 | 1.65 | -5.25 |
| pet_wind_1.wav | 寵物 | 0.26 | -0.17 |
| pet_wind_2.wav | 寵物 | 0.26 | -1.75 |
| pet_wind_3.wav | 寵物 | 0.26 | -0.06 |
| pet_earth_1.wav | 寵物 | 0.24 | -4.48 |
| pet_earth_2.wav | 寵物 | 0.24 | -0.01 |
| pet_earth_3.wav | 寵物 | 0.24 | -0.00 |
| hit_rock_1.wav | 命中 | 0.12 | -2.46 |
| hit_rock_2.wav | 命中 | 0.12 | -2.16 |
| hit_rock_3.wav | 命中 | 0.12 | -1.59 |
| vortex_1.wav | 命中 | 1.55 | -4.73 |
| thunder_1.wav | 命中 | 0.68 | -5.44 |
| thunder_2.wav | 命中 | 0.68 | -5.18 |
| thunder_3.wav | 命中 | 0.68 | -6.24 |
| danger_1.wav | 戰鬥事件 | 0.46 | -6.22 |
| enrage_1.wav | 戰鬥事件 | 1.25 | -4.43 |
| surge_1.wav | 戰鬥事件 | 0.82 | -6.85 |
| evolve_1.wav | 戰鬥事件 | 1.15 | -6.75 |
| cskill_ready_1.wav | 戰鬥事件 | 0.46 | -0.02 |
| cskill_water_1.wav | 戰鬥事件 | 1.55 | -3.96 |
| cskill_wind_1.wav | 戰鬥事件 | 1.25 | -0.04 |
| cskill_earth_1.wav | 戰鬥事件 | 1.85 | -6.13 |
| cskill_thunder_1.wav | 戰鬥事件 | 1.65 | -6.27 |
| raid_lava_centipede_1.wav | 戰鬥事件 | 1.65 | -6.17 |
| raid_cloud_whale_1.wav | 戰鬥事件 | 1.85 | -5.07 |
| raid_storm_roc_1.wav | 戰鬥事件 | 1.65 | -0.00 |
| raid_drum_ape_1.wav | 戰鬥事件 | 1.65 | -6.18 |
| raid_moss_tortoise_1.wav | 戰鬥事件 | 1.85 | -0.02 |
| revive_offer_1.wav | 復活 | 1.25 | -4.13 |
| revive_ok_1.wav | 復活 | 1.85 | -7.25 |

## loading.ogg 音量拉平（規格6.2）

原版每4秒平均音量差達15.8dB（大提琴長音每4小節只觸發一次、衰減後留空洞）。
修正：樂器與旋律不變（拇指琴動機、木魚脈衝、Dan Tranh 刮奏、風鈴同原版），
大提琴改每小節重觸發（同根音 D/A/Bm/G 輪替）、加 Strumstick 輕刷填補，
再做每4秒 RMS 向中位數的包絡校正（上限±3dB、循環平滑）。
新版：53.333s、−15.99 LUFS、真峰值 −1.49dBTP、832KiB、無縫循環；
完整4秒窗範圍差 **2.83dB**（規格 ≤6dB）。

每4秒 RMS（dBFS，同一量測法）：

| 時段 | 原版 | 拉平版 |
|---|---:|---:|
| 0–4s | -15.47 | -18.55 |
| 4–8s | -16.03 | -19.00 |
| 8–12s | -30.73 | -18.86 |
| 12–16s | -20.99 | -17.99 |
| 16–20s | -22.36 | -20.82 |
| 20–24s | -23.01 | -19.56 |
| 24–28s | -23.00 | -18.64 |
| 28–32s | -21.41 | -18.88 |
| 32–36s | -23.45 | -19.23 |
| 36–40s | -31.28 | -19.97 |
| 40–44s | -18.24 | -18.75 |
| 44–48s | -18.07 | -19.71 |
| 48–52s | -27.95 | -20.26 |
| 52–53.33s（末段） | -32.38 | -19.43 |

## 試聽（preview/，AAC 192kbps，檔間0.6s）

- 01_介面.m4a（3.4s）、02_購買養成.m4a（5.5s）、03_寶箱孵蛋.m4a（11.0s）、
  04_寵物.m4a（4.5s）、05_命中.m4a（7.5s）、06_戰鬥事件.m4a（26.9s）、
  07_復活.m4a（3.7s）、08_loading試聽.m4a（80.0s，1.5圈聽接縫）

## 產出

- `sfx/*.wav` 47檔、`music/loading.ogg`、`SOURCES.csv`、`manifest.json`（48筆）
- `preview/*.m4a` 8檔、`build_pack3.py`（自足，含 field recording 選段起點）
