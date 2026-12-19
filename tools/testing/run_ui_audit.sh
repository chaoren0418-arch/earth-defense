#!/usr/bin/env bash
# 介面流程審查（真的點擊每個按鈕並截圖）：開發模式 + 連線模式（本機測試伺服器）。
#   GODOT=/path/to/godot tools/testing/run_ui_audit.sh 輸出資料夾
# 需要 xvfb-run（雲端沒有螢幕時用）。結果：輸出資料夾/audit_dev.json、audit_online.json 和截圖。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-godot}"
OUT="${1:-$ROOT/build/audit}"
mkdir -p "$OUT"
cd "$ROOT"
"$GODOT" --headless --import >/dev/null 2>&1
# 拿掉系統字型：網頁版沒有系統字型可以退回，審查要在同樣的條件下看得出中文有沒有變方塊
FC="$(mktemp -d)"
printf '<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd"><fontconfig><dir>/nonexistent-fonts</dir><cachedir>%s/cache</cachedir></fontconfig>\n' "$FC" >"$FC/fonts.conf"
export FONTCONFIG_FILE="$FC/fonts.conf"
RUN=(xvfb-run -a -s "-screen 0 1080x1920x24" "$GODOT" --path . --rendering-driver opengl3 --fixed-fps 60 --script res://tools/testing/ui_audit.gd)
SHOT_DIR="$OUT" "${RUN[@]}" >"$OUT/run_dev.log" 2>&1
DEV=$?
TMP="$(mktemp -d)"
PORT=$(python3 -c "import socket; s=socket.socket(); s.bind(('127.0.0.1',0)); print(s.getsockname()[1])")
python3 server/app.py --port "$PORT" --db "$TMP/audit.db" --trust-client-time --test-hooks >"$OUT/server.log" 2>&1 &
SERVER=$!
sleep 1.5
SHOT_DIR="$OUT" EARTH_DEFENSE_SERVER="http://127.0.0.1:$PORT" "${RUN[@]}" >"$OUT/run_online.log" 2>&1
ONLINE=$?
kill "$SERVER" 2>/dev/null
grep -h "RESULT" "$OUT/run_dev.log" "$OUT/run_online.log"
[ $DEV -eq 0 ] && [ $ONLINE -eq 0 ]
