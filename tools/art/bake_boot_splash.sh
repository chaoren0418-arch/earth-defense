#!/usr/bin/env bash
# 啟動圖加上遊戲標題（0.13.4，REN 12/24：起始頁只有圖、沒有遊戲名稱）。
# 底圖是 Muse 第十六批的啟動圖（docs/art_ref/boot_splash_base.png），logo 放在龍上方，蓋住拿掉寶箱留下的補丁（REN 12/24 指定位置）。
# logo 換了：放進 assets/art，再跑一次：
#   GODOT=/path/to/godot bash tools/art/bake_boot_splash.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "${GODOT:?請設定 GODOT}"
TMP="$(mktemp -d)"
cp "$ROOT/docs/art_ref/boot_splash_base.png" "$TMP/base.png"
xvfb-run -a -s "-screen 0 1080x1920x24" "$GODOT" --path "$ROOT" --rendering-driver opengl3 --resolution 960x540 \
  --script res://tools/art/bake_logo.gd -- out="$TMP/logo.png" > "$TMP/log.txt" 2>&1
# logo 原檔：起始頁已經有一條大紅龍，所以用 Muse 第十六批「只有字」的那一層，不用後面有龍的完整 logo；
LOGO=""
for f in "$ROOT"/assets/art/logo_layer_text_zh_tw.png "$ROOT"/assets/art/logo_layer_text_zh_tw.webp; do
  if [ -f "$f" ]; then LOGO="$f"; break; fi
done
python3 "$ROOT/tools/art/compose_splash.py" "$TMP/base.png" "$ROOT/assets/art/boot_splash.png" "$LOGO" "$TMP/logo.png"
echo "boot_splash.png 已更新"
