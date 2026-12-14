#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/debugger_session build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/debugger_session/behavior_test modules/project/debuggersession/behavior_test.v
status=0
./build/debugger_session/behavior_test > build/debugger_session/behavior.log 2>&1 || status=$?
cat build/debugger_session/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/debugger_session/behavior.log; then
  printf 'debuggersession: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'debuggersession behavior suite passed\n'
