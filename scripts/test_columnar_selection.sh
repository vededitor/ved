#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/columnar_selection build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/columnar_selection/behavior modules/editor/columnarselection/behavior_test.v
./build/columnar_selection/behavior 2>&1 | tee build/columnar_selection/behavior.log
if rg -n 'double .*free|AddressSanitizer|runtime error:' build/columnar_selection/behavior.log; then
  exit 1
fi
