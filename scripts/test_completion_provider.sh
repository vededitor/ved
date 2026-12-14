#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/completion_provider build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/completion_provider/behavior modules/agent/completionprovider/behavior_test.v
./build/completion_provider/behavior > build/completion_provider/behavior.log 2>&1
cat build/completion_provider/behavior.log
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/completion_provider/behavior.log; then exit 1; fi

printf '%s\n' 'completionprovider: 7 behavior tests passed'
