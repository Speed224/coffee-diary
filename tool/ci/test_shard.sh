#!/usr/bin/env bash
# Runs one share of the unit and widget tests: every <count>-th test file,
# from <index> (0-based). By file, because `flutter test --total-shards`
# compiles every file in every share.
#   test_shard.sh <index> <count> [--list]
set -euo pipefail

index="$1"
count="$2"
cd "$(dirname "${BASH_SOURCE[0]}")/../.."

mapfile -t files < <(
  find test -name '*_test.dart' | LC_ALL=C sort |
    awk -v i="$index" -v n="$count" '(NR - 1) % n == i'
)
if [ "${#files[@]}" -eq 0 ]; then
  echo "FAIL: no test files for share $index of $count" >&2
  exit 1
fi
if [ "${3:-}" = --list ]; then
  printf '%s\n' "${files[@]}"
else
  flutter test "${files[@]}"
fi
