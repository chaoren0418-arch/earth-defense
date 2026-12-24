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
VERSION=$(sed -n 's/^const VERSION := "\(.*\)"/\1/p' "$ROOT/scripts/game_config.gd")
# 檔名帶版本號（earth-defense-<版本>.html/.js/.wasm/.pck）：瀏覽器和 GitHub Pages 會快取同名檔案，
# 換了檔名，新版一定會重新下載。index.html 只是一個很小的轉址頁，指到這一版的檔名。
NAME="earth-defense-$VERSION"
"$GODOT" --headless --path "$ROOT" --export-release "Web" "$ROOT/build/web/$NAME.html"
cat >"$ROOT/build/web/index.html" <<HTML
<!DOCTYPE html>
<html lang="zh-Hant"><head><meta charset="utf-8">
<meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
<meta http-equiv="Pragma" content="no-cache"><meta http-equiv="Expires" content="0">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>地球保衛戰</title>
<script>location.replace("$NAME.html" + location.hash);</script>
</head><body style="background:#05070f;color:#e8eefc;font-family:sans-serif;text-align:center;padding-top:40vh">
<a style="color:#3db8ff" href="$NAME.html">地球保衛戰 v$VERSION</a>
</body></html>
HTML
cp "$ROOT/tools/web/serve.py" "$ROOT/tools/web/README_WEB.txt" "$ROOT/build/web/"
# 0.13.4：舊版網址（已刪掉的 earth-defense-<舊版>.html）轉回根目錄，發布時連同 index.html 一起放上 gh-pages
cp "$ROOT/tools/web/404.html" "$ROOT/build/web/404.html"
ZIP="$ROOT/build/earth-defense-web-$VERSION.zip"
rm -f "$ZIP"
(cd "$ROOT/build/web" && zip -qr "$ZIP" .)
ls -la "$ROOT/build/web" "$ZIP"
