# B/C 啟動圖＋登入主視覺 (art_batch9_fix3)

使用者 2026-12-23 批准推上。

## B boot_splash
- 交付檔：boot_splash_fullcolor.webp（1080×1920、WebP q92、617KB，全彩）
- 全彩 PNG 原始 3.27MB 超規格上限，256 色量化 PNG 天空有 dither 且違反不要調色盤，故依規格允許的 WebP q90+ 交全彩 WebP 版。遊戲內請以 boot_splash.webp 使用，loader 需讀 .webp。
- 構圖：login_bg 背景重繪、無星空地球、旅行者劍客左下舉木劍、祭典鼓手女旁舉鼓棒、熔岩長龍右上衝下連續鱗甲身體、寶箱鐵鍊綁背不隔斷、四邊漸變 #0B1430。
- 分層檔 boot_splash_layers/ 01~07（背景/怪物身體/寶箱鐵鍊/怪物頭/主角/同伴/前景特效，皆 1080×1920），以 WebP q92（alpha 保留）交付，manifest source_file 對照原 PNG 名。

## C login_keyart.webp
- 1080×1920、WebP q92、728KB
- 背景山小屋狸貓長蟲保留、旅行者劍客前排中間最大、維京/武士/騎射手兩側後排、寶箱綁長蟲背身體連續、藍鼠換火焰犬在主角腳邊、面板區中央只有草原、所有臉在面板外。

每個 `<file>.b64` 為原檔 base64，解碼後依 manifest.json 驗 sha256/bytes。
