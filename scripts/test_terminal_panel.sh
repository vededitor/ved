#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/terminal_panel build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/terminal_panel/behavior_test modules/terminal/terminalpanel/behavior_test.v
status=0
./build/terminal_panel/behavior_test > build/terminal_panel/behavior.log 2>&1 || status=$?
cat build/terminal_panel/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/terminal_panel/behavior.log; then
  printf 'terminalpanel: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'terminalpanel behavior suite passed\n'
