#!/usr/bin/env bash
# 一次跑完所有自動檢查：匯入、伺服器測試（含數值一致性）、多語系、流程測試（開發／連線／離線）、多語系測試。
# 任何一段的輸出出現 GDScript 的 "SCRIPT ERROR" 都算失敗（Godot 的腳本錯誤不一定會讓結束碼變成非 0）。
#
#   GODOT=/path/to/godot tools/testing/run_checks.sh
#
# 需要 Python 3 和 Godot 4.8。連線版流程測試會在本機 127.0.0.1 隨機埠啟動測試伺服器（測試用旗標），跑完就關掉。
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
GODOT="${GODOT:-godot}"
LOG="$(mktemp -d)"
FAILED=()
cd "$ROOT"

step() {  # step <名稱> <指令...>
  local name="$1"; shift
  local out="$LOG/$(echo "$name" | tr ' /' '__').txt"
  if "$@" >"$out" 2>&1 && ! grep -q "SCRIPT ERROR" "$out"; then
    echo "通過  $name"
  else
    echo "失敗  $name（紀錄：$out）"
    grep -E "SCRIPT ERROR|FAIL|Error|錯誤" "$out" | head -20 | sed 's/^/      /'
    FAILED+=("$name")
  fi
}

step "匯入專案" "$GODOT" --headless --import
step "伺服器測試" env GODOT="$GODOT" python3 -m unittest discover -s server/tests
step "多語系檢查" python3 tools/i18n/build_i18n.py --check
step "聲音清單檢查" python3 tools/sfx/audio_spec.py --check
for part in 1 2 3 4; do
  step "聲音審查（$part／4）" "$GODOT" --headless --path . --fixed-fps 60 --script res://tools/testing/sfx_audit.gd -- out="$LOG/sfx_$part.json" part=$part
done
step "路線長度檢查" "$GODOT" --headless --script res://tools/bake_layouts.gd -- check
step "怪物鏈測試" "$GODOT" --headless --fixed-fps 60 --script res://tests/chain_test.gd
step "妖怪名單和卡片文字" "$GODOT" --headless --script res://tests/content_test.gd
step "流程測試（開發模式）" "$GODOT" --headless --fixed-fps 60 --script res://tests/flow_test.gd

PORT=$(python3 -c "import socket; s=socket.socket(); s.bind(('127.0.0.1',0)); print(s.getsockname()[1])")
TOK=$(python3 tools/testing/google_test_token.py "$LOG/jwks.json" test.apps flow-user)
EARTH_DEFENSE_GOOGLE_CLIENT_IDS=test.apps python3 server/app.py --port "$PORT" --db "$LOG/test.db" \
  --trust-client-time --test-hooks --google-test-jwks "$LOG/jwks.json" >"$LOG/server.txt" 2>&1 &
SERVER=$!
sleep 1.5
step "流程測試（連線）" env EARTH_DEFENSE_SERVER="http://127.0.0.1:$PORT" EARTH_DEFENSE_GOOGLE_TEST_TOKEN="$TOK" \
  "$GODOT" --headless --fixed-fps 60 --script res://tests/flow_test.gd
step "多語系測試（含語言包下載）" env EARTH_DEFENSE_SERVER="http://127.0.0.1:$PORT" "$GODOT" --headless --script res://tests/i18n_test.gd
kill "$SERVER" 2>/dev/null
step "流程測試（連不上伺服器）" env EARTH_DEFENSE_SERVER="http://127.0.0.1:9" EARTH_DEFENSE_EXPECT_OFFLINE=1 \
  "$GODOT" --headless --fixed-fps 60 --script res://tests/flow_test.gd

if [ ${#FAILED[@]} -eq 0 ]; then
  echo "全部通過"
  exit 0
fi
echo "失敗 ${#FAILED[@]} 項：${FAILED[*]}"
exit 1
