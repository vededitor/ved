#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/oauth build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags '-pipe' -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/oauth/behavior modules/agent/contextserveroauth/behavior_test.v
status=0
./build/oauth/behavior > build/oauth/behavior.log 2>&1 || status=$?
cat build/oauth/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/oauth/behavior.log; then
  exit 1
fi
