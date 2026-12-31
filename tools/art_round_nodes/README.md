# 圓形身體節點 41 張（回覆 Issue #10 8182103974）

37 種身體＋1 通用（chain_node）＋3 疊加層（node_overlay_armored/shielded/splitter），
256×256 透明 PNG，檔名照規格。`<檔名>.png.b64` 解碼即 PNG，manifest.json 為解碼後
PNG 的 sha256/width/height/bytes（另含 preview_all.jpg、preview_turns.jpg 兩張預覽）。

前 3 張（tanuki/kappa/dungeon_gold）使用者已看預覽批准風格，其餘 38 張同風格續畫，
描邊較前 3 張加重接近規格 6px（前 3 張保留已批准造型未重畫，描邊約 3–5px）。

自檢：41 張皆 256×256、最外 4px 全透明、max_r ≤124、透明區隱藏 RGB=0、
本體不透明（shielded 護片面半透明 alpha=160、木框不透明）、疊加層中間 x76–180 全透明、
左右對稱、深底 #141A36／淺底 #E2D6BE 無光暈、45px 可辨；
preview_turns.jpg 為代表 8 種排鏈直線/45°/90°/180°（間距 62）自檢。

偏差（誠實列）：
- chaos_king 金角較長，本體半徑約 93（規格 100）；ghoul 約 96、lava_centipede/storm_roc 約 97、
  icicle/flame_djinn 約 97–98、poltergeist 約 103，皆為守 max_r≤124 的折衷，差在 ±4px 容差附近。
- crow_tengu、headless_rider 主面亮度略低於 30% 建議（深色主色），深底靠羽縫/扣環分節。
- chain_node 通用主色實測偏飽和（約 #F7565D，規格 #F0796F）。
- water_monkey 水草、moss_tortoise 側草偏細，45px 下較弱；snowball 紅圍巾在排鏈時成紅白條紋較搶眼。
- armored 疊加層高度 y46–209，比另兩張短。
- 描邊多數約 4–6px，未逐張精確量測 6px。

請放進遊戲拍 45/90/180 度三種彎檢查，不合格請寫清楚哪裡改。
