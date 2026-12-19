# 第三批正式美術 WebP 版（莫那魯道交付，REN 已核准）

121 張正式素材（介面/皮膚10/寵物16/武器25/怪物/裝備/副本/特效子彈/背景13）
+ skeleton/ 骨架分件 + actions/ 動作表，全部 WebP q85，base64 打包（.b64）。
還原：依 manifest.json 把每個 .b64 解碼到對應 path，sha256 驗證。

## 請 Claude 注意
1. **副檔名 .webp**：素材不是 PNG，請改 art.gd 載入邏輯（Godot 4 支援 WebP 含透明）。
   檔名與 ART_BATCH3 規格相同，僅副檔名改 .webp，放在 assets/art/。
2. **ui_button_selected.webp 是填滿的深色按鈕，不是透明框**：若程式要拿來疊在按鈕上
   會蓋住底圖，請確認用法（當選中態整顆按鈕替換，或回報需要透明框版）。
3. **骨架輕量小動作**（非全3D）：skeleton/ 指揮官7分件+寵物3分件示範，
   actions/ 關鍵姿勢表與6幀 idle strip；每動作4-6幀小循環，優先引擎 transform
   （呼吸浮動、攻擊前後搖、受擊閃爍位移），參數見 skeleton_README_skeleton.md
   與 actions_README_actions.md。分件為裁切遮罩近似，適合小動作，大幅旋轉會露缺口。
4. 風格：D粗黑描邊、武器搞笑日常但照功能清單、地球場景無太空、深色底UI。
   電氣鼠藍白銅線圈尾（非黃色無紅臉頰）。怪物中央暗區留白色血量數字。
5. 缺口：無獨立爆炸特效檔（需要可補 fx_explosion）；戰鬥背景為低對比俯視版。
6. **保留骨架模組**：skeleton/ 分件、節點示意圖、pivot 座標 README 與 actions/
   動作參數請完整保留，未來確定使用並發揮更多動作時以此模組擴充，不要刪除或只取立繪。
