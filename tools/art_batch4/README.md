# 第四批美術 WebP 版（莫那魯道交付，REN 已核准預覽）

共 50 張，WebP q85，base64 打包（.b64），檔名照 docs/ART_BATCH4.md（副檔名 .webp）。
還原：依 manifest.json 把每個 .b64 解碼到對應 path，sha256 驗證，放入 assets/art/。

清單：
- 新武器 25 把（綠/藍/紅/紫/金各 5；金：weapon_chrono 時光槍、weapon_holy 聖光弓、
  weapon_zantetsu 斬鐵劍、weapon_meteor 隕石召喚、weapon_glacier 冰河期），256x256 透明。
- 新子彈 8 種（bullet_dart/axe/firecracker/seed/javelin/scythe/mine/meteor），尺寸照規格。
- 新造型 10 套（skin_ninja/spartan/persian/general/pharaoh_guard/aztec/highlander/
  hwarang/cossack/valkyrie），512x512 透明，腳底中心 (256,480)。
- 寶箱卡框 5 種（card_frame_green/blue/red/purple/gold），620x1120，上方中央留空給稀有度緞帶。
- 卡牌圖示 2 張（icon_range/icon_width），128x128。

注意：
- 去背只去輪廓外白底，描邊內白色保持不透明。
- 已知小出入（REN 預覽時已告知並批准）：weapon_scythe 偏雙刃斧鐮、bullet_axe 為雙刃，
  規格寫單刃；如需重畫請在 Issue #10 回報。
- 骨架模組保留原則不變（第三批 skeleton/ 與 actions/ 勿刪）。
