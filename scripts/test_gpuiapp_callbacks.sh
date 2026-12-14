#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
v_compiler="${V_COMPILER:-v}"
flags=(-ownership -enable-globals -nocache -no-parallel)
mkdir -p build/gpuiapp_callbacks
"$v_compiler" "${flags[@]}" -o build/gpuiapp_callbacks/regression modules/gpui/gpuiapp/callback_ownership_test.v
build/gpuiapp_callbacks/regression
"$v_compiler" "${flags[@]}" -o build/gpuiapp_callbacks/imported examples/gpuiapp_callbacks
build/gpuiapp_callbacks/imported
