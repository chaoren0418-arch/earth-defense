# assets/art

美術素材放這裡（PNG 或 WebP）。檔名就是素材 ID：遊戲用 `Art.texture("<ID>")` 讀，先找 `<ID>.png`，沒有再找 `<ID>.webp`；
兩個都沒有就畫程式佔位圖。規格見 `docs/ART_BATCH3.md`、`docs/ART_BATCH3B.md`。

- 第三批正式素材（Muse，WebP）：寵物和指揮官造型的白色區域原檔被去背成半透明，接進來時已把「描邊以內」補回不透明白色。
- WebP 匯入時用有損壓縮（品質 0.85），網頁版下載量從 25 MB 降到 12 MB，畫質看不出差別。
- 骨架分件與動作表原檔在 `art_source/batch3/`（不打包進遊戲），以後做更多動作時從那裡擴充。
- 執行時設 `ART_MISSING_LOG=1` 會把找不到圖的素材 ID 印出來，用來列補件清單。
