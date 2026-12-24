#!/usr/bin/env python3
"""去掉怪物原圖肚子上的深色區（早期規格留給血量數字用的，0.13.1 起數字有粗黑框，不再需要）。

REN 12/24：大廳、關卡詳情看到每隻怪物中間都有一塊黑影。
做法（tools/art/belly_fix_lib.py）：
  soft：柔邊的暗影，找出暗區後用周圍的身體顏色平滑補上，再把裡面的描邊線畫回去。
  oval：邊緣清楚的深藍橢圓，只補橢圓本身。
  oval+soft：先補橢圓，再補橢圓外圍一圈暗影。
需要 numpy、scipy、Pillow。從 git 的原圖重算，結果蓋回 assets/art：
  python3 tools/art/clean_belly.py           # 全部
  python3 tools/art/clean_belly.py tanuki    # 只做名稱含 tanuki 的
"""
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import belly_fix_lib as lib  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# 改之前的原圖版本（0.13.3）
SOURCE_REV = "930f670"

PLAN = {
    "monster_tanuki": "soft", "monster_kappa": "soft", "monster_ghoul": "soft", "monster_snowball": "soft",
    "monster_salamander": "soft", "monster_poltergeist": "soft", "monster_water_monkey": "soft",
    "monster_fox_lantern": "oval", "monster_antler_king": "oval", "monster_riddle_sphinx": "oval",
    "monster_smoke_genie": "oval", "monster_jackal_envoy": "oval", "monster_falls_jiao": "oval",
    "monster_mist_kelpie": "oval", "monster_flame_djinn": "oval", "monster_eight_head_serpent": "oval",
    "monster_night_count": "oval", "monster_tentacle_lord": "oval", "monster_headless_rider": "oval",
    "monster_hen_hut_hag": "oval",
    "monster_ridge_ape": "oval+soft", "monster_frost_wolf": "oval+soft", "monster_icicle_princess": "oval+soft",
    "monster_kodama": "oval+soft",
}


def main() -> None:
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    spots = json.load(open(os.path.join(ROOT, "data", "label_spots.json"), encoding="utf-8"))
    tmp = tempfile.mkdtemp()
    for name, mode in PLAN.items():
        if only and only not in name:
            continue
        rel = "assets/art/%s.webp" % name
        src = os.path.join(tmp, name + "_src.webp")
        with open(src, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", ROOT, "show", "%s:%s" % (SOURCE_REV, rel)]))
        dst = os.path.join(ROOT, rel)
        if mode == "soft":
            lib.fix(src, spots[name], dst)
        elif mode == "oval":
            lib.fix(src, spots[name], dst, mode="oval")
        else:
            mid = os.path.join(tmp, name + "_mid.webp")
            lib.fix(src, spots[name], mid, mode="oval")
            if lib.fix(mid, spots[name], dst, thr=0.7) is None:
                os.replace(mid, dst)
        print("ok", name, mode)


if __name__ == "__main__":
    main()
