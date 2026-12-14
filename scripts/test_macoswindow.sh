#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/macoswindow build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/macoswindow/behavior modules/platform/macos/macoswindow/behavior_test.v \
  > build/macoswindow/test_compile.log 2>&1 || { cat build/macoswindow/test_compile.log; exit 1; }
if ! build/macoswindow/behavior > build/macoswindow/behavior.log 2>&1; then
  cat build/macoswindow/behavior.log
  exit 1
fi
if grep -Eq 'double .*free|AddressSanitizer|runtime error:' build/macoswindow/behavior.log; then
  cat build/macoswindow/behavior.log
  exit 1
fi
printf 'macoswindow: 19 focused behavior and native lifecycle tests passed\n'
