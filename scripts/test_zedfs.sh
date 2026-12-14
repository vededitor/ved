#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/zedfs
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/zedfs/regressions modules/storage/zedfs/behavior_test.v
build/zedfs/regressions > build/zedfs/test_run.log 2>&1
cat build/zedfs/test_run.log
if grep -Eq 'double .*free|AddressSanitizer|runtime error:' build/zedfs/test_run.log; then
  printf 'zedfs: ownership runtime diagnostic\n' >&2
  exit 1
fi
V_COMPILER="$V_COMPILER" python3 scripts/check_zedfs_ownership.py
