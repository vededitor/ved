#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/terminal_element build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/terminal_element/behavior_test modules/terminal/terminalelement/behavior_test.v
status=0
./build/terminal_element/behavior_test > build/terminal_element/behavior.log 2>&1 || status=$?
cat build/terminal_element/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/terminal_element/behavior.log; then
  printf 'terminalelement: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'terminalelement behavior suite passed\n'
