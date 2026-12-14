#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/cloud_models build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/cloud_models/behavior modules/llm/providers/cloudmodels/behavior_test.v
status=0
./build/cloud_models/behavior > build/cloud_models/behavior.log 2>&1 || status=$?
cat build/cloud_models/behavior.log
if [ "$status" -ne 0 ]; then exit "$status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/cloud_models/behavior.log; then
  exit 1
fi
