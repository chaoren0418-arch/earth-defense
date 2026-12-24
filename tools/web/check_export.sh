#!/usr/bin/env bash
# 檢查匯出後的網頁版本體（build/web/earth-defense-<版本>.pck）：拿掉所有系統字型（網頁版就是這樣），拍登入、大廳、戰鬥、失敗復活五張圖。
# 中文變成方塊時一眼就看得出來。截圖在 /tmp/pck_shots/。
#   GODOT=/path/to/godot tools/web/check_export.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "${GODOT:?請設定 GODOT}"
FC="$(mktemp -d)"
cat >"$FC/fonts.conf" <<X
<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd"><fontconfig><dir>/nonexistent-fonts</dir><cachedir>$FC/cache</cachedir></fontconfig>
X
rm -rf /tmp/pck_shots && mkdir -p /tmp/pck_shots
FONTCONFIG_FILE="$FC/fonts.conf" xvfb-run -a -s "-screen 0 1080x1920x24" "$GODOT" --main-pack "$(ls "$ROOT"/build/web/earth-defense-*.pck | head -1)" \
  --rendering-driver opengl3 --fixed-fps 60 --script "$ROOT/tools/web/export_screens.gd" >/tmp/pck_shots/log.txt 2>&1
ls /tmp/pck_shots/*.png
