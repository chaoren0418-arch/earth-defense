#!/usr/bin/env python3
"""去掉怪物原圖肚子上的深色區（早期規格留給血量數字用的，0.13.1 起數字有粗黑框，不再需要）。

REN 12/24：大廳、關卡詳情看到每隻怪物中間都有一塊黑影。
做法（tools/art/belly_fix_lib.py）：
  oval：邊緣清楚的深藍橢圓，只補橢圓本身。
  lift：柔邊的半透明暗影，只提亮（底下的內容被蓋掉，還原不了）。
  每隻用哪一種、結果乾不乾淨寫在下面的 PLAN。
需要 numpy、scipy、Pillow。從 git 的原圖重算，結果蓋回 assets/art：
  python3 tools/art/clean_belly.py           # 全部
  python3 tools/art/clean_belly.py tanuki    # 只做名稱含 tanuki 的
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import belly_fix_lib as lib  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
# 改之前的原圖版本（0.13.3）
SOURCE_REV = "930f670"

# 每隻的處理和結果（12/24 第二次，逐隻在大廳大小、淺色 #E2D6BE 和深色 #141A36 兩種底檢查）：
#   oval：只補深藍橢圓。clean 是看不出補過，muse 是補的地方看得出一塊平平的顏色（要 Muse 重畫）
#   lift：柔邊暗影只能提亮，剩一層淡陰影（要 Muse 重畫）
#   oval+lift：先補橢圓，再把外圍的暗影提亮（要 Muse 重畫）
#   keep：用原圖（煙霧燈魔的「橢圓」是透明破洞，不是黑影，第十六批重畫）
#   無頭騎士原圖看不出黑影，程式找不到深藍橢圓，等於沒改
PLAN = {
    "monster_kodama": ("oval", "clean"),
    "monster_eight_head_serpent": ("oval", "clean"),
    "monster_mist_kelpie": ("oval", "muse"),
    "monster_jackal_envoy": ("oval", "clean"),
    "monster_flame_djinn": ("oval", "clean"),
    "monster_fox_lantern": ("oval", "clean"),
    "monster_antler_king": ("oval", "muse"),
    "monster_riddle_sphinx": ("oval", "muse"),
    "monster_falls_jiao": ("oval", "muse"),
    "monster_night_count": ("oval", "clean"),
    "monster_tentacle_lord": ("oval", "clean"),
    "monster_headless_rider": ("oval", "clean"),
    "monster_hen_hut_hag": ("oval", "muse"),
    "monster_frost_wolf": ("oval", "clean"),
    "monster_icicle_princess": ("oval", "clean"),
    "monster_ridge_ape": ("oval+lift", "muse"),
    "monster_tanuki": ("lift", "muse"),
    "monster_kappa": ("lift", "muse"),
    "monster_ghoul": ("lift", "muse"),
    "monster_snowball": ("lift", "muse"),
    "monster_salamander": ("lift", "muse"),
    "monster_poltergeist": ("lift", "muse"),
    "monster_water_monkey": ("lift", "muse"),
    "monster_smoke_genie": ("keep", "muse"),
}


def main() -> None:
    only = sys.argv[1] if len(sys.argv) > 1 else ""
    spots = json.load(open(os.path.join(ROOT, "data", "label_spots.json"), encoding="utf-8"))
    tmp = tempfile.mkdtemp()
    for name, (mode, _result) in PLAN.items():
        if only and only not in name:
            continue
        rel = "assets/art/%s.webp" % name
        src = os.path.join(tmp, name + "_src.webp")
        with open(src, "wb") as f:
            f.write(subprocess.check_output(["git", "-C", ROOT, "show", "%s:%s" % (SOURCE_REV, rel)]))
        dst = os.path.join(ROOT, rel)
        if mode == "keep":
            shutil.copyfile(src, dst)
        elif mode == "oval":
            # 木靈的暗區是深綠色，不是深藍
            lib.fix(src, spots[name], dst, mode="oval", navy=name != "monster_kodama")
        elif mode == "lift":
            lib.lift(src, spots[name], dst, smin=0.12)
        else:
            mid = os.path.join(tmp, name + "_mid.webp")
            lib.fix(src, spots[name], mid, mode="oval")
            lib.lift(mid, spots[name], dst, smin=0.12)
        print("ok", name, mode, _result)


if __name__ == "__main__":
    main()
