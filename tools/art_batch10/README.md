# 第十批美術 art_batch10（48 張）

base64 打包：每檔 `<檔名>.b64` 解碼即原檔，請以 manifest.json 的 sha256 / bytes / 尺寸驗證。
preview_equip_gloves_boots.webp 為預覽圖，未包含在本批。

## 清單分類
- 元素小圖示 elem_* (128x128) x5：elem_earth.png, elem_fire.png, elem_thunder.png, elem_water.png, elem_wind.png
- 裝備 equip_* armor/boots/gloves/helmet x5色 (256x256) x20：equip_armor_blue.png, equip_armor_gold.png, equip_armor_green.png, equip_armor_purple.png, equip_armor_red.png, equip_boots_blue.png, equip_boots_gold.png, equip_boots_green.png, equip_boots_purple.png, equip_boots_red.png, equip_gloves_blue.png, equip_gloves_gold.png, equip_gloves_green.png, equip_gloves_purple.png, equip_gloves_red.png, equip_helmet_blue.png, equip_helmet_gold.png, equip_helmet_green.png, equip_helmet_purple.png, equip_helmet_red.png
- 技能樹UI skill_auto/skill_button_frame/skill_kind_*/skill_link/skill_node_*/skill_point x12：skill_auto.png, skill_button_frame.png, skill_kind_cooldown.png, skill_kind_effect.png, skill_kind_pet.png, skill_kind_weapon.png, skill_link.png, skill_node_center.png, skill_node_lit.png, skill_node_locked.png, skill_node_ready.png, skill_point.png
- 技能圖示 skill_{earth,fire,thunder,water,wind} (256x256) x5：skill_earth.png, skill_fire.png, skill_thunder.png, skill_water.png, skill_wind.png
- 技能特效 skillfx_* x5：skillfx_earth.png, skillfx_fire.png, skillfx_thunder.png, skillfx_water.png, skillfx_wind.png
- 技能樹背景 skilltree_bg.webp (1080x1920) x1：skilltree_bg.webp

## 已知小出入
- skill_wind 為旋渦形，非月牙形。
- skill_fire 為火焰形。
- 節點框洞徑 99/97（skill_node_* 內洞直徑約 99/97 px）。
- equip_helmet_green 略偏 3/4 視角。
- 特效 PNG 偏大（skillfx_* 約 219-431KB），若需 WebP 版請告知。
