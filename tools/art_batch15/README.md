# 第十五批美術 57 張（介面圖風格重做）

A 按鈕底圖 13 + B 寶箱和蛋 14 + C 大廳補 3（home_settings/home_raid/ui_plus）+ D 面板卡框 11 + E 圖示怪物 16 = 57 張。
底部 6 分頁（tab_shop/character/pets/battle/weapons/events）沿用 tools/art_lobby_tabs/ 版（使用者決定，不重做）；tab_weapons 以 lobby 版為準。
預覽 preview_A/A_stretch/B/C/D/E 以 WebP q85 交付（原 PNG 過大）。
解碼：每個 .b64 解碼即原檔，以 manifest.json 驗 sha256/bytes。

已知小出入：
- card_frame 角飾侵入規格留空矩形四角（中央內容區與緞帶中央全透明）；selected 金框約 26px 厚於規格 16px。
- 裝備箱視角略俯、與閉箱非完全同一箱體；進度箱沒明顯更矮胖；開箱第 2 格蓋未實際掀起（光縫層）、第 3/4 格箱身視覺略小。
- home_raid 劍柄下端略伸出圓底、home_settings 小金齒輪壓圓底邊；icon_area 箭頭約 6 支（規格四方向）；hall_trophy 杯口無金光；enemy_splitter 面朝左前方、影分身非完全鏡像並排；enemy_armored 露淺紫肚皮、臉頰淡粉。
