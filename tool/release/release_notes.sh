#!/usr/bin/env bash
# Release notes: the CHANGELOG section of a version plus the fixed block.
#   release_notes.sh <name>     e.g. 1.0.0-rc.1; env ANDROID_CERT_SHA256 optional
set -euo pipefail

name="${1:?usage: release_notes.sh <version name>}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

apk="phone-coffee-diary-$name-arm64-v8a.apk"
echo "## ⬇️ On your phone: download [**\`$apk\`**](https://github.com/Speed224/coffee-diary/releases/download/v$name/$apk)"
echo
echo "The other files under *Assets* are for old 32-bit phones, emulators and Google Play."
echo

# The section body, without its heading, up to the next "## [".
awk -v h="## [$name] - " '
  index($0, h) == 1 { on = 1; next }
  on && /^## \[/ { exit }
  on { print }' "$root/CHANGELOG.md"

cat <<BLOCK

### Install
- Android: \`phone-…\` for almost every phone, \`old-phone-…\` for old 32-bit phones, \`emulator-…\` for emulators/Chromebooks, \`google-play-…\` (.aab) for Google Play only.
- Verify: \`sha256sum -c SHA256SUMS.txt\`
BLOCK
if [ -n "${ANDROID_CERT_SHA256:-}" ]; then
  echo "- Signing certificate SHA-256: \`$ANDROID_CERT_SHA256\`"
fi
cat <<'BLOCK'

### Demo data
Settings → Backup & export → Import a backup → `demo-data-coffee-diary.zip`

### Unverified
Not yet tested on a real iPhone: camera, HEIC photos, iCloud Drive / Google Drive folders in Files, haptics.
BLOCK
