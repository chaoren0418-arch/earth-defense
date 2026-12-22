# 新主角 A 旅行者劍客 — 輕量骨架分件

源：`../design_a_traveler.webp`，正規化至 512x512 畫布（腳底 y=496、帽頂 y=16），
裁切+多邊形遮罩近似、邊緣羽化、分件重疊；同座標疊放即可還原（重組與原圖平均差 <0.4/255）。

## 分件（512x512 透明 WebP lossless，l/r 以觀者左右為準）
- `commander_head.webp`（斗笠+頭+帽繩墜）
- `commander_body.webp`（披風+上衣+背包+披風尾；已挖除拇指手/持劍手/腿部避免旋轉殘影）
- `commander_arm_l.webp`（觀者左：披風袖+比讚手）
- `commander_arm_r.webp`（觀者右：前臂+持木劍手）
- `commander_leg_l.webp` / `commander_leg_r.webp`（褲管+草鞋）
- `commander_weapon.webp`（木劍，含護手與劍柄）

疊放順序：leg_l → leg_r → body → head → weapon → arm_l → arm_r。

## 建議 pivot（512 畫布座標，Godot offset 用）
- neck (252,198)、shoulder_l (178,228)、shoulder_r (312,242)
- hand_l (192,292)、hand_r / weapon grip (335,358)
- hip (235,362)、knee_l (185,425)、knee_r (282,425)

小動作：呼吸 = body+head y ±3；揮木劍 = arm_r+weapon 繞 shoulder_r 旋轉；
待機 = leg_l/leg_r 小幅交替 ±4°。示意圖見 `../skeleton_commander.webp`。

## 動作素材（../）
- `action_commander_sheet.webp` 1920x384 透明：idle / 揮木劍 / 擲石（取代射擊，無科技槍）/ 受擊 / 勝利，每格 384x384，腳底基準 y=376（勝利跳躍 y=344）。
- `strip_commander_idle_6f.webp` 1536x256 透明：idle 呼吸浮動 6 幀，每格 256x256，建議 8 fps 循環。
