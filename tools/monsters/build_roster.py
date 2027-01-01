#!/usr/bin/env python3
"""200 關的妖怪名單 → 遊戲資料、名稱文字、給 Muse 的表格（0.13.10，REN 2027-01-01：每一關應該有不同的妖怪）。

來源：tools/monsters/roster.tsv（一行一隻；改名單只改這個檔）。
產生：
  data/stage_monsters.json        stages＝每一關的妖怪；stand_in＝那隻還沒有圖時先用哪一隻（只用已有圖的 28 隻重排）；tint＝代表色
  tools/i18n/phase18/monsters.txt 名稱（再用 tools/i18n/add_strings.py 加進翻譯表）
  --table 從 到                   印出規格用的 Markdown 表格（屬性照 Balance.stage_elements 的算法算出來）

替身怎麼排：每一關都不同，同一隻再出現的間隔盡量長（搜尋得到的最大間隔會印出來）；關主關固定是那一章的關主，
已經有圖的一般怪固定在自己的關卡；前 9 關優先用可愛的一般怪。
"""
import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ELEM = {"fire": "火", "water": "水", "wind": "風", "earth": "地", "thunder": "雷"}


def rows():
    out = []
    for line in (ROOT / "tools/monsters/roster.tsv").read_text(encoding="utf-8").splitlines():
        if line.strip() and not line.startswith("#"):
            k = [x.strip() for x in line.split("|")]
            assert len(k) == 9, line
            out.append(dict(zip("stage id name origin look main sub body side".split(), [int(k[0])] + k[1:])))
    return out


def fnv(s):
    h = 2166136261
    for c in s.encode():
        h = ((h ^ c) * 16777619) & 0xFFFFFFFF
    return h


def element(stage, cfg, track=0):
    order = cfg["elements"]["order"]
    return order[fnv(f"elem|{stage}|{track}") % len(order)]


def has_art(kind, mid):
    return any((ROOT / "assets/art" / f"{kind}_{mid}{e}").exists() for e in (".webp", ".png"))


# 替身的屬性感：這些妖怪放在這些屬性的關會很奇怪（雪人是火屬性、火蜥蜴是水屬性），有別隻可用就避開
CLASH = {"snowball": "fire", "icicle_princess": "fire", "frost_wolf": "fire", "ridge_ape": "fire", "falls_jiao": "fire", "mist_kelpie": "fire", "sea_monk": "fire",
         "kappa": "fire", "water_monkey": "fire", "tentacle_lord": "fire", "salamander": "water", "flame_djinn": "water", "eight_head_serpent": "water", "nian_lion": "water"}
# 最後的關主留到後面才出現；前面幾關先不拿來當替身（章節關主第一次出場才有份量）
NOT_BEFORE = {"chaos_king": 60, "night_count": 30, "headless_rider": 20}


def arrange(fixed, pool, cute, elem, n=200):
    """fixed：{關: id}（不能動）。回傳 (最小間隔, 每關的 id)。"""
    for gap in range(len(pool) - 1, 2, -1):
        for seed in range(1500):
            rng = random.Random(gap * 1000 + seed)
            seq, last, ok = {}, {}, True
            for s in range(1, n + 1):
                if s in fixed:
                    if s - last.get(fixed[s], -999) < gap:
                        ok = False
                        break
                    seq[s] = fixed[s]
                else:
                    nxt = lambda i: min((f for f in fixed if f > s and fixed[f] == i), default=9999)
                    c = [i for i in pool if s - last.get(i, -999) >= gap and nxt(i) - s >= gap and s >= NOT_BEFORE.get(i, 0)]
                    if not c:
                        ok = False
                        break
                    if s < 10 and [i for i in c if i in cute]:
                        c = [i for i in c if i in cute]
                    c = [i for i in c if CLASH.get(i) != elem[s]] or c
                    # 越久沒出現的越優先，差不多久的隨機挑；下一次固定出場越近的越要先用掉
                    seq[s] = min(c, key=lambda i: (last.get(i, -40) + rng.random() * 12, nxt(i)))
                last[seq[s]] = s
            if ok:
                return gap, seq
    raise SystemExit("排不出來")


def main():
    cfg = json.loads((ROOT / "data/balance.json").read_text(encoding="utf-8"))
    rs = rows()
    bosses = [b["id"] for b in cfg["bestiary"]["bosses"]]
    if "--table" in sys.argv:
        i = sys.argv.index("--table")
        a, b = int(sys.argv[i + 1]), int(sys.argv[i + 2])
        print("| 關 | 檔名（頭／身體） | 名字 | 屬性 | 取材 | 頭像造型 | 主色／輔色 | 身體：看得到的月牙 | 身體兩側 |\n|---|---|---|---|---|---|---|---|---|")
        for r in rs:
            if a <= r["stage"] <= b and r["look"] != "已完成":
                print(f"| {r['stage']} | `monster_{r['id']}`<br>`chain_node_{r['id']}` | {r['name']} | {ELEM[element(r['stage'], cfg)]} | {r['origin']} | {r['look']} | {r['main']}／{r['sub']} | {r['body']} | {r['side']} |")
        return
    stages = {r["stage"]: r["id"] for r in rs}
    assert sorted(stages) == [s for s in range(1, 201) if s % 10], "每一關剛好一隻"
    assert len(set(stages.values()) | set(bosses)) == 200, "200 隻不能重複"
    old = [r["id"] for r in rs if r["look"] == "已完成"]
    fixed = {10 * (i + 1): b for i, b in enumerate(bosses)}
    fixed.update({s: m for s, m in stages.items() if m in old})
    gap, seq = arrange(fixed, old + bosses, old, {s: element(s, cfg) for s in range(1, 201)})
    # 關主關的其他長龍（沒有帶關主的那幾條）也要有一隻：挑前後最久沒出現的一般怪
    lead = dict(seq)
    for s in fixed:
        if s % 10 == 0:
            far = lambda m: min((abs(s - t) for t, x in lead.items() if x == m), default=999)
            seq[s] = max(old, key=far)
    tint = {}
    for r in rs:
        if r["look"] != "已完成":
            tint[r["id"]] = [round(int(r["main"][k:k + 2], 16) / 255, 2) for k in (1, 3, 5)]
    for k, v in cfg["bestiary"]["normal_by_biome"].items():
        tint[v["id"]] = v["tint"]
    for v in cfg["bestiary"]["bosses"]:
        tint[v["id"]] = v["tint"]
    data = {"_note": "由 tools/monsters/build_roster.py 產生，不要手改。stages：第 1～200 關的妖怪（第 10、20…關空白＝章節關主）；有 monster_<id> 和 chain_node_<id> 兩張圖就自動用，沒有就用 stand_in 同一格的替身。",
            "stages": [stages.get(s, "") for s in range(1, 201)], "stand_in": [seq[s] for s in range(1, 201)], "tint": tint}
    body = json.dumps(data, ensure_ascii=False, indent=None, separators=(", ", ": "))
    body = body.replace('", "stages": ', '",\n"stages": ').replace('"stand_in": ', '\n"stand_in": ').replace('"tint": ', '\n"tint": ')
    (ROOT / "data/stage_monsters.json").write_text(body + "\n", encoding="utf-8")
    with (ROOT / "tools/i18n/phase18/monsters.txt").open("w", encoding="utf-8") as f:
        f.write("# 0.13.10：每一關的妖怪名稱（tools/monsters/build_roster.py 產生）\n")
        for r in rs:
            if r["look"] != "已完成":
                f.write(f"monster.{r['id']}.name|第 {r['stage']} 關的妖怪（取材{r['origin']}）|{r['name']}\n")
    missing = [r["stage"] for r in rs if not (has_art("monster", r["id"]) and has_art("chain_node", r["id"]))]
    bad = [s for s in range(1, 201) if s not in fixed and CLASH.get(lead[s]) == element(s, cfg)]
    print("屬性感不合的替身：", bad)
    print(f"替身同一隻最少隔 {gap} 關；還沒有圖的關 {len(missing)} 關")
    print("第 1～30 關：", " ".join(f"{s}{lead[s]}" for s in range(1, 31)))


if __name__ == "__main__":
    main()
