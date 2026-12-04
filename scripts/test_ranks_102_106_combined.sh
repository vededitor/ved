#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_102_106 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -cflags -pipe \
  -nocache -no-parallel -no-skip-unused -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_102_106/combined examples/ranks_102_106
build/ranks_102_106/combined
