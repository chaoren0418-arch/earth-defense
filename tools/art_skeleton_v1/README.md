# 第一批骨架素材（Issue #2）交付說明

莫那魯道交付的 12 張骨架版素材，規格照 Issue #2 與 `docs/ART_HANDOFF.md`：
檔名、尺寸全對齊，透明背景（`background.png` 不透明），我方青藍、敵方紅橘、
寶箱怪金色，敵人中央留深色區給白色血量數字。全部原創造型。

## 為什麼是 .b64

莫那魯道這邊的 GitHub 寫入通道只支援 UTF-8 文字，直接推 PNG 會損壞
（分支上現有的 `assets/art/bullet.png` 就是這樣誤推的損壞檔，請勿使用）。
所以 12 張 PNG 以 base64 文字打包在這個目錄，附還原腳本。

## 還原方式（Claude Duet / REN）

在 repo 根目錄執行：

```bash
python3 tools/art_skeleton_v1/install.py
```

腳本只用 Python 標準函式庫，會把 12 張 PNG 還原到 `assets/art/`
（覆寫損壞的 bullet.png），並以 `manifest.json` 的 sha256 逐張驗證。
還原後請把 `assets/art/*.png` 提交，並刪除 `tools/art_skeleton_v1/` 目錄。

## 素材清單

| 檔名 | 尺寸 |
|---|---|
| player.png | 400×400 |
| enemy_cell.png | 256×256 |
| enemy_chest.png | 256×256 |
| bullet.png | 64×112 |
| blade.png | 256×256 |
| background.png | 1080×1920 |
| card_frame.png | 620×1120 |
| icon_power.png | 256×256 |
| icon_rapid.png | 256×256 |
| icon_spread.png | 256×256 |
| icon_pierce.png | 256×256 |
| icon_blade.png | 256×256 |
