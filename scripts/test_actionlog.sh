#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/action_log build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/action_log/behavior modules/text/actionlog/behavior_test.v
./build/action_log/behavior > build/action_log/behavior.log 2>&1
cat build/action_log/behavior.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/action_log/behavior.log; then exit 1; fi
