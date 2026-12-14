#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/journal build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/journal/behavior modules/gpui/gpuijournal/behavior_test.v
timeout 30s ./build/journal/behavior
printf 'gpuijournal: 16 behavior/concurrency/cleanup cases passed\n'
