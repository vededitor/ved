#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editor_git build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 scripts/check_editor_git_comments.py
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/editor_git/behavior_test modules/editor/editorgit/behavior_test.v
status=0
./build/editor_git/behavior_test > build/editor_git/behavior.log 2>&1 || status=$?
cat build/editor_git/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/editor_git/behavior.log; then
  printf 'editorgit: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'editorgit behavior suite passed\n'
