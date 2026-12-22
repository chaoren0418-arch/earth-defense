# 第十二批美術 art_batch12（67 張）

base64 打包：每檔 `<檔名>.b64` 解碼即原檔，請以 manifest.json 的 sha256 / bytes / 尺寸驗證。

## 格式說明
- 背景 9 張：1080×1920 WebP q88 不透明（bg_dungeon_* x4、raid_bg_* x5）。
- 其他 58 張：依規格共同規則「PNG 或 WebP 品質 90 以上」，交 WebP q92（副檔名 .webp），避免 PNG 總量約 16MB。manifest 的 source_file 記錄原 PNG 檔名對照。
- 本版為去背修正版：清除生成圖光暈造成的局部粉白殘留與紫邊，深色底驗證過，使用者已批准。

## 清單分類（67 = D11 + A10 + B11 + C3 + E8 + F24）
- D 按鈕狀態 11：ui_button_{primary,confirm,yellow,secondary,danger,selected}_pressed、ui_button_disabled、ui_badge_dot、ui_claim_glow、fx_button_shine、ui_lock
- A 獲得演出 10：reward_ribbon、reward_rays、reward_sparkle、reward_slot_{green,blue,red,purple,gold}、fx_coin_burst、fx_gem_burst
- B 開寶箱/抽卡 11：chest_open_{common,rare,epic,progress}、fx_chest_pillar_{green,blue,red,purple,gold}、fx_chest_monster_burst、gacha_portal
- C 孵蛋 3：egg_hatch_{common,rare}、fx_hatch_shell
- E 副本 8：bg_dungeon_{gold,shard,egg,gear}、dungeon_boss_{gold,shard,egg,gear}
- F 討伐巨獸 24：raid_boss_{lava_centipede,cloud_whale,storm_roc,drum_ape,moss_tortoise} 各正常+_p2 二階段、raid_bg_* x5、raid_skill_* x5、raid_banner、raid_medal_{1,2,3}

## 已知小出入（使用者已看過預覽批准）
1. reward_rays 為多道細放射星芒，非規格 12 道寬窄交錯光束。
2. 部分光暈殘留淡暖粉邊。
3. 寶箱/蛋主體略小於規格建議（光暈佔框），位置對齊。
4. 金色 slot 內部偏橄欖深金、紅色偏深棕紅，邊框色正確。
5. 鐵砧巨像（dungeon_boss_gear）肚子熔岩紋，HP 數字對比可能較弱；其餘關主暗區可放數字。
6. 吞雲巨鯨偏側面朝右非完全正面；熔岩百足王盤捲圓環姿勢；巨獸肚子暗區大致具備。
7. 背景中央乾淨低對比；蛋副本下方草地偏亮綠、雲海背景下方為雲海。
8. fx_button_shine 為細斜光帶，比規格寬光帶窄。
9. fx_chest_monster_burst 第 4 幀為淡出幀，金卡在深底偏灰是淡出 alpha 效果，非白底殘留。
