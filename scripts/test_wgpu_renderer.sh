#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_89_97 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_89_97/wgpu_behavior modules/platform/graphics/wgpurenderer/behavior_test.v
build/ranks_89_97/wgpu_behavior
