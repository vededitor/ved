#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/pythonlang build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/pythonlang/behavior modules/language/languages/pythonlang/behavior_test.v
runtime_status=0
./build/pythonlang/behavior > build/pythonlang/behavior.log 2>&1 || runtime_status=$?
cat build/pythonlang/behavior.log
if [ "$runtime_status" -ne 0 ]; then exit "$runtime_status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/pythonlang/behavior.log; then exit 1; fi
printf 'pythonlang: focused behavior suite passed\n'
