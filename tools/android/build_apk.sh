#!/usr/bin/env bash
# 匯出 Android 除錯版 APK（不用 Gradle，直接用 Godot 的 Android 範本 APK）。
#
# 需要：
#   GODOT          Godot 4.8 執行檔
#   ANDROID_HOME   Android SDK（至少要有 build-tools/<版本>/apksigner、platform-tools/adb）
#   JAVA_HOME      JDK 17 以上
#   Godot 4.8 的匯出範本（Editor → Manage Export Templates，或解壓到 ~/.local/share/godot/export_templates/4.8.stable/）
# 除錯簽章：沒設定 GODOT_ANDROID_KEYSTORE_DEBUG_PATH 時，會在 build/debug.keystore 產生一把（密碼 android）。
#
# 用法：tools/android/build_apk.sh            → build/earth-defense-debug.apk
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
: "${GODOT:?請設定 GODOT}"
mkdir -p "$ROOT/build" && touch "$ROOT/build/.gdignore"
cp "$ROOT/tools/android/export_presets.cfg" "$ROOT/export_presets.cfg"
if [[ -z "${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-}" ]]; then
  KS="$ROOT/build/debug.keystore"
  if [[ ! -f "$KS" ]]; then
    keytool -genkeypair -v -keystore "$KS" -storepass android -alias androiddebugkey -keypass android \
      -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
  fi
  export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KS"
  export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
  export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
fi
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$ROOT" --export-debug "Android" "$ROOT/build/earth-defense-debug.apk"
ls -la "$ROOT/build/earth-defense-debug.apk"
