#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editprediction build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/editprediction/behavior modules/agent/edit_prediction/editprediction/behavior_test.v \
  > build/editprediction/behavior_compile.log 2>&1
./build/editprediction/behavior > build/editprediction/behavior.log 2>&1
cat build/editprediction/behavior.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/editprediction/behavior.log; then
  exit 1
fi
