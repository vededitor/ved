#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Native platform services have typed host contracts. Compile every translated
# production declaration, then import all three ports into one real example.
for module in displaymap markdownpreview hoverpopover; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared -check "$module_path"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" \
    -no-skip-unused -shared -o "build/lib${module}.so" "$module_path"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_45_47_49 examples/ranks_45_47_49
./build/ranks_45_47_49
