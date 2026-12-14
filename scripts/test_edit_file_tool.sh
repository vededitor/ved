#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/edit_file_tool build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/edit_file_tool/behavior modules/agent/editfiletool/behavior_test.v
status=0
./build/edit_file_tool/behavior > build/edit_file_tool/behavior.log 2>&1 || status=$?
cat build/edit_file_tool/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/edit_file_tool/behavior.log; then
  printf 'editfiletool: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'editfiletool behavior suite passed\n'
