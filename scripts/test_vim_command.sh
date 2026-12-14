#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/vim_command build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/vim_command/behavior_test modules/vim/vimcommand/behavior_test.v
status=0
./build/vim_command/behavior_test > build/vim_command/behavior.log 2>&1 || status=$?
cat build/vim_command/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/vim_command/behavior.log; then
  printf 'vimcommand: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'vimcommand behavior suite passed\n'
