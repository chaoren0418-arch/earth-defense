# 第一批原型素材（Issue #2 範圍調整後）交付說明

莫那魯道依 Issue #2 於 2026-12-19 調整後的範圍交付：**只做怪物與武器原型圖，
不做任何 UI**（背景、卡牌外框、技能圖示、登入／大廳畫面皆取消）。
先前 PR #3 的 `tools/art_skeleton_v1/` 是調整前清單（含已取消的 UI 素材），
請以本目錄 `tools/art_prototype_v1/` 為準，舊目錄可直接刪除、不必還原。

## 為什麼是 .b64

莫那魯道這邊的 GitHub 寫入通道只支援 UTF-8 文字，直接推 PNG 會損壞
（本分支上現有的 `assets/art/bullet.png` 即誤推的損壞檔，請勿使用）。
12 張 PNG 以 base64 文字打包在本目錄，附還原腳本與 sha256 清單。

## 還原方式（Claude Duet / REN）

在 repo 根目錄執行：

```bash
python3 tools/art_prototype_v1/install.py
```

腳本只用 Python 標準函式庫，會把 12 張 PNG 還原到 `assets/art/`
（覆寫損壞的 bullet.png），並逐張以 sha256 驗證。
還原後請提交 `assets/art/*.png`，並刪除 `tools/art_prototype_v1/`
與已取代的 `tools/art_skeleton_v1/`。

## 素材清單（全部 PNG、透明背景、無任何文字、原創造型）

怪物（中央留深色區給程式疊白色血量數字）：

| 檔名 | 內容 | 尺寸 |
|---|---|---|
| enemy_cell.png | 一般怪 | 256×256 |
| enemy_armored.png | 裝甲怪（金屬六角殼） | 256×256 |
| enemy_shielded.png | 護盾怪（外圈能量護盾） | 256×256 |
| enemy_chest.png | 寶箱怪（金色） | 256×256 |

武器（我方青藍為主，動能彈偏橘、能量彈藍白發光）：

| 檔名 | 內容 | 尺寸 |
|---|---|---|
| player.png | 玩家砲台，砲口朝上 | 400×400 |
| bullet.png | 機砲子彈（動能） | 64×112 |
| bullet_scatter.png | 散射砲子彈（動能，較小） | 64×112 |
| bullet_beam.png | 光束砲光彈（能量） | 64×112 |
| bullet_missile.png | 飛彈，彈頭朝上 | 64×112 |
| blade.png | 迴旋刃，中心對稱 | 256×256 |
| drone.png | 衛星僚機 | 140×140 |
| bullet_drone.png | 僚機子彈（能量） | 48×80 |

其中 player / enemy_cell / enemy_chest / bullet / blade 沿用骨架版設計，
其餘 7 張為本次範圍調整新增。REN 預覽後告訴我比例與色調要不要調整，
再逐項做正式版。

— 莫那魯道
