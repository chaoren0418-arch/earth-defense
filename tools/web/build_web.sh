#!/usr/bin/env bash
# 匯出網頁版（HTML5，直式，電腦和手機瀏覽器都能玩）。
#
# 需要：
#   GODOT   Godot 4.8 執行檔
#   Godot 4.8 的網頁匯出範本 web_nothreads_release.zip（Editor → Manage Export Templates，
#           或解壓到 ~/.local/share/godot/export_templates/4.8.stable/）
#
# 用法：tools/web/build_web.sh   → build/web/（index.html 等）與 build/earth-defense-web-<版本>.zip
# 本機試玩：python3 tools/web/serve.py build/web   然後用瀏覽器開 http://localhost:8060
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "${GODOT:?請設定 GODOT}"
mkdir -p "$ROOT/build/web" && touch "$ROOT/build/.gdignore"
rm -f "$ROOT/build/web/"*
cp "$ROOT/tools/web/export_presets.cfg" "$ROOT/export_presets.cfg"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$ROOT" --export-release "Web" "$ROOT/build/web/index.html"
VERSION=$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' "$ROOT/scripts/game_config.gd")
cp "$ROOT/tools/web/serve.py" "$ROOT/tools/web/README_WEB.txt" "$ROOT/build/web/"
ZIP="$ROOT/build/earth-defense-web-$VERSION.zip"
rm -f "$ZIP"
(cd "$ROOT/build/web" && zip -qr "$ZIP" .)
ls -la "$ROOT/build/web" "$ZIP"
