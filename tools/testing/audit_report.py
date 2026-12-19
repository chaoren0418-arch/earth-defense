#!/usr/bin/env python3
"""把介面流程審查的結果（audit_dev.json、audit_online.json）整理成 docs/FLOW_AUDIT.md 的「逐步紀錄」表格。

用法：python3 tools/testing/audit_report.py 審查輸出資料夾 > 表格.md
截圖檔名照原樣列出（docs/screenshots/audit/ 裡同名的 .jpg）。
"""
import json
import sys
from pathlib import Path

MODE_NAME = {"dev": "單機（開發模式）", "online": "連線（本機測試伺服器）"}


def load(folder: Path):
    runs = []
    for mode in ("dev", "online"):
        f = folder / f"audit_{mode}.json"
        if f.exists():
            runs.append(json.loads(f.read_text(encoding="utf-8")))
    return runs


def main() -> None:
    folder = Path(sys.argv[1])
    runs = load(folder)
    total = sum(len(r["steps"]) for r in runs)
    fails = sum(r["fails"] for r in runs)
    print(f"共 {total} 步，失敗 {fails} 步。\n")
    for r in runs:
        print(f"### {MODE_NAME.get(r['mode'], r['mode'])}：{len(r['steps'])} 步，失敗 {r['fails']} 步\n")
        section = None
        for s in r["steps"]:
            if s["section"] != section:
                section = s["section"]
                print(f"\n**{section}**\n")
                print("| 步驟 | 結果 | 實際看到 | 截圖 |")
                print("|---|---|---|---|")
            shot = s["shot"].replace(".png", ".jpg") if s["shot"] else ""
            detail = s["detail"].replace("|", "／").replace("\n", "／")
            print(f"| {s['action']} | {'通過' if s['ok'] else '**失敗**'} | {detail} | {shot} |")
        print()


if __name__ == "__main__":
    main()
