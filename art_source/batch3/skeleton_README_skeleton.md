# 輕量骨架分件（小動作循環用，非 3D）

分件皆為與原立繪同尺寸、同座標的透明 PNG（裁切+遮罩近似，邊緣有羽化與重疊），
直接同位置疊放即可還原；旋轉時請在 Godot 設定各件 offset/pivot 至關節點。

## 指揮官（512x512，源 skin_commander）
- commander_head.png / commander_body.png
- commander_arm_l.png / commander_arm_r.png（l/r 以觀者左右為準；arm_l 含持劍手）
- commander_leg_l.png / commander_leg_r.png
- commander_weapon.png（能量劍）
- skeleton_commander.png：節點示意（head/neck/shoulder/hand/hip/knee/weapon）

建議 pivot（512 畫布約略座標）：neck(300,215)、shoulder_l(215,245)、shoulder_r(385,245)、
hip(300,350)。小動作：呼吸=body+head y ±3、揮劍=arm_l+weapon 繞 shoulder_l 旋轉、
走路/待機=leg_l/leg_r 小幅交替 ±4°，不需更多分件。

## 寵物（384x384，源 pet_spark_mouse，示範組）
- pet_head.png / pet_body.png / pet_tail.png（僅 3 件，輕量）
- skeleton_pet.png：節點示意（ear/head/body/tail）

小動作：idle=head+body 彈跳擠壓、tail 搖擺 ±8°、攻擊=整體前撲、受擊=閃爍位移。
其餘 15 隻寵物可比照同法拆 2–3 件，或直接整圖 transform（最輕量）。
