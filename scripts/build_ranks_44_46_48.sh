#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# These three modules use current V ownership semantics and have explicit
# adapters for native Zed APIs. Compile every production declaration first,
# then link and run their shared example.
for module in buffersearch vimmotion openaicompletion; do
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" \
    -shared -o "build/lib${module}.so" "$module"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_44_46_48 examples/ranks_44_46_48
./build/ranks_44_46_48
