#!/usr/bin/env bash
# 啟動圖加上遊戲標題（0.13.4，REN 12/24：起始頁只有圖、沒有遊戲名稱）。
# 底圖用 0.13.3 的 boot_splash.png（git 930f670），疊上 GameLogo 拍下來的標題，放在下方草地。
# Muse 的新標題圖到了：放進 assets/art（game_logo 或 logo_emblem），再跑一次：
#   GODOT=/path/to/godot bash tools/art/bake_boot_splash.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "${GODOT:?請設定 GODOT}"
TMP="$(mktemp -d)"
git -C "$ROOT" show 930f670:assets/art/boot_splash.png > "$TMP/base.png"
xvfb-run -a -s "-screen 0 1080x1920x24" "$GODOT" --path "$ROOT" --rendering-driver opengl3 --resolution 960x540 \
  --script res://tools/art/bake_logo.gd -- out="$TMP/logo.png" > "$TMP/log.txt" 2>&1
python3 "$ROOT/tools/art/compose_splash.py" "$TMP/base.png" "$TMP/logo.png" "$ROOT/assets/art/boot_splash.png"
echo "boot_splash.png 已更新"
