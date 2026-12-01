#!/usr/bin/env bash
# Version and store-text checks (ADR-0032, m11 section 3.1).
#   check_version.sh            static checks (every PR)
#   check_version.sh <tag>      static checks plus the tag checks (release)
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"
tag="${1:-}"
fail=0
bad() { echo "FAIL: $*" >&2; fail=1; }

# Characters (not bytes) of a file, without the trailing newline.
chars() {
  local text
  text="$(cat "$1")"
  printf '%s' "$text" | { LC_ALL=C.UTF-8 wc -m 2>/dev/null || LC_ALL=en_US.UTF-8 wc -m; } | tr -d ' '
}

pubspec_name="$(sed -n 's/^name:[[:space:]]*//p' pubspec.yaml | head -n 1 | tr -d '[:space:]')"
version="$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -n 1 | tr -d '[:space:]')"
name="${version%%+*}"
build="${version##*+}"
[[ "$version" == *+* && "$build" =~ ^[0-9]+$ ]] || bad "pubspec version '$version' is not X.Y.Z[-rc.N]+B"
[[ "$name" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] || bad "pubspec version name '$name' is not X.Y.Z[-rc.N]"

app_version="$(sed -n "s/^const String appVersion = '\\(.*\\)';/\\1/p" lib/core/export/app_version.dart)"
[ "$app_version" = "$name" ] || bad "appVersion '$app_version' != pubspec version '$name'"
[ -n "$pubspec_name" ] || bad "pubspec has no name"

# Store texts (fastlane layout), when present.
for dir in fastlane/metadata/android/*/; do
  [ -d "$dir" ] || continue
  lang="$(basename "$dir")"
  check_len() { # <file> <max>
    [ -f "$dir/$1" ] || return 0
    local n
    n="$(chars "$dir/$1")"
    [ "$n" -le "$2" ] || bad "$lang/$1 has $n characters (max $2)"
  }
  check_len title.txt 30
  check_len short_description.txt 80
  check_len full_description.txt 4000
  for f in "$dir"changelogs/*.txt; do
    [ -f "$f" ] || continue
    [ -s "$f" ] || bad "$lang/changelogs/$(basename "$f") is empty"
    n="$(chars "$f")"
    [ "$n" -le 500 ] || bad "$lang/changelogs/$(basename "$f") has $n characters (max 500)"
  done
done

if [ -n "$tag" ]; then
  [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] || bad "tag '$tag' is not vX.Y.Z[-rc.N]"
  [ "$tag" = "v$name" ] || bad "tag '$tag' != v$name (pubspec)"

  # The build number must grow past every other tag.
  prev=0
  for t in $(git tag --list 'v*'); do
    [ "$t" != "$tag" ] || continue
    b="$(git show "$t:pubspec.yaml" 2>/dev/null | sed -n 's/^version:.*+//p' | head -n 1 | tr -d '[:space:]')"
    [[ "$b" =~ ^[0-9]+$ ]] || continue
    [ "$b" -le "$prev" ] || prev="$b"
  done
  if [ "$prev" -gt 0 ]; then
    [ "$build" -gt "$prev" ] || bad "build number $build is not above the previous tag's $prev"
  fi

  if ! grep -E "^## \\[$(printf '%s' "$name" | sed 's/[.]/\\./g')\\] - [0-9]{4}-[0-9]{2}-[0-9]{2}\$" CHANGELOG.md >/dev/null; then
    bad "CHANGELOG.md has no '## [$name] - YYYY-MM-DD' section"
  fi
  for lang in en-US it-IT; do
    [ -f "fastlane/metadata/android/$lang/changelogs/$build.txt" ] ||
      bad "missing fastlane/metadata/android/$lang/changelogs/$build.txt"
  done

  git fetch --quiet origin main 2>/dev/null || true
  git merge-base --is-ancestor "$tag" origin/main 2>/dev/null ||
    bad "tag '$tag' is not an ancestor of origin/main"
fi

[ "$fail" -eq 0 ] || exit 1
echo "version checks passed${tag:+ for $tag}"
