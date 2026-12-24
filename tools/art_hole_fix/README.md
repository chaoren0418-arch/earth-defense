# art_hole_fix — 孔洞 chroma 修復 77 檔

使用者發現弓弦中心透出製作背景色。真相：孔洞 alpha 本來是 0，但透明區底下藏著製作背景 chroma RGB，外加孔洞/邊緣半透明色霧；縮圖 mipmap 滲色或特效混合時透出背景色、接不上特效。

修法：alpha=0 像素 RGB 清零（WebP lossless+exact 存）、半透明 chroma 色霧 alpha 清零、邊緣 chroma 毛邊去色；本體綠色材質（毒蛇/綠繩/翡翠）保留。驗證：修前藏色 chroma RGB 合計 1,279,417px，修後 77 檔透明區非零 RGB 0、半透明 chroma 色霧 0。

組成 77：C 武器 42 + 第十六批其他 10 + I 組 12 + J 組 2 + 規格外 11。請以此版覆蓋先前同名檔（tools/art_batch16/、tools/art_batch17/ 內同名者）。

解碼：`<檔名>.b64` base64 解碼即原檔，manifest.json 含 sha256/bytes/尺寸，report.json 為逐檔盤查數據，preview_fix.webp.b64 為舊新對照預覽。
