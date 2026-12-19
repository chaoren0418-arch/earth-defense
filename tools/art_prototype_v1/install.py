#!/usr/bin/env python3
"""Restore Issue #2 revised-scope prototype sprites into assets/art/.

Run from the repository root:
    python3 tools/art_prototype_v1/install.py

Standard library only. Verifies sha256 and byte size from manifest.json
before writing each PNG.
"""
import base64
import hashlib
import json
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
DEST = HERE.parents[1] / "assets" / "art"


def main() -> int:
    entries = json.loads((HERE / "manifest.json").read_text(encoding="utf-8"))
    DEST.mkdir(parents=True, exist_ok=True)
    failed = []
    for entry in entries:
        name = entry["file"]
        data = base64.b64decode((HERE / (name + ".b64")).read_text(encoding="utf-8"))
        if hashlib.sha256(data).hexdigest() != entry["sha256"] or len(data) != entry["bytes"]:
            failed.append(name)
            print(f"FAIL {name}: sha256/size mismatch, not written")
            continue
        (DEST / name).write_bytes(data)
        print(f"OK   assets/art/{name} ({len(data)} bytes)")
    if failed:
        return 1
    print(f"Done: {len(entries)} prototype sprites restored to assets/art/.")
    print("You may now commit assets/art/*.png and delete tools/art_prototype_v1/ "
          "and the superseded tools/art_skeleton_v1/.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
