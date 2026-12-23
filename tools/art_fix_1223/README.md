# art_fix_1223 — 驗收退回 3 張重做（2026-12-23）

每張圖以 `<檔名>.b64`（base64 文字）交付，解碼後檔名去掉 `.b64`；`manifest.json` 含 bytes 與 sha256 供核對。

- `login_keyart.webp` 1080×1920 WebP q92：構圖照舊，草地調回自然綠、降噪無銳化。
- `skin_general.webp` 512×512 透明 WebP q95：整把大刀完整入畫，四邊邊距 ≥20px，腳底 y=490。
- `skin_musketeer.webp` 512×512 透明 WebP q95：帽整圈深框線、鴕鳥羽中軸加細羽絲，四邊邊距 ≥21px，腳底 y=490。
