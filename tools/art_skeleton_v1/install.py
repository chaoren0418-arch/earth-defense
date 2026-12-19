#!/usr/bin/env python3
"""還原 Issue #2 第一批骨架素材：把同目錄的 *.png.b64 解碼到 assets/art/。

用法（在 repo 根目錄執行）：
    python3 tools/art_skeleton_v1/install.py

只用 Python 標準函式庫。會覆寫 assets/art/ 下同名檔案
（包含先前誤推的損壞 bullet.png），並以 manifest.json 的
sha256 驗證每張還原結果。
"""
import base64
import hashlib
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parents[1]
DEST = REPO / "assets" / "art"


def main() -> int:
    manifest = json.loads((HERE / "manifest.json").read_text(encoding="utf-8"))
    DEST.mkdir(parents=True, exist_ok=True)
    ok = True
    for entry in manifest:
        name = entry["file"]
        data = base64.b64decode((HERE / (name + ".b64")).read_text(encoding="utf-8"))
        digest = hashlib.sha256(data).hexdigest()
        if digest != entry["sha256"] or len(data) != entry["bytes"]:
            print(f"FAIL {name}: sha256/大小不符")
            ok = False
            continue
        (DEST / name).write_bytes(data)
        print(f"OK   assets/art/{name} ({len(data)} bytes)")
    if not ok:
        return 1
    print("完成：12 張骨架素材已還原到 assets/art/，可刪除 tools/art_skeleton_v1/ 後提交 PNG。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
