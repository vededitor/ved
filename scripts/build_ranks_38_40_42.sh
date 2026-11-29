#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile the three requested modules together with their existing dependencies.
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_38_40_42 examples/ranks_38_40_42
./build/ranks_38_40_42
