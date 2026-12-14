#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/open_listener build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/open_listener/behavior modules/application/openlistener/behavior_test.v
./build/open_listener/behavior 2>&1 | tee build/open_listener/behavior.log
if rg -n 'double .*free|AddressSanitizer|runtime error:' build/open_listener/behavior.log; then exit 1; fi
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/open_listener/example examples/openlistener
./build/open_listener/example
