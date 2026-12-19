#!/usr/bin/env python3
"""建置字型：核心字型（跟遊戲本體一起出貨）與各語言的字型語言包。

需要：pip install fonttools brotli；要產生 .pck 時再設定環境變數 GODOT。

    python3 tools/fonts/build_fonts.py            # 產生全部，並檢查每個語系的字都有字型
    python3 tools/fonts/build_fonts.py --check    # 只檢查字型覆蓋，不寫檔
    python3 tools/fonts/build_fonts.py --mode used  # 語言包只放翻譯表用到的字（最小，但改文案就要重下載）

產出：
    i18n/fonts/core_latin.woff2   核心：拉丁字母（英、越南及歐美語言）＋常用符號
    i18n/fonts/names_<pack>.woff2 核心：語言選單上各語言自己的名稱（例如「日本語」「한국어」），每個約 1 KB
    i18n/fonts/pack_<pack>.woff2  核心：目前開放的語系（locales.json 的 enabled）用的中日韓字型，內建不用下載
    dist/packs/<pack>.pck         語言包：中日韓字型，切換語言時才下載
    dist/packs/manifest.json      語言包清單：檔名、大小、SHA-256，伺服器照這份提供下載

語言包預設收「標準常用字集」（繁中 Big5 常用字、簡中 GB2312 一級字、日文 JIS 第一水準、
韓文 KS X 1001 韓文音節）再加上翻譯表用到的字：之後新增文案幾乎不用改語言包，玩家不必重下載。
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import io
import json
import os
import subprocess
import sys
import tarfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / ".cache" / "fonts"
FONT_OUT = ROOT / "i18n" / "fonts"
PACK_SRC = ROOT / ".cache" / "pack_src"
PACK_OUT = ROOT / "dist" / "packs"
sys.path.insert(0, str(ROOT / "tools" / "i18n"))

import build_i18n  # noqa: E402

CORE_RANGES = [
    (0x0020, 0x007E), (0x00A0, 0x024F), (0x0300, 0x036F), (0x1E00, 0x1EFF),
    (0x2000, 0x206F), (0x20A0, 0x20CF), (0x2100, 0x214F), (0x2190, 0x21FF), (0x2200, 0x22FF),
    (0x25A0, 0x25FF),
]
# 中日韓語言包都加上的通用符號：全形標點、CJK 標點
CJK_COMMON_RANGES = [(0x0020, 0x007E), (0x3000, 0x303F), (0xFF00, 0xFFEF), (0x2000, 0x206F), (0x2190, 0x21FF)]


def charset(name: str) -> set[int]:
    """用 Python 內建的編碼表產生標準常用字集，不需要另外下載字表。"""
    def decode_rows(codec: str, leads: range, trails: list[int]) -> set[int]:
        out = set()
        for lead in leads:
            for trail in trails:
                try:
                    ch = bytes([lead, trail]).decode(codec)
                except UnicodeDecodeError:
                    continue
                out.update(ord(c) for c in ch)
        return out

    euc_trails = list(range(0xA1, 0xFF))
    if name == "big5_level1":  # 常用國字 5401 字＋符號
        big5_trails = list(range(0x40, 0x7F)) + list(range(0xA1, 0xFF))
        return decode_rows("big5", range(0xA1, 0xA4), big5_trails) | decode_rows("big5", range(0xA4, 0xC7), big5_trails)
    if name == "gb2312_level1":  # 一級漢字 3755 字＋符號
        return decode_rows("gb2312", range(0xA1, 0xAA), euc_trails) | decode_rows("gb2312", range(0xB0, 0xD8), euc_trails)
    if name == "jisx0208_level1":  # 第一水準漢字 2965 字＋假名＋符號
        return decode_rows("euc_jp", range(0xA1, 0xA9), euc_trails) | decode_rows("euc_jp", range(0xB0, 0xD0), euc_trails)
    if name == "ksx1001_hangul":  # 韓文音節 2350 字＋符號
        return decode_rows("euc_kr", range(0xA1, 0xAD), euc_trails) | decode_rows("euc_kr", range(0xB0, 0xC9), euc_trails)
    raise ValueError(name)


def ranges_to_set(ranges) -> set[int]:
    out = set()
    for lo, hi in ranges:
        out.update(range(lo, hi + 1))
    return out


def fetch_package(name: str, spec: dict) -> Path:
    """從 npm 下載 Fontsource 套件並驗證 SHA-512，解壓到 .cache。"""
    target = CACHE / f"{name}-{spec['version']}"
    if target.exists():
        return target
    url = f"https://registry.npmjs.org/@fontsource/{name}/-/{name}-{spec['version']}.tgz"
    print(f"下載 {url}")
    with urllib.request.urlopen(url, timeout=300) as r:
        data = r.read()
    algo, _, expected = spec["integrity"].partition("-")
    digest = base64.b64encode(hashlib.new(algo, data).digest()).decode()
    if digest != expected:
        sys.exit(f"{name} 檢查碼不符，停止")
    target.mkdir(parents=True)
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        for m in tar.getmembers():
            if m.isfile() and m.name.startswith("package/files/") and m.name.endswith(".woff2"):
                m.name = Path(m.name).name
                tar.extract(m, target, filter="data")
    return target


def merged_font(name: str, spec: dict, weight: int) -> Path:
    """Fontsource 把字型拆成很多小檔，這裡合回一個完整字型。"""
    from fontTools.merge import Merger
    from fontTools.ttLib import TTFont

    out = CACHE / f"{name}-{spec['version']}-{weight}.ttf"
    if out.exists():
        return out
    pkg = fetch_package(name, spec)
    if spec["files"] == "numbered":
        files = sorted(pkg.glob(f"{name}-[0-9]*-{weight}-normal.woff2"), key=lambda p: int(p.name.split("-")[-3]))
    else:
        files = [pkg / f"{name}-{sub}-{weight}-normal.woff2" for sub in spec["files"]]
    tmp = []
    for i, f in enumerate(files):
        t = TTFont(f)
        t.flavor = None
        p = CACHE / f"_chunk_{name}_{i}.ttf"
        t.save(p)
        tmp.append(str(p))
    font = Merger().merge(tmp)
    font.save(out)
    for p in tmp:
        os.remove(p)
    return out


def subset(src: Path, codepoints: set[int], out: Path) -> set[int]:
    """把字型裁成只含指定的字，存成 WOFF2。回傳實際有收進去的字。"""
    from fontTools import subset as fts
    from fontTools.ttLib import TTFont

    font = TTFont(src)
    available = set(font.getBestCmap().keys())
    keep = codepoints & available
    opts = fts.Options()
    opts.flavor = "woff2"
    opts.hinting = False
    opts.desubroutinize = True
    opts.layout_features = ["kern", "liga", "calt", "ccmp", "locl", "mark", "mkmk", "vert", "vrt2", "palt"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    sub = fts.Subsetter(opts)
    sub.populate(unicodes=sorted(keep))
    sub.subset(font)
    out.parent.mkdir(parents=True, exist_ok=True)
    font.flavor = "woff2"
    # 不要寫入建置時間，同樣的輸入才會得到完全相同的檔案（語言包的 SHA-256 才不會每次都變）。
    font.recalcTimestamp = False
    font.save(out)
    return keep


def locale_chars(entries: dict, locale: str) -> set[int]:
    out = set()
    for text in build_i18n.all_texts(entries, locale):
        for ch in text:
            if ch not in "{}":
                out.add(ord(ch))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="只檢查字型覆蓋，不寫檔")
    ap.add_argument("--mode", choices=["stable", "used"], default="stable")
    args = ap.parse_args()
    sources = json.loads((ROOT / "tools" / "fonts" / "sources.json").read_text(encoding="utf-8"))
    weight = int(sources["weight"])
    loc = build_i18n.load_locales()
    _, rows = build_i18n.load_table()
    entries = build_i18n.group_entries(rows)
    report = {}
    problems = []

    # 核心拉丁字型
    core_src = merged_font("noto-sans", sources["sources"]["noto-sans"], weight)
    core_want = ranges_to_set(CORE_RANGES)
    for code, info in loc["locales"].items():
        if code in loc["shipped"] and not info.get("font_pack"):
            core_want |= locale_chars(entries, code)
    core_path = FONT_OUT / "core_latin.woff2"
    core_have = subset(core_src, core_want, core_path) if not args.check else set()
    report["core_latin.woff2"] = core_path.stat().st_size if core_path.exists() else 0

    # 語言名稱小字型：每個上架語系的名稱用該語系的字型（例如「日本語」用日文字型），每個只有 1 KB 左右
    for code in loc["shipped"]:
        info = loc["locales"][code]
        pack = info.get("font_pack")
        if not pack:
            continue
        src_name = loc["font_packs"][pack]["source"]
        src = merged_font(src_name, sources["sources"][src_name], weight)
        out = FONT_OUT / f"names_{pack}.woff2"
        if not args.check:
            subset(src, {ord(c) for c in info["native"]}, out)
            report[out.name] = out.stat().st_size

    # 語言包
    manifest = {"version": 1, "packs": {}}
    for pack, cfg in loc["font_packs"].items():
        src = merged_font(cfg["source"], sources["sources"][cfg["source"]], weight)
        want = ranges_to_set(CJK_COMMON_RANGES)
        for code in cfg["locales"]:
            want |= locale_chars(entries, code)
        if args.mode == "stable":
            want |= charset(cfg["charset"])
        out = PACK_SRC / pack / "font.woff2"
        have = subset(src, want, out) if not args.check else set()
        if not args.check:
            report[f"{pack} 字型"] = out.stat().st_size
            for code in cfg["locales"]:
                missing = locale_chars(entries, code) - have - core_have
                if missing:
                    problems.append(f"{code}: 字型缺 {''.join(sorted(chr(c) for c in missing))}")
            manifest["packs"][pack] = {"file": f"{pack}.pck", "locales": cfg["locales"], "chars": len(have)}
            # 開放中的語系（locales.json 的 enabled）字型直接跟遊戲本體一起出貨，不用下載：
            # 網頁版沒有系統字型可以退回，沒內建就會變成方塊。
            bundled = FONT_OUT / f"pack_{pack}.woff2"
            if any(code in loc.get("enabled", []) for code in cfg["locales"]):
                bundled.write_bytes(out.read_bytes())
                report[bundled.name] = bundled.stat().st_size
            elif bundled.exists():
                bundled.unlink()

    if args.check:
        print("（--check 只在已產生字型後有意義，請先跑一次不加參數）")
        return 0

    # 用 Godot 把字型包成 .pck
    godot = os.environ.get("GODOT")
    if godot:
        PACK_OUT.mkdir(parents=True, exist_ok=True)
        subprocess.run([godot, "--headless", "--path", str(ROOT), "--script", "res://tools/fonts/make_packs.gd", "--",
                        str(PACK_SRC), str(PACK_OUT)], check=True, capture_output=True, timeout=600)
        for pack, entry in manifest["packs"].items():
            data = (PACK_OUT / entry["file"]).read_bytes()
            entry["size"] = len(data)
            entry["sha256"] = hashlib.sha256(data).hexdigest()
            report[entry["file"]] = len(data)
        (PACK_OUT / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    else:
        print("沒有設定 GODOT，略過 .pck 打包")

    for name, size in report.items():
        print(f"{name:<22} {size / 1024:8.1f} KB")
    for p in problems:
        print("錯誤：" + p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
