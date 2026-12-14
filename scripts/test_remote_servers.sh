#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/remote_servers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/remote_servers/behavior modules/project/remoteservers/behavior_test.v
status=0
./build/remote_servers/behavior > build/remote_servers/behavior.log 2>&1 || status=$?
cat build/remote_servers/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/remote_servers/behavior.log; then
  printf 'remoteservers: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
printf 'remoteservers behavior suite passed\n'
