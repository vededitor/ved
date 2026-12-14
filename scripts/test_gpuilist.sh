#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/gpuilist
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/gpuilist/regressions modules/gpui/gpuilist/behavior_test.v
build/gpuilist/regressions > build/gpuilist/test_run.log 2>&1
cat build/gpuilist/test_run.log
if grep -Eq 'double .*free|AddressSanitizer|runtime error:' build/gpuilist/test_run.log; then
  printf 'gpuilist: ownership runtime diagnostic\n' >&2
  exit 1
fi
V_COMPILER="$V_COMPILER" python3 scripts/check_gpuilist_ownership.py
