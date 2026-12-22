# art_commander_redesign — A 旅行者劍客全面替換科技指揮官

使用者親自選定 A 旅行者劍客，舊科技指揮官全淘汰。9 組成品（WebP，base64 bundle + manifest.json，解碼後以 sha256 驗證；無 restore script）：

1. `skin_commander.webp` 512x512
2. `skin_commander_f.webp` 512x512
3. `app_icon.webp` 1024x1024
4. `app_icon_fg.webp` 432x432
5. `loading_runner.webp` 1024x256
6. `skeleton/` 骨架 7 分件（commander_head/body/arm_l/arm_r/leg_l/leg_r/weapon，各 512x512 透明同座標，WebP lossless，附 `skeleton/README_skeleton.md` pivot 說明）
7. `skeleton_commander.webp` 512x512
8. `action_commander_sheet.webp` 1920x384
9. `strip_commander_idle_6f.webp` 1536x256

## 接骨架注意
- 持劍手左右與舊骨架相反：`commander_arm_r`（觀者右）持木劍、`commander_arm_l`（觀者左）比讚。README 已註明。
- `commander_arm_r` 僅前臂+手（無上臂/袖），揮劍旋轉 pivot 見 README（shoulder_r / hand_r 座標）。
- 骨架分件為 WebP lossless。
