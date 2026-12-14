#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-v}"
mkdir -p build/gpuiapp build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$compiler" -ownership -enable-globals -nocache -no-parallel -o build/gpuiapp/regression modules/gpui/gpuiapp/behavior_test.v
build/gpuiapp/regression
"$compiler" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/gpuiapp/example examples/gpuiapp
build/gpuiapp/example
