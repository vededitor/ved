#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/bufferdiff build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/bufferdiff/behavior modules/text/bufferdiff/behavior_test.v
./build/bufferdiff/behavior > build/bufferdiff/behavior.log 2>&1
cat build/bufferdiff/behavior.log
if grep -Eq 'double .*free|ERROR: AddressSanitizer|runtime error:' build/bufferdiff/behavior.log; then
  exit 1
fi
