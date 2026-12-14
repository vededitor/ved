#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/inlay_map build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -g -nocache -no-parallel \
  -cflags '-fsanitize=address -fno-omit-frame-pointer' -ldflags '-fsanitize=address' \
  -path "$PWD|@vlib|@vmodules" -o build/inlay_map/behavior_asan \
  modules/editor/inlaymap/behavior_test.v > build/inlay_map/asan_build.log 2>&1
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 build/inlay_map/behavior_asan \
  > build/inlay_map/asan.log 2>&1
cat build/inlay_map/asan.log
