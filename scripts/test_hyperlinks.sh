#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/hyperlinks build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/hyperlinks/behavior modules/terminal/hyperlinks/behavior_test.v
./build/hyperlinks/behavior 2>&1 | tee build/hyperlinks/behavior.log
if rg -n 'double .*free|AddressSanitizer|runtime error:' build/hyperlinks/behavior.log; then
  exit 1
fi
