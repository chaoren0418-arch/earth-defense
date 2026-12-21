# 字型與授權

遊戲裡的字全部用打包在遊戲內的字型，不依賴手機或瀏覽器的系統字型（網頁版沒有系統字型可退回，會變成方塊）。

| 檔案 | 用途 | 來源 | 授權 |
|---|---|---|---|
| `i18n/fonts/ui_rounded.woff2` | 繁體中文介面（第七階段起的可愛圓體） | jf open 粉圓（jf-openhuninn）2.1，justfont | SIL Open Font License 1.1（可商用、可內嵌） |
| `i18n/fonts/ui_title.woff2` | 繁體中文標題、按鈕（0.11.2 起，照 REN 參考素材的粗圓遊戲字） | M PLUS Rounded 1c Black（The Rounded M+ Project Authors），經 npm `@fontsource/m-plus-rounded-1c` 5.3.1 | SIL Open Font License 1.1（可商用、可內嵌） |
| `i18n/fonts/core_latin.woff2` | 數字、拉丁字母（各語系共用的第一順位備援） | 見 `tools/i18n/build_i18n.py` 說明 | OFL |
| `i18n/fonts/pack_*.woff2`、`names_*.woff2` | 其他語系的字型包與語言名稱 | 見 `docs/PHASE_REVIEW_01.md`、`i18n/TRANSLATION_GUIDE.md` | OFL |

## 圓體（ui_rounded.woff2）

- 原始檔：`https://github.com/justfont/open-huninn-font/releases/download/v2.1/jf-openhuninn-2.1.ttf`
- 原始檔 SHA-256：`9d5bf4932d31fe94c18cd8cfddc98bc1b14ce10f4e354c682179db290a99c825`
- 漢字部分源自 Kosugi Maru（Apache-2.0），拉丁字母源自 Varela Round（OFL），整套由 justfont 以 OFL 1.1 釋出。
- 我們裁切了字集（Big5 常用國字 5,401 字＋翻譯表繁中用到的字＋ASCII 和全形標點，約 6,000 字、2.2 MB）。
  依 OFL 第 3 條，修改版不能用保留字型名稱（open huninn、huninn、Varela、Varela Round），所以裁切後的字型改名為 **EarthDefense Rounded**，保留原版權聲明。
- 授權全文：`i18n/fonts/OFL-huninn.txt`（要跟遊戲一起散布；上架時在「關於／授權」頁列出）。
- 重建：翻譯表加了新字時執行 `python3 tools/fonts/build_ui_font.py`（會檢查原始檔 SHA-256）。

## 標題字（ui_title.woff2）

- 0.11.2 REN 要字體像參考素材（細胞保衛戰）那樣：粗、圓、厚描邊、立體陰影、標題有漸層。比較了三種（粉圓加粗、M+ 圓體 Black、昭源黑體 Black），M+ 圓體 Black 最接近，選它。
- 只收翻譯表繁中用到的字（約 1,100 字、181 KB）。它是日文字型，約 130 個繁體字沒有（例如 關、卡、寶、獎），這些字由「加粗的粉圓」補上（`scripts/core/i18n.gd` 的 `TITLE_EMBOLDEN`），同樣是圓體，粗細接近。
- 依 OFL，裁切後改名為 **EarthDefense Title**；授權全文：`i18n/fonts/OFL-mplus-rounded.txt`。
- 重建：`python3 tools/fonts/build_title_font.py`（翻譯表加字時重跑，會印出缺字）。

## 介面字的樣式

- 40 號以上的字和所有按鈕字用標題字（`UiKit.style_title`）：深咖啡粗描邊、往下的厚陰影；白色標題加白到金的漸層（`scripts/ui/title_gradient.gdshader`，只染字本體），大按鈕加白到奶油色的漸層。
- 只有繁體中文用圓體；其他語系上架前會各自選可商用的圓體（翻譯階段一起處理）。
