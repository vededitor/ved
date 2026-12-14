#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/inlay_map build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel \
  -no-skip-unused -path "$PWD|@vlib|@vmodules" -shared \
  -o build/inlay_map/libinlaymap.so inlaymap > build/inlay_map/build.log 2>&1
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/inlay_map/behavior \
  modules/editor/inlaymap/behavior_test.v > build/inlay_map/behavior_build.log 2>&1
build/inlay_map/behavior > build/inlay_map/behavior.log 2>&1
cat build/inlay_map/behavior.log
