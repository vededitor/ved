#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/terminal_tool build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/terminal_tool/behavior modules/agent/terminaltool/behavior_test.v
status=0
./build/terminal_tool/behavior > build/terminal_tool/behavior.log 2>&1 || status=$?
cat build/terminal_tool/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/terminal_tool/behavior.log; then
  printf 'terminaltool: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'terminaltool behavior suite passed\n'
