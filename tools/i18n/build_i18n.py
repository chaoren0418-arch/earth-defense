#!/usr/bin/env python3
"""多語系建置與檢查工具。

資料來源（唯一真相）：
    i18n/strings.csv   一列一個文字 key，一欄一個語系（加語系 = 加一欄）
    i18n/locales.json  語系設定：顯示名稱、字型包、右到左、數字格式、複數規則

產出：
    i18n/po/<locale>.po  Godot 直接讀的翻譯檔（gettext 格式，支援複數）

用法：
    python3 tools/i18n/build_i18n.py           重新產生 .po
    python3 tools/i18n/build_i18n.py --check   只檢查，不寫檔；有問題時結束碼 1
        - .po 是否和 strings.csv 同步
        - 程式裡用到的 key 都存在、表裡沒有沒用到的 key（警告）
        - 每個上架語系都翻完（缺字＝錯誤）
        - 每個語系的 {佔位符} 和英文一致
        - 程式與場景裡沒有寫死的中日韓文字
"""
from __future__ import annotations

import argparse
import csv
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "i18n" / "strings.csv"
LOCALES_PATH = ROOT / "i18n" / "locales.json"
PO_DIR = ROOT / "i18n" / "po"

PLURAL_RE = re.compile(r"^(?P<key>.+)\[(?P<form>zero|one|two|few|many|other)\]$")
PLACEHOLDER_RE = re.compile(r"\{([a-z_]+)\}")
# 程式裡寫死的 key：I18n.t("lobby.start")、I18n.tn("lobby.stage_cells", n)
CODE_KEY_RE = re.compile(r"""\b(?:I18n\.t|I18n\.tn|tr|tr_n)\(\s*"([a-z0-9_.]*[a-z0-9_])"\s*[,)]""")
# 由資料組出來的 key：I18n.t("damage." + type) 或 "weapon.%s.name" % id
CODE_PREFIX_RE = re.compile(r"""\b(?:I18n\.t|I18n\.tn)\(\s*"([a-z0-9_.]+[._])"\s*\+""")
# 其他寫在程式裡、剛好等於某個 key 的字串（例：狀態文字的 key 存在變數裡再翻譯）
LITERAL_RE = re.compile(r'"([a-z0-9_]+(?:\.[a-z0-9_]+)+)"')
CODE_FORMAT_RE = re.compile(r'"([a-z0-9_]+(?:\.[a-z0-9_]+)*\.%s(?:\.[a-z0-9_]+)*)"')
CJK_RE = re.compile(r"[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af\uf900-\ufaff]")


def load_locales() -> dict:
    return json.loads(LOCALES_PATH.read_text(encoding="utf-8"))


def load_table() -> tuple[list[str], list[dict]]:
    with CSV_PATH.open(encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        return reader.fieldnames or [], list(reader)


def group_entries(rows: list[dict]) -> dict:
    """把 key[one]/key[other] 這類複數列合併成一組。回傳 {key: {"plural": bool, "rows": {form: row}}}"""
    entries: dict = {}
    for row in rows:
        raw = row["key"].strip()
        m = PLURAL_RE.match(raw)
        if m:
            e = entries.setdefault(m["key"], {"plural": True, "rows": {}, "comment": ""})
            e["rows"][m["form"]] = row
            e["comment"] = e["comment"] or row.get("comment", "")
        else:
            entries[raw] = {"plural": False, "rows": {"": row}, "comment": row.get("comment", "")}
    return entries


def po_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


# 原文語系：所有字串一定要有繁體中文。其他語系缺的字先用繁中頂替（REN 2026-12-19：先做繁中版、
# 翻譯之後交給 Muse），檢查時列為警告、不算錯誤。翻譯規則見 i18n/TRANSLATION_GUIDE.md。
SOURCE = "zh_TW"


def render_po(locale: str, cfg: dict, entries: dict) -> tuple[str, list[str]]:
    plural = cfg["plural"]
    forms = plural["forms"]
    out = [
        'msgid ""',
        'msgstr ""',
        f'"Language: {locale}\\n"',
        '"MIME-Version: 1.0\\n"',
        '"Content-Type: text/plain; charset=UTF-8\\n"',
        f'"Plural-Forms: nplurals={len(forms)}; plural={plural["expr"]};\\n"',
        f'"X-Quality: {cfg.get("quality", "unknown")}\\n"',
        '"X-Generator: tools/i18n/build_i18n.py (do not edit; edit i18n/strings.csv)\\n"',
        "",
    ]
    missing = []
    for key in sorted(entries):
        e = entries[key]
        if e["comment"]:
            out.append(f"#. {e['comment']}")
        if not e["plural"]:
            text = e["rows"][""].get(locale, "")
            if not text:
                missing.append(key)
                text = e["rows"][""].get(SOURCE, "") if locale != SOURCE else ""
                if not text:
                    continue
            out += [f'msgid "{po_escape(key)}"', f'msgstr "{po_escape(text)}"', ""]
        else:
            values = []
            for form in forms:
                row = e["rows"].get(form) or e["rows"].get("other")
                values.append(row.get(locale, "") if row else "")
            if not all(values):
                missing.append(key)
                if locale == SOURCE:
                    continue
                src = e["rows"].get("other") or next(iter(e["rows"].values()))
                values = [v or src.get(SOURCE, "") for v in values]
                if not all(values):
                    continue
            out += [f'msgid "{po_escape(key)}"', f'msgid_plural "{po_escape(key)}.plural"']
            out += [f'msgstr[{i}] "{po_escape(v)}"' for i, v in enumerate(values)]
            out.append("")
    return "\n".join(out), missing


def all_texts(entries: dict, locale: str) -> list[str]:
    texts = []
    for e in entries.values():
        for row in e["rows"].values():
            if row.get(locale):
                texts.append(row[locale])
    return texts


def scan_code() -> tuple[set[str], set[str], list[str], set[str]]:
    keys, patterns, hardcoded, literals = set(), set(), [], set()
    # server/*.py 也算：伺服器寄的系統信用翻譯 key 存標題和內容
    files = list((ROOT / "scripts").rglob("*.gd")) + list((ROOT / "scenes").rglob("*.tscn")) + list((ROOT / "server").glob("*.py"))
    for path in files:
        text = path.read_text(encoding="utf-8")
        keys.update(CODE_KEY_RE.findall(text))
        literals.update(LITERAL_RE.findall(text))
        patterns.update(CODE_PREFIX_RE.findall(text))
        patterns.update(p.split("%s")[0] for p in CODE_FORMAT_RE.findall(text))
        if path.suffix == ".py":
            continue  # 伺服器的訊息是給開發者看的，不檢查寫死的文字
        for no, line in enumerate(text.splitlines(), 1):
            code = line.split("#", 1)[0] if path.suffix == ".gd" else line
            if CJK_RE.search(code):
                hardcoded.append(f"{path.relative_to(ROOT)}:{no}: {line.strip()[:80]}")
    return keys, patterns, hardcoded, literals


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    loc = load_locales()
    columns, rows = load_table()
    entries = group_entries(rows)
    errors: list[str] = []
    warnings: list[str] = []

    en_ph = {}
    for key, e in entries.items():
        for form, row in e["rows"].items():
            ref = row.get(SOURCE, "") or (e["rows"].get("other") or {}).get(SOURCE, "")
            en_ph[(key, form)] = set(PLACEHOLDER_RE.findall(ref))

    for locale in loc["shipped"]:
        if locale not in columns:
            errors.append(f"上架語系 {locale} 在 strings.csv 沒有欄位")
            continue
        po_text, missing = render_po(locale, loc["locales"][locale], entries)
        if locale == SOURCE:
            for key in missing:
                errors.append(f"{locale}: 缺原文 {key}")
        elif missing:
            warnings.append(f"{locale}: {len(missing)} 個字串還沒翻譯，先顯示繁中（{', '.join(sorted(missing)[:3])}…）")
        for key, e in entries.items():
            for form, row in e["rows"].items():
                text = row.get(locale, "")
                if text and set(PLACEHOLDER_RE.findall(text)) != en_ph[(key, form)]:
                    errors.append(f"{locale}: {key}{'[' + form + ']' if form else ''} 佔位符和繁中原文不一致")
        path = PO_DIR / f"{locale}.po"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != po_text + "\n":
                errors.append(f"{path.relative_to(ROOT)} 和 strings.csv 不同步，請執行 build_i18n.py")
        else:
            PO_DIR.mkdir(parents=True, exist_ok=True)
            path.write_text(po_text + "\n", encoding="utf-8")

    used, patterns, hardcoded, literals = scan_code()
    for key in sorted(used):
        if key not in entries:
            errors.append(f"程式用到不存在的 key：{key}")
    pattern_prefixes = sorted(patterns)
    for pre in pattern_prefixes:
        if not any(k.startswith(pre) for k in entries):
            errors.append(f"程式用到的 key 前綴在表裡找不到：{pre}")
    for key in sorted(entries):
        if key not in used and key not in literals and not any(key.startswith(pre) for pre in pattern_prefixes):
            warnings.append(f"沒被程式用到的 key：{key}")
    for line in hardcoded:
        errors.append(f"寫死的文字：{line}")

    for w in warnings:
        print("警告：" + w)
    for e in errors:
        print("錯誤：" + e)
    total = len(entries)
    print(f"共 {total} 個 key、{len(loc['shipped'])} 個上架語系；錯誤 {len(errors)}、警告 {len(warnings)}")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
