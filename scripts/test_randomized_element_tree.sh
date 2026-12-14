#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/randomized_element_tree build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/randomized_element_tree/behavior_test modules/gpui/randomizedelementtree/behavior_test.v
status=0
./build/randomized_element_tree/behavior_test > build/randomized_element_tree/behavior.log 2>&1 || status=$?
cat build/randomized_element_tree/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/randomized_element_tree/behavior.log; then
  printf 'randomizedelementtree: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'randomizedelementtree behavior suite passed\n'
