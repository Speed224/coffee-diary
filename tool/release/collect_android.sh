#!/usr/bin/env bash
# Copies the release files to dist/ with their final names (m11 section 4.2).
#   collect_android.sh   (run from the repository root after the builds)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"
name="$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -n 1 | tr -d '[:space:]')"
name="${name%%+*}"
out=dist
rm -rf "$out"
mkdir -p "$out"

apk_dir=build/app/outputs/flutter-apk
for apk in "$apk_dir"/app-*-release.apk; do
  abi="$(basename "$apk" | sed -n 's/^app-\(.*\)-release\.apk$/\1/p')"
  # Readable prefix first (who it is for), technical ABI last.
  case "$abi" in
    arm64-v8a) who=phone ;;
    armeabi-v7a) who=old-phone ;;
    x86_64) who=emulator ;;
    *) who=android ;;
  esac
  cp "$apk" "$out/$who-coffee-diary-$name-$abi.apk"
done

aab=build/app/outputs/bundle/release/app-release.aab
[ ! -f "$aab" ] || cp "$aab" "$out/google-play-coffee-diary-$name.aab"

# Debug symbols and the R8 mapping, to read store crash reports later.
sym="$root/$out/debug-symbols-coffee-diary-$name.zip"
mapping=build/app/outputs/mapping/release/mapping.txt
if [ -d build/symbols ]; then
  (cd build && zip -qr "$sym" symbols)
  [ ! -f "$mapping" ] || (cd "$(dirname "$mapping")" && zip -q "$sym" mapping.txt)
fi

[ ! -f build/demo/coffee-diary-demo.zip ] || cp build/demo/coffee-diary-demo.zip "$out/demo-data-coffee-diary.zip"
ls -l "$out"
