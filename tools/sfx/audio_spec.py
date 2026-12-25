#!/usr/bin/env python3
"""全部聲音的清單（音效、配樂、環境聲、結算音樂）。只改這一個檔，其他都由它產生：

    python3 tools/sfx/audio_spec.py          產生 data/audio.json、docs/audio_files.json、docs/AUDIO_SPEC_MUSE.md 裡的表格
    python3 tools/sfx/audio_spec.py --check  只檢查有沒有忘了重新產生（tools/testing/run_checks.sh 會跑）

- data/audio.json：遊戲用。每個聲音的音量、最短間隔、同時播幾個、沒有新檔時改播哪個舊檔。
- docs/audio_files.json：交件清單，tools/sfx/check_audio.py 用它驗收。
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DOC = ROOT / "docs" / "AUDIO_SPEC_MUSE.md"

# (檔名, 批次, 變化版數, 長度毫秒, 遊戲音量 dB, 最短間隔秒, 類別, 沒有新檔時播的舊檔, 用在哪, 要的感覺, 真實聲源)
S = []


def group(key, title, note, rows):
    for r in rows:
        S.append(dict(zip(("id", "batch", "n", "ms", "db", "gap", "cat", "fb", "where", "feel", "src"), r), group=key))
    GROUPS.append((key, title, note))


GROUPS: list[tuple[str, str, str]] = []

group("ui", "介面", "整套介面像在摸一組小木頭玩具：乾、短、溫暖。一天會聽到幾百次，寧可小聲一點、軟一點。", [
    ("ui_tap", 1, 3, 90, -9, 0.03, "ui", "ui_click", "所有一般按鈕", "指尖點在小木魚上，圓潤的「嗒」。三個版本音高差約半音", "小木魚或雙響木輕敲，加一點點指甲碰木頭的聲音"),
    ("ui_tab", 1, 2, 130, -9, 0.03, "ui", "ui_click", "切換分頁：大廳下方六個分頁、商城、武器類別", "比 ui_tap 低一點、多一點滑動感，像推開小木格", "竹片輕敲＋很短的木頭滑動"),
    ("ui_open", 2, 1, 280, -11, 0.1, "ui", "", "打開整頁視窗：設定、任務、信箱、武器詳情", "一卷紙俐落攤開，尾巴有一下小木軸聲", "厚紙攤開、卷軸木軸輕碰"),
    ("ui_close", 1, 1, 170, -10, 0.05, "ui", "ui_click", "關閉、返回、先不要", "跟 ui_tap 同一家，音往下掉，像把木盒蓋上", "小木盒輕輕蓋上"),
    ("ui_toggle", 2, 1, 120, -10, 0.05, "ui", "ui_click", "開關、音量、加速 1/2/3 倍、自動施放", "清楚的一下卡榫", "木頭卡榫、竹節扣上"),
    ("ui_page", 2, 1, 160, -11, 0.05, "ui", "ui_click", "左右箭頭、換頁、選關", "翻一張厚紙牌", "紙牌或厚紙快速翻動"),
    ("ui_deny", 1, 1, 230, -9, 0.15, "ui", "", "錢不夠、還沒解鎖、失敗", "兩下悶悶的低音木頭「叩、叩」，可愛不刺耳，不要像警報", "包布的低音木魚敲兩下，第二下低三度"),
    ("ui_start", 1, 1, 650, -5, 0.2, "ui", "ui_click", "出擊、挑戰、開始遊戲、下一關", "一下有力的大鼓＋木板「啪」，讓人想衝出去。尾音 0.4 秒內收掉", "太鼓一下＋拍子木一下，同時"),
    ("ui_equip", 2, 2, 260, -8, 0.1, "ui", "ui_click", "裝上武器、換裝備、換造型、寵物上陣", "皮帶扣好、金屬輕輕落定", "皮帶扣＋刀鞘收刀的最後一下"),
])
group("econ", "購買和養成", "要有「賺到了」的滿足感。金屬聲要像古銅錢，厚一點，不要像現代硬幣或收銀機。", [
    ("buy", 1, 2, 520, -5, 0.1, "reward", "coin", "商城付錢買東西、抽寶箱付錢", "一把銅錢落在木櫃台，接一下乾脆的蓋章「咚」", "5～8 枚銅錢倒在木板上＋木頭印章蓋下"),
    ("coin", 1, 3, 340, -4, 0.08, "reward", "coin", "金幣或鑽石入帳", "三四枚銅錢輕快相碰，往上揚", "銅錢在手心拋一下"),
    ("claim", 2, 1, 480, -6, 0.1, "reward", "ui_click", "領取任務、信件、登入獎勵", "一聲小銅鈴＋一點銅錢，明亮開心", "手持小銅鈴＋兩枚銅錢"),
    ("upgrade_ok", 1, 2, 620, -5, 0.1, "reward", "coin", "升級成功：攻擊、暴擊、武器、寵物、裝備、技能", "鐵鎚敲砧「噹」，馬上接古箏往上滑三個音", "鐵砧一下＋古箏上行三音（五聲音階）"),
    ("star_up", 2, 1, 1100, -4, 0.2, "reward", "weapon_get", "寵物升星、學會技能節點", "比 upgrade_ok 更亮更長，結尾一串風鈴", "鐵砧＋古箏上滑音＋風鈴"),
    ("merge_ok", 2, 1, 850, -5, 0.2, "reward", "kill_chest", "三件裝備合成一件", "三下愈來愈快的鐵鎚，最後一下最亮", "鐵鎚打鐵三下，最後加小鑼"),
    ("salvage", 2, 1, 420, -8, 0.1, "reward", "coin", "分解裝備", "金屬零件散開，不要太大聲", "幾塊金屬片和鎖甲散落在木桌上"),
    ("refresh", 2, 1, 420, -9, 0.1, "reward", "coin", "刷新特惠、補體力", "一陣輕風帶過一串竹片", "竹簾輕輕掃過"),
])
group("chest", "寶箱、孵蛋、獲得獎勵", "這是玩家最期待的時刻。順序固定：箱子晃三下（每 0.28 秒一次）→ 0.95 秒打開 → 獎勵一格一格跳出。每個檔案分開做，程式會照時間播。", [
    ("chest_shake", 1, 3, 230, -7, 0.05, "reward", "chest_shake", "寶箱晃動，連續三下", "厚木箱裡有東西在撞，一下比一下期待。`_1` 最輕、`_3` 最重，程式會照順序播", "木箱搖晃，裡面放鑰匙和銅錢"),
    ("chest_open", 1, 1, 1300, -3, 0.2, "reward", "chest_open", "普通寶箱打開", "鎖扣彈開 → 箱蓋吱一聲 → 一陣光灑出來（風鈴＋銅錢）", "鐵鎖扣、木箱蓋鉸鏈、風鈴上行、銅錢灑落"),
    ("chest_open_rare", 2, 1, 1600, -3, 0.2, "reward", "chest_open", "稀有寶箱、關卡進度寶箱打開", "跟 `chest_open` 一樣的開箱過程，再加一聲小鑼和古箏上滑音", "鐵鎖扣、木箱蓋、風鈴、銅錢，加上小鑼和古箏刮奏"),
    ("chest_open_epic", 1, 1, 2200, -2, 0.2, "reward", "chest_open", "史詩寶箱、討伐獎勵打開", "開之前有 0.3 秒的抽氣感（鈸反過來播），打開那一下大鼓＋大鑼，然後風鈴、古箏一起灑開。要起雞皮疙瘩", "真實鈸聲倒放、太鼓、大鑼、古箏刮奏、風鈴"),
    ("gacha_portal", 2, 1, 900, -6, 0.2, "reward", "card_open", "商城抽獎，光門打開", "一陣旋風加上一圈銅缽的泛音", "銅缽摩擦＋布料旋轉的風聲"),
    ("reward_pop", 1, 4, 170, -8, 0.04, "reward", "reward_pop", "每一格獎勵跳出來，會連續播 1～10 次", "撥一下短短的弦「叮」。`_1` 到 `_4` 是五聲音階往上四個音，程式會照順序播，連起來是一句小旋律", "古箏高音短撥，或小木琴"),
    ("reward_rare", 2, 1, 800, -4, 0.1, "reward", "reward_pop", "跳出紫色、金色的獎勵", "亮一點的銅鈴＋弦，有餘音", "銅鈴＋古箏泛音"),
    ("egg_crack", 2, 3, 200, -6, 0.05, "reward", "egg_crack", "寵物蛋裂開，連續兩下", "蛋殼裂的脆聲，清楚但可愛", "真的蛋殼捏裂、薄陶片輕裂"),
    ("egg_hatch", 2, 1, 1400, -4, 0.2, "reward", "chest_open", "寵物孵出來", "殼彈開 → 小動物「啾」一聲 → 風鈴", "蛋殼碎裂、雛鳥叫一聲、風鈴"),
    ("weapon_get", 2, 1, 1700, -3, 0.3, "reward", "weapon_get", "得到新武器", "拔刀出鞘的長音，接一聲鼓和小鑼", "刀出鞘、太鼓、小鑼"),
])

W = "w_"
group("weapon", "武器出手", "**50 把武器分成 33 種聲音**，同一種裡的武器手感接近。角色不揮武器，聲音就是武器自己飛出去的感覺。射速快的武器（標「快」）一秒會響 5～14 次，一定要短、輕、尾音乾淨，而且版本之間要聽得出不同，不然會變成機關槍。", [
    (W + "bow_light", 1, 4, 140, -11, 0.07, "weapon", "shot_cannon", "弓：疾風獵弓（一開始的武器，玩家聽最久）、尋寶鷹弓、追魂弓。快", "弓弦「繃」一下＋箭離弦的細風聲，輕巧有彈性", "真的弓弦放開、竹箭劃過空氣"),
    (W + "bow_heavy", 2, 2, 420, -8, 0.1, "weapon", "shot_rail", "弓：穿雲長弓，一秒不到一次", "大弓低沉的「嗡」，箭聲長而有力", "大弓或低音弦重撥、長箭呼嘯"),
    (W + "xbow_light", 2, 4, 110, -14, 0.09, "weapon", "shot_cannon", "弩：比翼雙弩、六連神弩、連珠神弩。非常快", "小木弩的機括「喀」，乾到幾乎沒有尾音", "木頭扳機、小卡榫彈開"),
    (W + "xbow_heavy", 2, 3, 280, -10, 0.1, "weapon", "shot_beam", "弩：破甲重弩", "厚重的木頭機括加鐵箭「咻」", "大木槌機關、粗弦、鐵條劃風"),
    (W + "bow_holy", 2, 2, 700, -8, 0.15, "weapon", "shot_rail", "弓：射日神弓、破曉聖弓", "弓弦聲後面帶一圈銅缽的光亮餘音", "弓弦＋銅缽輕敲"),
    (W + "throw_star", 1, 4, 150, -12, 0.08, "weapon", "shot_scatter", "暗器：十字飛鏢、迴旋飛鏢。快", "鐵片旋轉飛出去，「唰」帶一點金屬顫音", "薄鐵片快速甩動、刀片劃風"),
    (W + "throw_needle", 2, 3, 180, -12, 0.1, "weapon", "shot_scatter", "暗器：千針囊", "一把細針同時射出，沙沙的一片", "一把竹籤、鐵針快速撒出"),
    (W + "throw_kunai", 2, 4, 130, -13, 0.08, "weapon", "shot_scatter", "暗器：影分身苦無、逆時苦無。快", "短刀甩出的「嗖」，比飛鏢低", "小刀甩動、布袖一拍"),
    (W + "throw_spear", 2, 3, 340, -9, 0.1, "weapon", "shot_beam", "暗器：神射標槍、追月飛梭", "長桿子丟出去，低而長的風聲", "長竹竿、長棍快速揮過"),
    (W + "throw_bag", 2, 2, 300, -9, 0.1, "weapon", "shot_mortar", "暗器：散花飛袋", "布包拋出去，裡面小石子沙沙響", "布袋裝豆子拋接"),
    (W + "throw_wheel", 2, 2, 520, -9, 0.15, "weapon", "shot_blade", "暗器：烈焰風輪", "火輪轉著飛出去，一圈一圈的呼呼聲", "火把快速揮動三圈"),
    (W + "throw_gourd", 2, 1, 900, -8, 0.3, "weapon", "shot_singularity", "暗器：吞天葫蘆", "葫蘆塞子「啵」，然後往裡面吸的風聲", "拔木塞、對著空瓶口吹氣、風聲倒放"),
    (W + "blade_light", 1, 4, 160, -11, 0.08, "weapon", "shot_scatter", "刀劍：柳葉雙刀、蛇信短劍。快", "兩把薄刀俐落劃過，乾淨的「唰」", "竹劍、薄刀揮空"),
    (W + "blade_wave", 2, 3, 380, -9, 0.1, "weapon", "shot_blade", "刀劍：月牙寶刀、七星劍、十字劍", "大弧度揮刀，帶一點金屬餘音往外擴", "大刀揮空＋刀身輕彈的顫音"),
    (W + "blade_ice", 2, 4, 170, -12, 0.08, "weapon", "shot_cryo", "刀劍：寒霜劍。快", "揮刀聲＋碎冰", "薄刀揮空＋冰塊輕裂"),
    (W + "blade_thunder", 2, 3, 340, -9, 0.1, "weapon", "shot_arc", "刀劍：奔雷劍", "刀聲中有一下真實的靜電「啪滋」", "揮刀＋毛衣靜電、乾樹枝折斷"),
    (W + "blade_draw", 1, 2, 480, -6, 0.15, "weapon", "shot_blade", "刀劍：居合太刀、斬鐵神刀。慢而重", "刀鞘「鏘」→ 半拍寂靜 → 一刀。最帥的一個聲音", "長刀出鞘、大力揮刀"),
    (W + "blade_rain", 2, 2, 700, -8, 0.2, "weapon", "shot_blade", "刀劍：九天劍雨", "很多把劍從天上落下，由遠到近一連串", "多把刀揮空疊在一起，每把音高不同"),
    (W + "spear_thrust", 2, 4, 200, -11, 0.08, "weapon", "shot_cryo", "長兵：荊棘長矛、破軍長槍。中快", "長桿刺出去，短而直的風聲，收尾有木桿震動", "長棍往前刺、木桿抖動"),
    (W + "axe_swing", 2, 3, 340, -8, 0.1, "weapon", "shot_blade", "長兵：開山戰斧", "重斧掄過去，低頻有份量", "重木棒揮空＋低音鼓很輕的一下"),
    (W + "whip_crack", 2, 2, 380, -8, 0.1, "weapon", "shot_blade", "長兵：九節龍鞭", "鐵鏈甩動，尾端一聲脆響「啪」", "真的鞭子、鐵鏈甩動"),
    (W + "scythe_sweep", 2, 2, 750, -8, 0.2, "weapon", "shot_blade", "長兵：月影長鐮，原地旋轉", "大鐮刀轉兩圈，風聲左右起伏", "長桿綁布快速轉兩圈"),
    (W + "ice_spear", 2, 2, 900, -7, 0.2, "weapon", "shot_cryo", "長兵：冰川長戟、永凍神槍", "冰面快速結起來「喀喀喀」，最後一聲厚冰裂", "冰塊放進溫水、厚冰裂開"),
    (W + "quake", 1, 2, 900, -5, 0.3, "weapon", "explode", "長兵：鎮海神杵，砸地", "巨大的鐵杵砸在地上，低沉的「咚」，碎石落下。胸口要感覺到", "太鼓最大力＋石頭落地＋沙土"),
    (W + "wind_halberd", 2, 2, 900, -8, 0.3, "weapon", "gravity", "長兵：風神戟，放出龍捲", "風快速捲起來，愈轉愈緊", "強風、布條快速旋轉"),
    (W + "hammer_thunder", 2, 2, 850, -5, 0.3, "weapon", "shot_orbital", "長兵：雷霆神錘，天雷落下", "近距離打雷的第一下「啪轟」，尾巴低沉", "真實近雷錄音、太鼓"),
    (W + "staff_fire", 1, 3, 480, -8, 0.1, "weapon", "shot_mortar", "法杖：火球法杖、熔岩法杖、地火符杖", "一團火「呼」地點著飛出去", "火把點燃、噴火、大風箱"),
    (W + "staff_burst", 2, 3, 420, -8, 0.1, "weapon", "shot_missile", "法杖：連爆法杖、爆裂魔杖", "鞭炮引線「嘶」一下就飛出去", "仙女棒、沖天炮升空的真實錄音"),
    (W + "staff_thunder", 2, 2, 800, -8, 0.3, "weapon", "zap", "法杖：雷雲法杖，召喚烏雲", "遠處悶雷滾過來", "真實遠雷"),
    (W + "staff_holy", 2, 4, 130, -16, 0.12, "weapon", "shot_laser", "法杖：聖光法杖，持續光束，一秒響好幾次", "很輕的玻璃杯緣摩擦，柔柔亮亮，連起來像一條線。**絕對不能像雷射**", "沾水摩擦玻璃杯緣、銅缽"),
    (W + "staff_bird", 2, 2, 700, -8, 0.2, "weapon", "shot_missile", "法杖：火鴉法杖", "一群鳥拍翅膀衝出去，帶火聲", "鴿子起飛拍翅、烏鴉遠遠一聲、火聲"),
    (W + "staff_sun", 2, 1, 1300, -6, 0.5, "weapon", "shot_orbital", "法杖：金烏法杖，太陽爆開", "大鑼慢慢亮起來，再「轟」", "大鑼滾奏漸強、太鼓"),
    (W + "staff_meteor", 2, 1, 1000, -6, 0.4, "weapon", "shot_mortar", "法杖：隕星法杖，隕石落下", "由高到低的呼嘯，愈來愈近，停在落地前", "大石頭劃空的風聲、火聲"),
])
group("pet", "寵物攻擊", "寵物小小的，聲音也要小一號：比武器輕、比較高、有點可愛。每種屬性一聽就認得。", [
    ("pet_fire", 1, 3, 280, -8, 0.08, "pet", "pet_fire", "火屬性寵物攻擊", "小火苗「噗」", "火柴點燃、小火把一揮"),
    ("pet_water", 1, 3, 280, -9, 0.08, "pet", "pet_water", "水屬性寵物攻擊", "一顆水球「啵咚」", "水滴、小石子丟進水裡"),
    ("pet_wind", 2, 3, 280, -13, 0.08, "pet", "pet_wind", "風屬性寵物攻擊", "一小陣旋風，像吹笛子的氣音", "扇子快速一揮、竹笛氣音"),
    ("pet_earth", 2, 3, 260, -13, 0.08, "pet", "pet_earth", "地屬性寵物攻擊", "小石頭滾一下「叩囉」", "小卵石相碰"),
    ("pet_thunder", 1, 3, 260, -8, 0.08, "pet", "pet_thunder", "雷屬性寵物攻擊", "小小的靜電「啪滋」，俏皮", "靜電、細樹枝折斷"),
])
group("hit", "命中和打倒", "命中聲最常重疊，一秒可能十幾次。中頻要乾淨，不能糊成一片。", [
    ("hit_pierce", 1, 4, 110, -10, 0.05, "hit", "hit", "弓弩、暗器打中妖怪", "箭插進厚布袋，短短的「噗」", "箭或飛鏢射中稻草靶"),
    ("hit_slash", 1, 4, 130, -12, 0.05, "hit", "hit", "刀劍、長兵打中妖怪", "切開西瓜皮那種「唰喀」，不要血肉聲", "刀切高麗菜、切瓜"),
    ("hit_magic", 1, 4, 140, -12, 0.05, "hit", "hit", "法杖、技能打中妖怪", "一小團氣爆開，尾巴有一點火星", "氣球輕拍、小火星"),
    ("hit_crit", 1, 3, 240, -10, 0.07, "hit", "hit_crit", "暴擊", "同樣的命中，但多一下亮亮的金屬「鏘」和低音鼓，明顯比較爽", "刀劍互擊＋短太鼓"),
    ("hit_rock", 2, 3, 130, -13, 0.07, "hit", "hit_rock", "子彈打到地圖上的石頭、盔甲", "硬硬的石頭聲", "小石頭敲大石頭"),
    ("explode", 1, 3, 620, -7, 0.09, "blast", "explode", "火球、鞭炮、隕石、地雷炸開", "真的鞭炮或小火藥，「砰」，帶一點碎屑落地。不要好萊塢大爆炸", "鞭炮、太鼓、砂石落下"),
    ("vortex", 2, 1, 1600, -9, 0.3, "blast", "gravity", "葫蘆黑洞、龍捲風持續的一段", "往中間吸的旋風，低低地轉", "強風、布條旋轉、風聲倒放"),
    ("thunder", 2, 3, 700, -9, 0.1, "blast", "zap", "落雷打中：雷雲、天雷卡片", "近距離落雷，前面脆、後面悶", "真實近雷錄音"),
    ("kill", 1, 4, 260, -8, 0.05, "kill", "kill", "打倒一節妖怪", "妖怪「噗」一聲變成一陣煙，可愛、有彈性。四個版本音高不同，連續打倒會有節奏感", "拔木塞、拍小布包、輕輕一聲鼓"),
    ("kill_chest", 1, 1, 950, -4, 0.1, "big", "kill_chest", "打倒寶箱怪", "木箱裂開＋銅錢噴出來＋一聲小鑼", "木箱破裂、銅錢、小鑼"),
    ("boss_kill", 1, 1, 1900, -1, 0.3, "big", "boss_kill", "打倒關主", "全場停一下，然後太鼓連兩下＋大鑼，妖怪煙散掉的長長風聲", "太鼓、大鑼、強風漸弱"),
])
group("battle", "戰鬥中的事件", "這些聲音要一聽就知道發生什麼事，會蓋在音樂上面，但不要嚇人。", [
    ("battle_start", 1, 1, 1300, -2, 0.5, "big", "", "進到戰鬥、第一波妖怪出現", "拍子木兩下＋太鼓一下：「喀、喀、咚！」", "拍子木、太鼓"),
    ("boss_warn", 1, 1, 2300, -4, 0.5, "big", "", "關主、討伐巨獸登場", "低沉的大鼓慢慢兩下，後面一聲遠遠的低吼和大鑼滾奏", "太鼓、大鑼滾奏、低沉的法螺或長號角"),
    ("danger", 2, 1, 480, -7, 0.9, "big", "", "妖怪快到防線了，約每秒重複一次", "像心跳的低音鼓「咚咚」，緊張但不煩", "手掌拍大鼓鼓面中央"),
    ("card_open", 1, 1, 750, -3, 0.2, "big", "card_open", "三選一的卡片翻出來", "三張厚紙牌依序甩出「唰唰唰」＋一點風鈴", "厚紙牌、風鈴"),
    ("card_pick", 1, 1, 520, -4, 0.1, "big", "card_pick", "選了一張卡", "紙牌拍在木桌上「啪」＋古箏兩個音往上", "紙牌拍桌、古箏"),
    ("enrage", 2, 1, 1300, -5, 0.3, "big", "enrage", "狂暴：妖怪變快", "一群小鼓急促加速，最後一聲低吼", "排鼓滾奏、低沉獸吼（可愛版，不恐怖）"),
    ("surge", 2, 1, 850, -6, 0.3, "big", "surge", "突進：妖怪往前衝", "一陣衝過去的風＋密集腳步", "強風、很多腳步踩泥土"),
    ("evolve", 2, 1, 1200, -6, 0.3, "big", "evolve", "進化：妖怪血量變多", "低音銅缽慢慢變大，結尾一聲鼓", "大銅缽摩擦、太鼓"),
    ("cskill_ready", 2, 1, 480, -9, 0.3, "ui", "", "指揮官技能冷卻好了", "一聲清亮的小銅鈴，提醒但不搶", "小銅鈴"),
    ("cskill_fire", 1, 1, 1500, -3, 0.3, "big", "raid_skill", "指揮官技能：烈焰彈，大火球往前衝", "吸一口氣 → 火轟地衝出去，由近到遠", "大風箱、噴火、太鼓"),
    ("cskill_water", 2, 1, 1600, -3, 0.3, "big", "raid_skill", "指揮官技能：寒潮，凍住妖怪", "大浪打過來，瞬間結冰，最後碎冰閃閃", "海浪、冰面裂開、風鈴"),
    ("cskill_wind", 2, 1, 1300, -3, 0.3, "big", "raid_skill", "指揮官技能：天風斬，好幾道風刃", "三道大風刃接連劃過，左右飛", "大刀揮空、強風、竹笛一聲"),
    ("cskill_earth", 2, 1, 1900, -2, 0.3, "big", "raid_skill", "指揮官技能：大地震", "地底隆隆響 → 地面裂開 → 石頭落下", "石頭滾動、太鼓滾奏、沙土"),
    ("cskill_thunder", 2, 1, 1700, -3, 0.3, "big", "raid_skill", "指揮官技能：召喚雷電，連續落雷", "一連四五下近雷，節奏不規則", "真實近雷"),
    ("raid_lava_centipede", 2, 1, 1700, -4, 0.3, "big", "raid_skill", "熔岩百足王：火雨", "很多火球落下，噼哩啪啦", "火堆爆裂、噴火"),
    ("raid_cloud_whale", 2, 1, 1900, -4, 0.3, "big", "raid_skill", "吞雲巨鯨：冰潮", "鯨魚低鳴＋大浪", "真實鯨魚叫聲、海浪、碎冰"),
    ("raid_storm_roc", 2, 1, 1700, -4, 0.3, "big", "raid_skill", "風暴魔鷲：刀羽風暴", "老鷹一聲尖鳴＋密集的刀刃風聲", "鷹叫、拍翅、刀揮空"),
    ("raid_drum_ape", 2, 1, 1700, -4, 0.3, "big", "raid_skill", "雷鼓巨猿：雷鼓震", "巨猿連續捶大鼓，最後一下帶雷聲", "太鼓快打五下、近雷"),
    ("raid_moss_tortoise", 2, 1, 1900, -4, 0.3, "big", "raid_skill", "千年苔龜：地裂", "大石頭慢慢磨開，最後裂一聲", "石磨、岩石裂開"),
])
group("revive", "復活（新功能，程式正在做）", "妖怪到終點、玩家快輸的時候，可以花金幣或寶石復活一次。", [
    ("revive_offer", 2, 1, 1300, -5, 0.5, "big", "", "跳出「要不要復活」", "時間慢下來的感覺：一聲銅缽，後面很低的心跳鼓一下", "銅缽、大鼓輕拍"),
    ("revive_ok", 2, 1, 1900, -3, 0.5, "big", "weapon_get", "復活成功，妖怪往後退", "一陣風把妖怪推回去，然後太鼓＋銅鈴，重新燃起來", "強風、太鼓、銅鈴、古箏上滑"),
])

WEAPONS = {
    "bow_light": "cannon hunter smartgun", "bow_heavy": "sniper", "xbow_light": "twin revolver gatling", "xbow_heavy": "beam", "bow_holy": "railgun holy",
    "throw_star": "scatter dart", "throw_needle": "shotgun", "throw_kunai": "phantom chrono", "throw_spear": "javelin lance", "throw_bag": "cluster",
    "throw_wheel": "chakram", "throw_gourd": "singularity",
    "blade_light": "knives venom", "blade_wave": "swordwave prism grid", "blade_ice": "cryo", "blade_thunder": "arc", "blade_draw": "iaido zantetsu", "blade_rain": "swordrain",
    "spear_thrust": "thorn rocket", "axe_swing": "axe", "whip_crack": "whip", "scythe_sweep": "scythe", "ice_spear": "icewall glacier", "quake": "quake",
    "wind_halberd": "tornado", "hammer_thunder": "orbital",
    "staff_fire": "grenade mortar mine", "staff_burst": "firecracker missile", "staff_thunder": "cloud", "staff_holy": "laser", "staff_bird": "bomber",
    "staff_sun": "sunflare", "staff_meteor": "meteor",
}

# (檔名, 批次, 秒數範圍, 速度, 舊檔, 用在哪, 一句話, 節奏, 樂器, 段落)
MUSIC = [
    ("battle_forest", 1, "45–75", "118", "battle", "第 26–50 關 森林", "清早衝進深山，腳步輕快、樹影一直往後退",
     "每拍都有低音鼓的四拍舞曲底，上面是切分的木頭打擊。現代民族舞曲的感覺",
     "低音鼓（框鼓或太鼓）、木鼓、馬林巴或竹琴的循環句、沙鈴、低音提琴撥弦、竹笛或陶笛主旋律",
     "前 8 小節只有節奏和木琴 → 8 小節笛子進來 → 8 小節全部樂器一起、鼓加密"),
    ("battle_snow", 1, "50–75", "84 BPM（鼓打半速）", "battle", "第 126–150 關 雪地", "一片白、很安靜，但每一步都很重",
     "慢而沉的大鼓打在第 1 和第 3 拍，中間用木頭和細沙鈴做快速的碎拍，留很多空白",
     "大鼓、手搖銅鈴、鐘琴或風鈴、大提琴長音、二胡（或小提琴模仿）唱主旋律、古箏點綴",
     "前 8 小節鐘琴＋大鼓 → 8 小節二胡主旋律 → 8 小節大提琴和古箏一起推高，再收回安靜接回開頭"),
    ("battle_volcano", 1, "45–70", "140", "battle", "第 151–175 關 火山", "地面在燒，不能停",
     "太鼓群不停往前推，低音弦短促反覆的十六分音符，第 2、4 拍有鐵砧。這首是八首裡最猛的",
     "太鼓群（大中小）、鐵砧、大鑼、大提琴和低音提琴短弓、低音銅管吹 3 個音的動機、嗩吶短句",
     "前 8 小節太鼓＋低音弦 → 8 小節銅管動機 → 4 小節只剩心跳鼓 → 8 小節全部爆開"),
    ("battle_grassland", 2, "50–75", "108", "battle", "第 1–25 關 草原（新玩家第一首聽到的）", "天氣好、出發去冒險，輕鬆又有精神",
     "拍手、腳踏和木箱鼓的律動，讓人想跟著點頭", "木箱鼓、拍手、月琴或三弦刷奏、竹笛、手鼓、低音提琴撥弦", "吉他般的刷奏開場 → 笛子主旋律 → 拍手加倍"),
    ("battle_beach", 2, "50–75", "100", "battle", "第 51–75 關 海邊", "海風、沙灘、熱帶夏天",
     "雷鬼動（dembow）的切分節奏，但全用真的鼓打", "康加鼓、拇指琴、烏克麗麗或月琴、沙鈴、拍手、陶笛口哨感的主旋律", "拇指琴循環 → 鼓進來 → 陶笛主旋律 → 全部一起"),
    ("battle_desert", 2, "50–75", "112", "battle", "第 76–100 關 沙漠", "烈日、駱駝隊、遠處有蜃樓",
     "手鼓快速的滾奏和切分，重音不在正拍上", "中東手鼓、鈴鼓、烏德琴或琵琶、低音框鼓、嗩吶（吹得慵懶）", "琵琶獨奏句 → 手鼓進來 → 嗩吶主旋律"),
    ("battle_waterfall", 2, "50–75", "124", "battle", "第 101–125 關 瀑布", "水往下沖，一路清爽",
     "流動感：古箏連續的十六分音符像水，底下的鼓很俐落", "古箏琶音、風鈴、小鼓鼓框、低音提琴、長笛", "古箏琶音 → 鼓＋低音 → 長笛和古箏對唱"),
    ("battle_city", 2, "50–75", "96 BPM（帶搖擺）", "battle", "第 176–200 關 城市（最後一章）", "夜市收攤後的老街，屋頂上有妖怪，又帥又有點神祕",
     "嘻哈式的搖擺鼓點，全用真鼓和木頭；每 4 小節有一下廟會鑼鼓", "木箱鼓、響板、低音提琴走句、三味線或月琴、鑼、鈸、遠遠的嗩吶", "低音走句＋響板 → 三味線主旋律 → 鑼鼓加入"),
    ("lobby", 2, "60–90", "88", "lobby", "登入和大廳", "回到村子裡，放鬆、溫暖，聽一小時也不膩",
     "很輕的律動，不要大鼓", "月琴或古箏、竹笛、拇指琴、輕沙鈴、大提琴長音", "主旋律要最好記，過關音樂會用到同一句"),
    ("loading", 2, "45–70", "72", "loading", "換場的讀取畫面", "走在兩個地方中間，安靜地等一下",
     "木魚輕輕的脈衝，不要鼓", "拇指琴、木魚、大提琴長音、古箏刮奏、風鈴", "玩家通常只聽到前 1–5 秒，開頭 5 秒就要好聽。整首音量要平均，不能忽大忽小"),
    ("boss", 2, "45–70", "132", "boss", "每 10 關的關主關", "大妖怪堵在路上，緊張、有氣勢，但不恐怖",
     "太鼓群＋低音弦反覆，第 4 小節結尾有一個所有樂器一起停的空拍", "太鼓、大鑼、大提琴短弓、低音銅管、古箏快速輪指", "低音弦 → 太鼓 → 主動機 → 空拍 → 全部"),
    ("raid", 2, "45–70", "144", "boss", "團隊討伐（限時 90 秒打巨獸）", "全村一起上，愈打愈快",
     "比 boss 更滿，每 8 小節多一層鼓", "全部太鼓、人聲齊喊「嘿！」、鑼鈸、銅管、嗩吶", "每一段都比前一段更滿，最滿的地方接回開頭也要順"),
    ("dungeon", 2, "50–75", "110", "battle", "金幣、碎片、寵物蛋、裝備四種副本", "鑽進藏寶洞，偷偷摸摸又興奮",
     "輕巧的撥弦和木頭，像踮腳走路", "低音提琴撥弦、木魚、馬林巴、三角鐵、小鈸、單簧管或笙短句", "踮腳的低音 → 木琴動機 → 小鑼鼓"),
]
# (檔名, 批次, 秒數範圍, 用在哪, 內容, 備註)
AMB = [
    ("amb_forest", 1, "35–50", "森林", "清晨鳥叫（近的 2～3 種、遠的一層）、樹葉沙沙、很遠的溪水", "鳥叫要不規則，不要每 5 秒重複同一聲"),
    ("amb_snow", 1, "35–50", "雪地", "空曠的冷風，偶爾一陣強風、樹枝上的雪掉下來", "風聲不要有哨音，會搶主旋律"),
    ("amb_volcano", 1, "35–50", "火山", "火堆的噼啪聲、岩漿咕嚕冒泡、很低的地鳴", "地鳴在 60–120 Hz，手機聽不到更低的"),
    ("amb_grassland", 2, "35–50", "草原", "草被風吹過、蟋蟀和蜜蜂、遠遠的牛鈴", ""),
    ("amb_beach", 2, "35–50", "海邊", "一波一波的浪（約 7 秒一波）、海鷗偶爾一聲", "循環點放在浪退下去的時候"),
    ("amb_desert", 2, "35–50", "沙漠", "乾燥的風帶著細沙、遠遠的駱駝鈴", ""),
    ("amb_waterfall", 2, "35–50", "瀑布", "大片水聲在後面，近處有水滴", "水聲是全頻段，把 1–4 kHz 降低 4 dB 左右，才不會蓋住音效"),
    ("amb_city", 2, "35–50", "城市", "夜晚的老街：蟋蟀、遠處攤販、風吹燈籠和招牌的木頭聲", "不要汽車、喇叭、聽得懂的人話"),
    ("amb_lobby", 2, "35–50", "登入和大廳", "村莊：小鳥、風鈴、遠遠的雞叫和小孩笑聲", ""),
    ("amb_dungeon", 2, "35–50", "四種副本", "山洞裡的水滴和回音、很輕的風", ""),
]
# (檔名, 批次, 秒數範圍, 用在哪, 感覺, 編排)
JINGLE = [
    ("jingle_win", 1, "7–9", "通關結算", "打贏了！想跟旁邊的人擊掌",
     "0 秒就是一聲太鼓＋大鑼（畫面這時候放金光和彩紙）→ 1 秒起古箏上滑音帶出 4 小節主旋律，拍手和鼓一起 → 最後一個長音加風鈴，2 秒內自然收掉。速度約 120，五聲音階大調"),
    ("jingle_lose", 1, "5–7", "失守結算", "可惜！但馬上想再來一次，不要悲慘",
     "0 秒一聲悶的大鼓，節奏像洩氣一樣慢下來 → 大提琴或二胡往下走 4 個音 → 最後停在**沒有結束感**的音上，古箏輕輕往上勾兩個音，像在說「再一次？」"),
]

#: 自己的配樂還沒交的時候，先借用已經交的新配樂。舊的合成音樂 battle.ogg、boss.ogg 已經拿掉
BORROW = {"desert": "battle_volcano", "city": "battle_snow"}
SCENES = {
    "biome": {b: {"music": list(dict.fromkeys(["battle_" + b, BORROW.get(b, "battle_forest")])), "amb": ["amb_" + b]} for b in ("grassland", "forest", "beach", "desert", "waterfall", "snow", "volcano", "city")},
    "lobby": {"music": ["lobby"], "amb": ["amb_lobby"]},
    "loading": {"music": ["loading"]},
    "boss": {"music": ["boss", "battle_volcano"]},
    "raid": {"music": ["raid", "boss", "battle_volcano"]},
    "dungeon": {"music": ["dungeon", "battle_forest"], "amb": ["amb_dungeon"]},
    "raid_amb": {"lava_centipede": "amb_volcano", "cloud_whale": "amb_beach", "storm_roc": "amb_desert", "drum_ape": "amb_forest", "moss_tortoise": "amb_waterfall"},
}
#: 同一類最多同時幾個聲音（超過就停掉同類最舊的，不會搶走別類的）
MAX = {"hit": 3, "weapon": 5, "pet": 2, "kill": 3, "blast": 3, "ui": 3, "reward": 4, "big": 3}


def file_names(e) -> list[str]:
    return [f"{e['id']}_{i}.wav" for i in range(1, e["n"] + 1)]


def runtime() -> dict:
    sfx = {e["id"]: {"db": e["db"], "gap": e["gap"], "cat": e["cat"], "fb": e["fb"]} for e in S}
    # 舊的結算短音效：結算音樂還沒交，或玩家關掉音樂時用
    sfx["clear"] = {"db": 0, "gap": 0.3, "cat": "big", "fb": "clear"}
    sfx["defeat"] = {"db": 0, "gap": 0.3, "cat": "big", "fb": "defeat"}
    weapons = {w: "w_" + fam for fam, ws in WEAPONS.items() for w in ws.split()}
    return {"_note": "由 tools/sfx/audio_spec.py 產生，不要手改。", "max": MAX, "sfx": sfx, "weapons": weapons, "scenes": SCENES,
            "jingles": {"win": {"file": "jingle_win", "fb": "clear"}, "lose": {"file": "jingle_lose", "fb": "defeat"}}}


def files() -> list[dict]:
    out = []
    for e in S:
        for f in file_names(e):
            out.append({"path": "sfx/" + f, "batch": e["batch"], "kind": "sfx", "max_ms": e["ms"]})
    for kind, rows, folder in (("music", MUSIC, "music"), ("ambience", AMB, "music"), ("jingle", JINGLE, "music")):
        for r in rows:
            lo, hi = (float(v) for v in r[2].split("–"))
            out.append({"path": f"{folder}/{r[0]}.ogg", "batch": r[1], "kind": kind, "min_s": lo, "max_s": hi})
    return out


def tables(batch: int) -> str:
    t = []
    for key, title, note in GROUPS:
        rows = [e for e in S if e["group"] == key and e["batch"] == batch]
        if not rows:
            continue
        t.append(f"#### {title}（{len(rows)} 種，{sum(e['n'] for e in rows)} 個檔）\n\n{note}\n")
        t.append("| 檔名 | 最長 | 用在哪 | 要的感覺 | 真實聲源 |\n|---|---|---|---|---|")
        for e in rows:
            nm = f"`{e['id']}_1`" + (f"～`_{e['n']}`" if e["n"] > 1 else "")
            t.append(f"| {nm} | {e['ms'] / 1000:g} 秒 | {e['where']} | {e['feel']} | {e['src']} |")
        t.append("")
    m = [r for r in MUSIC if r[1] == batch]
    t.append(f"#### 配樂（{len(m)} 首，循環）\n")
    for r in m:
        t.append(f"**`{r[0]}.ogg`**：{r[5]}\n\n- **畫面**：{r[6]}\n- **速度**：{r[3] if "BPM" in r[3] else r[3] + " BPM"}，{r[2]} 秒\n- **節奏**：{r[7]}\n- **樂器**：{r[8]}\n- **段落**：{r[9]}\n")
    a = [r for r in AMB if r[1] == batch]
    t.append(f"#### 環境聲（{len(a)} 個，循環，跟配樂同時播）\n\n| 檔名 | 場景 | 內容 | 注意 |\n|---|---|---|---|")
    t += [f"| `{r[0]}.ogg` | {r[3]} | {r[4]} | {r[5]} |" for r in a]
    j = [r for r in JINGLE if r[1] == batch]
    if j:
        t.append(f"\n#### 結算音樂（{len(j)} 首，不循環）\n")
        t += [f"**`{r[0]}.ogg`**：{r[3]}，{r[2]} 秒\n\n- **感覺**：{r[4]}\n- **編排**：{r[5]}\n" for r in j]
    return "\n".join(t)


def counts() -> str:
    fs = files()
    n = lambda b, k: sum(1 for f in fs if f["batch"] == b and f["kind"] == k)
    names = [("音效", "sfx"), ("配樂", "music"), ("環境聲", "ambience"), ("結算音樂", "jingle")]
    rows = ["| | " + " | ".join(a for a, _ in names) + " | 合計 |", "|---|" + "---|" * 5]
    for b, t in ((1, "**第一批（已收到）**"), (2, "第二批（現在做）")):
        rows.append(f"| {t} | " + " | ".join(str(n(b, k)) for _, k in names) + f" | **{sum(1 for f in fs if f['batch'] == b)}** |")
    rows.append("| 全部 | " + " | ".join(str(n(1, k) + n(2, k)) for _, k in names) + f" | **{len(fs)}** |")
    return "\n".join(rows)


def main() -> int:
    ids = [e["id"] for e in S]
    assert len(ids) == len(set(ids)), "檔名重複"
    fams = {i[2:] for i in ids if i.startswith("w_")}
    assert fams == set(WEAPONS), fams ^ set(WEAPONS)
    db = re.search(r"const ORDER: Array\[String\] = \[(.*?)\]", (ROOT / "scripts/data/weapon_db.gd").read_text("utf-8"), re.S)[1]
    assert sorted(re.findall(r'"(\w+)"', db)) == sorted(runtime()["weapons"]), "武器清單和 weapon_db.gd 不一致"
    doc = DOC.read_text("utf-8")
    for tag, text in (("counts", counts()), ("batch1", tables(1)), ("batch2", tables(2))):
        doc = re.sub(rf"(<!-- {tag} -->).*?(<!-- /{tag} -->)", lambda m: m[1] + "\n" + text + "\n" + m[2], doc, flags=re.S)
    out = {ROOT / "data/audio.json": json.dumps(runtime(), ensure_ascii=False, indent=1) + "\n",
           ROOT / "docs/audio_files.json": json.dumps(files(), ensure_ascii=False, indent=0) + "\n", DOC: doc}
    bad = [p for p, t in out.items() if not p.exists() or p.read_text("utf-8") != t]
    if "--check" in sys.argv:
        for p in bad:
            print("需要重新產生：", p.relative_to(ROOT))
        return 1 if bad else 0
    for p, t in out.items():
        p.write_text(t, "utf-8")
    print(counts())
    return 0


if __name__ == "__main__":
    sys.exit(main())
