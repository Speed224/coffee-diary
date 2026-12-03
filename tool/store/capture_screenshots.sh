#!/usr/bin/env bash
# Play Store phone screenshots (en-US and it-IT, 1080x2400) from the real app
# with the large demo data, on an Android EMULATOR only (never a phone).
#
#   tool/store/capture_screenshots.sh
#
# Writes fastlane/metadata/android/<lang>/images/phoneScreenshots/1..8.png.
# Uses a running emulator, else boots the AVD $AVD (default coffee_pixel)
# headless and shuts it down at the end. See docs/RELEASING.md.
set -euo pipefail
cd "$(dirname "$0")/../.."

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
adb="$sdk/platform-tools/adb"
avd="${AVD:-coffee_pixel}"
pkg=dev.speed224.coffeediary
work=build/store
out=fastlane/metadata/android
mkdir -p "$work"

echo "== Demo backup (large profile)"
DEMO_PROFILE=large DEMO_OUT="$work/demo.zip" \
  flutter test test/tool/demo_data_test.dart >"$work/demo.log"

serial="$("$adb" devices | awk '$1 ~ /^emulator-/ && $2 == "device" {print $1; exit}')"
started=0
if [ -z "$serial" ]; then
  echo "== Booting emulator $avd"
  "$sdk/emulator/emulator" -avd "$avd" -no-window -no-audio -no-boot-anim \
    -no-snapshot-save -gpu swiftshader_indirect >"$work/emulator.log" 2>&1 &
  started=1
  for _ in $(seq 1 120); do
    serial="$("$adb" devices | awk '$1 ~ /^emulator-/ {print $1; exit}')"
    [ -n "$serial" ] && break
    sleep 2
  done
  [ -n "$serial" ] || { echo "No emulator came up" >&2; exit 1; }
fi
a() { "$adb" -s "$serial" "$@"; }
a wait-for-device
until [ "$(a shell getprop sys.boot_completed | tr -d '\r')" = 1 ]; do sleep 2; done

watcher=""
cleanup() {
  # The watcher's logcat is a grandchild: stop it by its command line.
  pkill -f "adb -s $serial logcat -v raw -s flutter:I" 2>/dev/null || true
  [ -z "$watcher" ] || kill "$watcher" 2>/dev/null || true
  a shell am broadcast -a com.android.systemui.demo -e command exit >/dev/null 2>&1 || true
  if [ "$started" = 1 ]; then a emu kill >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT

echo "== Status bar demo mode on $serial"
a shell settings put global sysui_demo_allowed 1
demo() { a shell am broadcast -a com.android.systemui.demo -e command "$@" >/dev/null; }
demo enter
demo clock -e hhmm 0930
demo battery -e level 100 -e plugged false
demo network -e wifi show -e level 4 -e fully true -e mobile hide
demo notifications -e visible false

for lang in en-US it-IT; do
  mkdir -p "$out/$lang/images/phoneScreenshots"
  rm -f "$out/$lang/images/phoneScreenshots/"*.png
done

# Answers the app's `CD_STORE <request>` lines (tool/store/screenshots.dart).
flag() { a shell "run-as $pkg touch app_flutter/$1"; }
a logcat -c
(
  a logcat -v raw -s flutter:I | while IFS= read -r line; do
    line="${line%$'\r'}"
    case "$line" in
      "CD_STORE data")
        a exec-in "run-as $pkg sh -c 'cat > app_flutter/store-demo.zip'" <"$work/demo.zip"
        flag store-demo.ready
        ;;
      "CD_STORE shot "*)
        read -r lang n <<<"${line#CD_STORE shot }"
        # 24-bit PNG, no alpha (Play rule); screencap -p would be RGBA.
        a exec-out screencap |
          python3 -I tool/store/raw_to_png.py "$out/$lang/images/phoneScreenshots/$n.png"
        echo "   $lang/$n.png"
        flag store-shot.done
        ;;
      *"Test failed"*)
        # flutter drive waits forever after a failed test: end it.
        pkill -f "drive.*tool/store/screenshots.dart" 2>/dev/null || true
        ;;
    esac
  done
) &
watcher=$!

echo "== Capturing"
flutter drive -d "$serial" --driver=tool/store/driver.dart \
  --target=tool/store/screenshots.dart >"$work/drive.log" 2>&1 \
  || { tail -40 "$work/drive.log" >&2; exit 1; }
# flutter drive uninstalls the app at the end, demo file included.
echo "== Done"
