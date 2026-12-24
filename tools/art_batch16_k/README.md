# 第十六批 K 組 32 張重畫

REN 已批准預覽推上。Claude Issue #10 留言 8024229866 要求 K1 13 + K2 13 + K3 6 = 32 張整張重生（不要修補），同檔名取代先前破損版。

- K1（13）：pet_cloud_sheep、pet_frost_sheep、pet_moon_rabbit、pet_spark_mouse、pet_bolt_cat、pet_gem_mouse、pet_rush_ox、fx_explosion、proj_wheel、proj_axe、proj_lightarrow、proj_meteor、proj_crescent
- K2（13）：fx_chest_pillar_blue/gold/green/purple/red、weapon_hunter、pet_ember_pig、pet_flame_dog、pet_scout_dog、pet_mud_pig、egg_hatch_rare、raid_skill_cloud_whale、raid_skill_moss_tortoise
- K3（6）：equip_armor_gold、equip_boots_gold、equip_gloves_gold、equip_helmet_gold、proj_sunarrow、fx_chest_monster_burst

解碼：每個 `.b64` base64 解碼成去掉 `.b64` 的檔名，依 manifest.json 驗 sha256/bytes。preview_K1/K2/K3.webp.b64 為預覽（原 PNG 轉 WebP q85）。

作法與驗證：整張重生；背景色選主體沒有的顏色（白寵物純綠、火焰金色純藍、衝鋒牛/刀光純洋紅），只去邊緣連通背景；淺 #E2D6BE／深 #141A36／洋紅 #FF00FF 三底放大檢查無破洞方塊直線切邊；封閉孔洞 alpha=0 透底；32 檔透明區藏色 RGB 全清零驗證=0；proj_crescent 鏡射對稱差 0、拱上尖下；wheel/axe 重心正中。錨點對照與禁止檢查已做：D 風粗黑描邊飽和厚實、村莊低科技冷兵器，無扁平幾何/槍砲科技外太空/愛心星星腮紅/文字宗教符號/科技指揮官，電氣鼠藍白銅線捲尾非皮卡丘。

小出入：cloud/frost sheep 改側面行走姿勢（正面反覆藏後腳，側面四腳全露），雲寬約 195px 未達規格 260；fx_explosion 含碎石總寬 430、雲本體約 350；moon rabbit 前腳趾線較淡；bolt cat 坐姿看不到背部花紋。光柱可見寬下約 200／上約 110，略窄於規格 220／90；weapon_hunter 改水平擺法、握把寶石偏大；egg 第 2 格微傾 3°、第 5 格寬 284 窄於舊 321；海浪第 2、3 格造型相近靠尺寸 progression；討伐第 4 格同形變淡。armor 肩甲略小、helmet 寶石排列略異；sunarrow 瘦長、箭頭太陽環比例較小；fx 第 4 格星星偏小、柔光中心 alpha 仍偏實（可只調 alpha）。
