#!/usr/bin/env bash
# Release gates for Android APKs (ADR-0033, ADR-0037).
#   check_android.sh <apk>...
# Env: APP_ID (default dev.speed224.coffeediary), CHECK_SIGNATURE=1 with
#      ANDROID_CERT_SHA256 (gate 5), ANDROID_HOME / ANDROID_SDK_ROOT.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"
APP_ID="${APP_ID:-dev.speed224.coffeediary}"
[ "$#" -gt 0 ] || { echo "usage: check_android.sh <apk>..." >&2; exit 2; }

sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
# Pinned so CI and local runs use the same tools (build-tools 37 changed apksigner's output format).
bt="$sdk/build-tools/${BUILD_TOOLS_VERSION:-36.0.0}"
[ -d "$bt" ] || bt="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)"
[ -n "$bt" ] || { echo "no Android build-tools under $sdk" >&2; exit 2; }
major="$(basename "$bt" | cut -d. -f1)"
[ "$major" -ge 35 ] || { echo "build-tools >= 35 needed (zipalign -P 16), found $bt" >&2; exit 2; }
aapt2="$bt/aapt2"
zipalign="$bt/zipalign"
apksigner="$bt/apksigner"

readelf_bin="$(command -v readelf || command -v llvm-readelf || true)"
if [ -z "$readelf_bin" ]; then
  readelf_bin="$(find -L "$sdk/ndk" -name llvm-readelf 2>/dev/null | head -n 1 || true)"
fi
[ -n "$readelf_bin" ] || { echo "readelf not found" >&2; exit 2; }

pubspec_version="$(sed -n 's/^version:[[:space:]]*//p' "$root/pubspec.yaml" | head -n 1 | tr -d '[:space:]')"
want_name="${pubspec_version%%+*}"
want_code="${pubspec_version##*+}"

fail=0
bad() { echo "FAIL [$1] $2: $3" >&2; fail=1; }

allowed="$(sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e 's/^[[:space:]]*//' \
  "$here/android_permissions.txt" | grep -v '^$' | sed "s/\${applicationId}/$APP_ID/g")"

summary="${GITHUB_STEP_SUMMARY:-}"
[ -z "$summary" ] || printf '### Android APK sizes\n\n| APK | bytes | dex | lib | res | assets | other |\n|---|---|---|---|---|---|---|\n' >> "$summary"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

for apk in "$@"; do
  [ -f "$apk" ] || { bad 0 "$apk" "not a file"; continue; }
  name="$(basename "$apk")"
  abi="$(echo "$name" | sed -n 's/^app-\(.*\)-release\.apk$/\1/p')"

  # 1. Permissions (declared and requested).
  perms="$("$aapt2" dump permissions "$apk" | sed -n \
    -e "s/^uses-permission\(-sdk-23\)\{0,1\}: name='\([^']*\)'.*/\2/p" \
    -e "s/^permission: \(.*\)/\1/p" | sort -u)"
  for p in $perms; do
    grep -qxF "$p" <<<"$allowed" || bad 1 "$name" "permission not in android_permissions.txt: $p"
  done

  # 1b. Telemetry pin and HTTPS-only base config, only when INTERNET is present.
  if grep -qxF "android.permission.INTERNET" <<<"$perms"; then
    manifest="$("$aapt2" dump xmltree --file AndroidManifest.xml "$apk")"
    ref="$(echo "$manifest" | sed -n 's/.*:networkSecurityConfig([^)]*)=@\(0x[0-9a-f]*\).*/\1/p' | head -n 1)"
    if [ -z "$ref" ]; then
      bad 1b "$name" "INTERNET without android:networkSecurityConfig"
    else
      "$aapt2" dump resources "$apk" > "$tmp/resources.txt"
      path="$(awk -v r="$ref" '
        $1 == "resource" && $2 == r { hit = 1; next }
        hit && /\(file\)/ { print $3; exit }' "$tmp/resources.txt")"
      if [ -z "$path" ]; then
        bad 1b "$name" "cannot resolve resource $ref"
      else
        nsc="$("$aapt2" dump xmltree --file "$path" "$apk")"
        # Scope to one <domain-config>: its googleapis.com <domain> must carry
        # includeSubdomains=true and its own <pin-set> the dummy pin.
        scope="$(echo "$nsc" | awk '
          function flush() { if (g && sub_ok) s = s "S"; if (g && pin) s = s "P" }
          /E: domain-config/ { flush(); g = 0; sub_ok = 0; pin = 0; sec = ""; next }
          /E: domain / { sec = "d"; dsub = 0; next }
          /E: pin-set/ { sec = "p"; next }
          /E: / { if (sec == "d") sec = ""; }
          sec == "d" && /includeSubdomains=true/ { dsub = 1 }
          sec == "d" && /T: .googleapis\.com./ { g = 1; if (dsub) sub_ok = 1 }
          sec == "p" && /T: .AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=./ { pin = 1 }
          END { flush(); print s }')"
        case "$scope" in *S*) ;; *) bad 1b "$name" "googleapis.com domain without includeSubdomains" ;; esac
        case "$scope" in *P*) ;; *) bad 1b "$name" "dummy pin missing in the googleapis.com domain-config" ;; esac
        if grep -qE 'overridePins|expiration' <<<"$nsc"; then
          bad 1b "$name" "overridePins/expiration present"
        fi
        # ADR-0043: the base-config forbids cleartext (its own attributes, before
        # its first child element) and no element trusts user-installed CAs.
        base="$(echo "$nsc" | awk '
          /E: base-config/ { b = 1; next }
          b && /E: / { b = 0 }
          b && /cleartextTrafficPermitted=.?false/ { ok = 1 }
          END { print ok + 0 }')"
        if [ "$base" != 1 ]; then
          bad 1b "$name" "base-config must forbid cleartext"
        fi
        if grep -qE 'src=.?user' <<<"$nsc"; then
          bad 1b "$name" "user CAs trusted"
        fi
      fi
    fi
  fi

  # 2. Size.
  size="$(wc -c < "$apk" | tr -d ' ')"
  max="$(sed -e 's/#.*//' "$here/size_budget.txt" | awk -v a="$abi" '$1 == a { print $2 }')"
  if [ -z "$max" ]; then
    bad 2 "$name" "no line for ABI '$abi' in size_budget.txt"
  elif [ "$size" -gt "$max" ]; then
    bad 2 "$name" "$size bytes > budget $max"
  fi

  # 3. 16 KB pages.
  "$zipalign" -c -P 16 4 "$apk" || bad 3 "$name" "zipalign -P 16 failed"
  dir="$tmp/$name"
  mkdir -p "$dir"
  for so in $(unzip -Z1 "$apk" 'lib/arm64-v8a/*.so' 'lib/x86_64/*.so' 2>/dev/null || true); do
    unzip -qo "$apk" "$so" -d "$dir"
    align_bad=""
    if ! elf="$("$readelf_bin" -lW "$dir/$so" 2>&1)"; then
      bad 3 "$name" "readelf failed on $so"
      continue
    fi
    loads="$(echo "$elf" | awk '$1 == "LOAD" { print $NF }')"
    if [ -z "$loads" ]; then
      bad 3 "$name" "no LOAD segment found in $so"
      continue
    fi
    for a in $loads; do
      [ "$((a))" -ge 16384 ] || align_bad="$a"
    done
    [ -z "$align_bad" ] || bad 3 "$name" "$so LOAD alignment below 0x4000"
  done

  # 4. Identity and version.
  badging="$("$aapt2" dump badging "$apk" | sed -n 1p)"
  got_pkg="$(echo "$badging" | sed -n "s/.*package: name='\([^']*\)'.*/\1/p")"
  got_code="$(echo "$badging" | sed -n "s/.*versionCode='\([^']*\)'.*/\1/p")"
  got_name="$(echo "$badging" | sed -n "s/.*versionName='\([^']*\)'.*/\1/p")"
  [ "$got_pkg" = "$APP_ID" ] || bad 4 "$name" "package $got_pkg != $APP_ID"
  [ "$got_code" = "$want_code" ] || bad 4 "$name" "versionCode $got_code != $want_code (pubspec)"
  [ "$got_name" = "$want_name" ] || bad 4 "$name" "versionName $got_name != $want_name (pubspec)"

  # 5. Signature.
  if [ "${CHECK_SIGNATURE:-}" = 1 ]; then
    : "${ANDROID_CERT_SHA256:?ANDROID_CERT_SHA256 is required with CHECK_SIGNATURE=1}"
    want_cert="$(echo "$ANDROID_CERT_SHA256" | tr -d ':' | tr 'A-F' 'a-f')"
    # apksigner may print the same signer once per signature scheme: compare the set of distinct digests.
    certs_out="$("$apksigner" verify --print-certs "$apk" 2>&1)" || true
    got_cert="$(printf '%s\n' "$certs_out" | grep -i 'certificate SHA-256 digest' | awk '{print $NF}' |
      tr 'A-F' 'a-f' | sort -u | paste -sd, -)"
    if [ "$got_cert" != "$want_cert" ]; then
      bad 5 "$name" "certificate SHA-256 does not match ANDROID_CERT_SHA256 (APK has: ${got_cert:-none})"
      printf '  apksigner (%s) said:\n' "$apksigner" >&2
      printf '%s\n' "$certs_out" | head -n 8 | sed 's/^/    /' >&2
    fi
  fi

  # Size table: compressed bytes per kind of top-level entry.
  if [ -n "$summary" ]; then
    kinds="$(unzip -v "$apk" | awk 'NR > 3 && NF >= 8 && $1 ~ /^[0-9]+$/ {
      n = $8; k = "other"
      if (n ~ /^classes[0-9]*\.dex$/) k = "dex"
      else if (n ~ /^lib\//) k = "lib"
      else if (n ~ /^res\//) k = "res"
      else if (n ~ /^assets\//) k = "assets"
      s[k] += $3 }
      END { printf "%d | %d | %d | %d | %d", s["dex"], s["lib"], s["res"], s["assets"], s["other"] }')"
    printf '| %s | %s | %s |\n' "$name" "$size" "$kinds" >> "$summary"
  fi
  echo "checked $name"
done

[ "$fail" -eq 0 ] || { echo "Android gates FAILED" >&2; exit 1; }
echo "Android gates passed"
