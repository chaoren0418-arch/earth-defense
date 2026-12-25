# 第二批第 2 包：武器 68 檔 + hit_pierce_1~4 重做

## 內容核對

- `sfx/` 共 **72 檔**：`audio_files.json` 中 batch=2 且 `sfx/w_` 開頭 68 檔（27 種）+ 第一批重做 `hit_pierce_1~4`（同檔名取代，≤110ms）。逐檔長度均 ≤ 該檔 `max_ms`（見下表）。
- 技術：WAV PCM16、44.1kHz、單聲道、峰值 −3 dBFS、單檔 ≤250KB（最大約 113KB，w_staff_sun_1）、開頭 10ms 內出聲、結尾 5ms 低於 −40dB。
- 驗收：`check_audio.py pack2 --batch 2 --only w_` → **檢查 68 個檔，0 個錯誤**（無提醒）；`--batch 1 --only hit_pierce` → **檢查 4 個檔，0 個錯誤**。
- 製作：`build_pack2.py`（沿用第一批 registry/快取方法；第一批快取唯讀共用，新素材下載至自建 work 目錄）。`manifest.json`、`SOURCES.csv`（254 行來源）隨包。未推 GitHub。

## 鐵則與授權

- 全部真實錄音、CC0：VCSL、VSCO-2-CE、規格允許的 CC0 包（kenney_rpgaudio、kenney_impactsounds、100-CC0-wood-metal-SFX、80-CC0-RPG-SFX、Micro Pack - Organic Wooshes、Micro Pack - Kitchen Knives、75-cc0-breaking-falling-hit-sfx），以及 Freesound CC0。零電子合成、零 AI 生成、零物理建模；只做剪輯、疊加、EQ/濾波、包絡、峰值正規化。
- 變化版為同物再做一次：不同錄音檔（round-robin/不同力度）或同一長錄音的不同段落，未用複製改音高充數。
- 新 Freesound 錄音已於 2026-12-26 以 browser.open 開原始頁核對 Creative Commons 0，編號如下（取用官方 HQ preview，同一錄音）：
  - 620529 Rvgerxini「Loud Thunder sounds.」→ w_hammer_thunder、w_staff_thunder
  - 422621 / 422625 Aurelon「Breaking ice」→ w_blade_ice、w_ice_spear
  - 316682 Alex_hears_things「sparkler_fuse_nm」→ w_staff_burst、w_blade_thunder
  - 655669 shaunre「Super strong gust of wind」→ w_wind_halberd、w_throw_gourd、w_staff_meteor
  - 389590 Jofae「Swing Woosh」（真牛皮鞭）→ w_whip_crack；361470 Jofae「Crow Caw」→ w_staff_bird
  - 611106 5ro4「pigeon flying wing whistle」→ w_staff_bird；189317 qubodup「Ice Water」→ w_ice_spear
- 依規格 6.3，第二批新 Freesound 錄音需附授權頁截圖：本包無法截圖，請交件時補上以上 9 個編號的截圖（標題、作者、編號、Creative Commons 0）。

## 替代說明（無缺席，72 檔全交）

- 大弓/弩弦：以 Strumstick 低音撥弦 + 木卡榫/claves + 劃風疊出弓弦彈性與機括，無真弓弦錄音可用（第一批弓聲為 Freesound 弓錄音，本包未重用以免與輕弓混淆）。
- 銅缽（w_bow_holy、w_staff_holy）：以金屬鍋輕敲、尼泊爾手鈴、沾水摩擦玻璃杯緣（VCSL Wine Glasses）替代銅缽泛音；聖光法杖刻意柔亮、不像雷射。
- 散花飛袋小石子沙沙：海浪鼓內小珠滾動 + 小皮包摩擦。千針囊：卡巴薩珠串 + 鑰匙金屬細聲。
- 葫蘆吸風/隕石呼嘯/龍捲：真強風錄音段落倒放/漸強包絡 + 布料劃風（規格允許風聲倒放）。
- 雷霆神錘/雷雲法杖：同一真雷錄音不同段落，神錘取近雷爆點、雷雲取遠段低通滾動。
- hit_pierce 重做：保留第一批厚布袋「噗」（impactSoft/impactPunch + 布料），疊乾樹枝折斷（高通 800Hz）+ 短刀刮擦（高通 1000Hz）+ claves，800Hz–3kHz 真實聲源補手機喇叭。

## 手機喇叭量測（逐檔）

量法：4 階 Butterworth 高通濾掉 400Hz 以下，取原檔最大聲 50ms 窗（5ms 步進），比較同一窗濾波前後 RMS，差值即下表「400Hz 以下濾掉後變化」。規格：武器 ≥ −8dB、hit_pierce ≥ −6dB。**72 檔全數通過**（最差 w_staff_sun_1 −7.56dB；hit_pierce 最差 −5.22dB）。低沉聲均疊 500Hz–3kHz 真實聲源（拍子木、claves、木裂、碎石、刮擦等）；少數檔另以同混音的 500Hz–3kHz 帶通副本做 EQ 補強（下表 EQ 欄 >0 者，仍為真錄音本身的 EQ，非合成）。

| 檔名 | 長度 ms | max_ms | 400Hz以下濾掉後變化 dB | EQ補強 |
|---|---|---|---|---|
| w_bow_heavy_1.wav | 410 | 420 | -3.94 | — |
| w_bow_heavy_2.wav | 410 | 420 | -0.82 | — |
| w_xbow_light_1.wav | 100 | 110 | -0.00 | — |
| w_xbow_light_2.wav | 100 | 110 | -0.00 | — |
| w_xbow_light_3.wav | 100 | 110 | -0.00 | — |
| w_xbow_light_4.wav | 100 | 110 | -0.01 | — |
| w_xbow_heavy_1.wav | 270 | 280 | -1.24 | — |
| w_xbow_heavy_2.wav | 270 | 280 | -3.45 | — |
| w_xbow_heavy_3.wav | 270 | 280 | -4.40 | — |
| w_bow_holy_1.wav | 680 | 700 | -0.70 | — |
| w_bow_holy_2.wav | 680 | 700 | -0.15 | — |
| w_throw_needle_1.wav | 170 | 180 | -0.03 | — |
| w_throw_needle_2.wav | 170 | 180 | -0.06 | — |
| w_throw_needle_3.wav | 170 | 180 | -0.01 | — |
| w_throw_kunai_1.wav | 125 | 130 | -0.43 | — |
| w_throw_kunai_2.wav | 125 | 130 | -0.26 | — |
| w_throw_kunai_3.wav | 125 | 130 | -1.67 | — |
| w_throw_kunai_4.wav | 125 | 130 | -0.15 | — |
| w_throw_spear_1.wav | 330 | 340 | -0.40 | — |
| w_throw_spear_2.wav | 330 | 340 | -0.16 | — |
| w_throw_spear_3.wav | 330 | 340 | -0.19 | — |
| w_throw_bag_1.wav | 290 | 300 | -2.08 | — |
| w_throw_bag_2.wav | 290 | 300 | -0.39 | — |
| w_throw_wheel_1.wav | 510 | 520 | -6.45 | 0.5 |
| w_throw_wheel_2.wav | 510 | 520 | -0.56 | — |
| w_throw_gourd_1.wav | 880 | 900 | -1.64 | — |
| w_blade_wave_1.wav | 370 | 380 | -0.02 | — |
| w_blade_wave_2.wav | 370 | 380 | -0.18 | — |
| w_blade_wave_3.wav | 370 | 380 | -0.32 | — |
| w_blade_ice_1.wav | 165 | 170 | -0.10 | — |
| w_blade_ice_2.wav | 165 | 170 | -0.08 | — |
| w_blade_ice_3.wav | 165 | 170 | -0.13 | — |
| w_blade_ice_4.wav | 165 | 170 | -0.09 | — |
| w_blade_thunder_1.wav | 330 | 340 | 0.00 | — |
| w_blade_thunder_2.wav | 330 | 340 | -0.21 | — |
| w_blade_thunder_3.wav | 330 | 340 | -0.36 | — |
| w_blade_rain_1.wav | 680 | 700 | -0.12 | — |
| w_blade_rain_2.wav | 680 | 700 | -0.10 | — |
| w_spear_thrust_1.wav | 195 | 200 | -6.85 | 1.0 |
| w_spear_thrust_2.wav | 195 | 200 | -2.44 | — |
| w_spear_thrust_3.wav | 195 | 200 | -7.06 | — |
| w_spear_thrust_4.wav | 195 | 200 | -1.43 | — |
| w_axe_swing_1.wav | 330 | 340 | -5.97 | 1.0 |
| w_axe_swing_2.wav | 330 | 340 | -5.22 | — |
| w_axe_swing_3.wav | 330 | 340 | -3.70 | — |
| w_whip_crack_1.wav | 370 | 380 | -1.75 | — |
| w_whip_crack_2.wav | 370 | 380 | -1.14 | — |
| w_scythe_sweep_1.wav | 730 | 750 | -1.78 | — |
| w_scythe_sweep_2.wav | 730 | 750 | -0.68 | — |
| w_ice_spear_1.wav | 880 | 900 | -0.00 | — |
| w_ice_spear_2.wav | 880 | 900 | -0.05 | — |
| w_wind_halberd_1.wav | 880 | 900 | -0.80 | — |
| w_wind_halberd_2.wav | 880 | 900 | -0.81 | — |
| w_hammer_thunder_1.wav | 830 | 850 | -4.14 | — |
| w_hammer_thunder_2.wav | 830 | 850 | -3.58 | — |
| w_staff_burst_1.wav | 410 | 420 | -5.19 | — |
| w_staff_burst_2.wav | 410 | 420 | -5.41 | — |
| w_staff_burst_3.wav | 410 | 420 | -3.61 | — |
| w_staff_thunder_1.wav | 780 | 800 | -2.83 | — |
| w_staff_thunder_2.wav | 780 | 800 | -0.00 | 1.6 |
| w_staff_holy_1.wav | 125 | 130 | -0.10 | — |
| w_staff_holy_2.wav | 125 | 130 | -0.05 | — |
| w_staff_holy_3.wav | 125 | 130 | 0.01 | — |
| w_staff_holy_4.wav | 125 | 130 | 0.00 | — |
| w_staff_bird_1.wav | 680 | 700 | -0.46 | — |
| w_staff_bird_2.wav | 680 | 700 | -0.82 | — |
| w_staff_sun_1.wav | 1280 | 1300 | -7.56 | — |
| w_staff_meteor_1.wav | 980 | 1000 | -0.70 | — |
| hit_pierce_1.wav | 105 | 110 | -4.76 | 1.6 |
| hit_pierce_2.wav | 105 | 110 | -4.18 | 2.4 |
| hit_pierce_3.wav | 105 | 110 | -5.18 | 2.4 |
| hit_pierce_4.wav | 105 | 110 | -5.22 | 1.6 |

## 試聽 preview/（m4a AAC 192kbps，聲音間隔 0.6 秒）

- `01_弓弩.m4a`（9.4s）：0.0s w_bow_heavy_1、1.0s w_bow_heavy_2、2.0s w_xbow_light_1、2.7s w_xbow_light_2、3.4s w_xbow_light_3、4.1s w_xbow_light_4、4.8s w_xbow_heavy_1、5.7s w_xbow_heavy_2、6.6s w_xbow_heavy_3、7.4s w_bow_holy_1、8.7s w_bow_holy_2
- `02_暗器.m4a`（12.9s）：0.0s w_throw_needle_1、0.8s w_throw_needle_2、1.5s w_throw_needle_3、2.3s w_throw_kunai_1、3.0s w_throw_kunai_2、3.8s w_throw_kunai_3、4.5s w_throw_kunai_4、5.2s w_throw_spear_1、6.1s w_throw_spear_2、7.1s w_throw_spear_3、8.0s w_throw_bag_1、8.9s w_throw_bag_2、9.8s w_throw_wheel_1、10.9s w_throw_wheel_2、12.0s w_throw_gourd_1
- `03_刀劍長兵.m4a`（21.3s）：0.0s w_blade_wave_1、1.0s w_blade_wave_2、1.9s w_blade_wave_3、2.9s w_blade_ice_1、3.7s w_blade_ice_2、4.4s w_blade_ice_3、5.2s w_blade_ice_4、6.0s w_blade_thunder_1、6.9s w_blade_thunder_2、7.8s w_blade_thunder_3、8.8s w_blade_rain_1、10.0s w_blade_rain_2、11.3s w_spear_thrust_1、12.1s w_spear_thrust_2、12.9s w_spear_thrust_3、13.7s w_spear_thrust_4、14.5s w_axe_swing_1、15.4s w_axe_swing_2、16.4s w_axe_swing_3、17.3s w_whip_crack_1、18.3s w_whip_crack_2、19.2s w_scythe_sweep_1、20.6s w_scythe_sweep_2
- `04_冰風雷法杖.m4a`（22.9s）：0.0s w_ice_spear_1、1.5s w_ice_spear_2、3.0s w_wind_halberd_1、4.4s w_wind_halberd_2、5.9s w_hammer_thunder_1、7.3s w_hammer_thunder_2、8.8s w_staff_burst_1、9.8s w_staff_burst_2、10.8s w_staff_burst_3、11.8s w_staff_thunder_1、13.2s w_staff_thunder_2、14.6s w_staff_holy_1、15.3s w_staff_holy_2、16.0s w_staff_holy_3、16.7s w_staff_holy_4、17.5s w_staff_bird_1、18.8s w_staff_bird_2、20.0s w_staff_sun_1、21.9s w_staff_meteor_1
- `05_hit_pierce重做.m4a`（2.2s；2.8s 起連射示範（w_xbow_light 與 hit_pierce 交替，0.28s 一發，共 10 發））：0.0s hit_pierce_1、0.7s hit_pierce_2、1.4s hit_pierce_3、2.1s hit_pierce_4
