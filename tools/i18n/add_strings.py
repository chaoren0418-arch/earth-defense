#!/usr/bin/env python3
"""把新的文字加進 i18n/strings.csv（只填繁體中文；其他語系之後交給 Muse 翻譯）。

用法：python3 tools/i18n/add_strings.py 檔案.txt
檔案每行：key|說明|繁體中文（說明可以空白）。key 已經存在時更新繁中與說明，其他語系的欄位會清空（要重新翻譯）。
"""
import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "i18n" / "strings.csv"


def main() -> None:
    rows = list(csv.reader(CSV_PATH.open(encoding="utf-8")))
    header = rows[0]
    zh = header.index("zh_TW")
    index = {r[0]: i for i, r in enumerate(rows) if r}
    added = updated = 0
    for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        key, comment, text = line.split("|", 2)
        # 檔案裡寫 \n 代表換行（REN：說明用換行分開，不用逗號串成一長句）
        text = text.replace("\\n", "\n")
        key = key.strip()
        if key in index:
            r = rows[index[key]]
            if r[zh] != text:
                r[zh] = text
                for j in range(len(header)):
                    if j not in (0, 1, zh):
                        r[j] = ""
                updated += 1
            if comment:
                r[1] = comment
        else:
            r = [""] * len(header)
            r[0], r[1], r[zh] = key, comment, text
            rows.append(r)
            index[key] = len(rows) - 1
            added += 1
    with CSV_PATH.open("w", encoding="utf-8", newline="") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)
    print(f"新增 {added}，更新 {updated}")


if __name__ == "__main__":
    main()
