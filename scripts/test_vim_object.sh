#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/vim_object build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/vim_object/behavior modules/vim/vimobject/behavior_test.v
status=0
./build/vim_object/behavior > build/vim_object/behavior.log 2>&1 || status=$?
cat build/vim_object/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/vim_object/behavior.log; then
  printf 'vimobject: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'vimobject behavior suite passed\n'
