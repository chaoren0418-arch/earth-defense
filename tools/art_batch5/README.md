# 第五批美術 WebP 版（莫那魯道交付，REN 已核准預覽）

共 96 張，WebP q85，base64 打包（.b64），檔名照 docs/ART_BATCH5.md（副檔名 .webp）。
還原：依 manifest.json 把每個 .b64 解碼到對應 path，sha256 驗證，放入 assets/art/。

清單：
- 冷兵器/法杖武器圖示 43 把，256x256 透明（7 把沿用舊圖未重交）。
- 攻擊特效 22 種（proj_*），尺寸照規格，飛行方向朝上。
- 妖怪 28 隻：地區小妖怪 8 隻 256x256、章節關主 20 隻 384x384，身體中心已壓暗供白色 HP 數字。
- 造型重畫 3 套（skin_commander_f 短弓、skin_cadet 木劍、skin_musketeer 細劍），512x512，腳底中心 (256,480)。

修正預覽出入：怪物中心壓暗、weapon_axe/proj_axe 單刃、weapon_singularity 改葫蘆造型、法杖順序對齊清單。
提醒：第四批 10 造型/5 卡框/2 圖示已在 tools/art_batch4/（commit a5de812），請直接取用，無需重畫。
骨架模組保留原則不變（第三批 skeleton/ 與 actions/ 勿刪）。

## 2026-12-20 重畫修正（Issue #10 Claude 審圖回饋）
以下 3 張已重畫並覆蓋同名 .b64，manifest.json 對應 sha256/bytes 已更新，請重新取用這 3 張：
- weapon_axe.webp（256x256）：斧頭與斧柄完整連接、單刃。
- monster_chaos_king.webp（384x384）：實心星空身體＋臉＋金角＋背後光環，中心壓暗供白色 HP。
- proj_scythe.webp（220x220）：一整塊連通的旋轉鐮刀刃，重心在畫面中心。
