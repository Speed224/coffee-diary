#!/usr/bin/env bash
# Release notes: the CHANGELOG section of a version plus the fixed block.
#   release_notes.sh <name>     e.g. 1.0.0-rc.1; env ANDROID_CERT_SHA256 optional
set -euo pipefail

name="${1:?usage: release_notes.sh <version name>}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

repo="${GITHUB_REPOSITORY:-Speed224/coffee-diary}"
echo "## ⬇️ [Download for your phone (Android)](https://github.com/$repo/releases/download/v$name/coffee-diary-$name-arm64-v8a.apk)"
echo
echo "Open this link on the phone, install the APK. Other files below are for other devices."
echo

# The section body, without its heading, up to the next "## [".
awk -v h="## [$name] - " '
  index($0, h) == 1 { on = 1; next }
  on && /^## \[/ { exit }
  on { print }' "$root/CHANGELOG.md"

cat <<BLOCK

### Install
- Android: pick the APK for your phone, usually \`arm64-v8a\` (\`armeabi-v7a\` for old 32-bit phones, \`x86_64\` for emulators). The \`.aab\` is for Google Play only.
- Verify: \`sha256sum -c SHA256SUMS.txt\`
BLOCK
if [ -n "${ANDROID_CERT_SHA256:-}" ]; then
  echo "- Signing certificate SHA-256: \`$ANDROID_CERT_SHA256\`"
fi
cat <<'BLOCK'

### Demo data
Settings → Backup & export → Import a backup → `coffee-diary-demo.zip`

### Unverified
Not yet tested on a real iPhone: camera, HEIC photos, iCloud Drive / Google Drive folders in Files, haptics.
BLOCK
