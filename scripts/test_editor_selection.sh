#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editor_selection build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/editor_selection/behavior tests/integration/editor_selection
./build/editor_selection/behavior
