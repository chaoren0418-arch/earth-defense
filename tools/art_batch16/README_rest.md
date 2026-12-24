# 第十六批美術 第二段 B+C+G+D+E（107 張 + boot 分層 4）

B 場景 5（lobby_bg/login_bg/bg_weapons/bg_city/boot_splash，boot 附 boot_splash_layers/ 4 層）+ C 武器 42 + G 圖示 8 + D 子彈特效 35 + E 寵物造型 17 = 107 張。
第一段 A+H+F 在同目錄 manifest.json / README.md，本段清單為 manifest_rest.json，本說明為 README_rest.md，未覆蓋第一段檔案。
預覽 preview_B/C/G/D/E 以 WebP q85 交付（原 PNG 過大）。
解碼：每個 .b64 解碼即原檔，以 manifest_rest.json 驗 sha256/bytes；boot_splash.png 與 boot_splash_layers/01_background.png 的 b64 切成 .part1/.part2，依序串接後再解碼。
I 組 17 張製作中，後續交付。

已知小出入：
- B：boot 寶箱補丁接縫在 logo 區後方、龍角尖略進 logo 區下緣，需疊 A 組文字層確認；天空仍有一兩點小星芒；lobby 圓木盾靠左緣局部貼邊；login 旗桿頂接近登入面板。
- C：revolver 轉輪金屬灰非規格木頭、箭尾約 7 支；whip 約 7-8 節數不出 9 節；sniper 細長 48px 較弱；gatling 握把略像手槍柄但明確是弩；cluster 花瓣刀偏粉紅水晶感。
- G：tab_battle 紅龍頭雙角米色略帶牛感。
- D：proj_sunarrow 主體偏短（高約 50%）；raid_skill_drum_ape 第 3、4 格以第 2 格放大/淡出替代；proj_dart 綠布穗略像掃把。
- E：rocket/general/cossack/knight 整圖重繪非像素級不變；bolt_cat 尾尖像素修補近看生硬；rush_ox 右下米色塵土團已去除。
