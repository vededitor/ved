#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_57_59_61 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Check production declarations and compile all concrete bodies, including
# functions that the example does not call. Generic bodies are instantiated by
# their uses. Missing sibling/native services remain typed adapter contracts.
for module in gpuiapp collabrpc gpuiplatform; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -no-skip-unused -check -shared "$module_path"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
    -o "build/ranks_57_59_61/lib${module}.so" "$module"
done

"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_57_59_61/example examples/ranks_57_59_61
./build/ranks_57_59_61/example
