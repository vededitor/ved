#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/semantic_tokens build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/semantic_tokens/behavior modules/editor/semantictokens/behavior_test.v
status=0
./build/semantic_tokens/behavior > build/semantic_tokens/behavior.log 2>&1 || status=$?
cat build/semantic_tokens/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/semantic_tokens/behavior.log; then
  printf 'semantictokens: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'semantictokens behavior suite passed\n'
