#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Native platform services have typed host contracts. Compile every translated
# production declaration, then import all three ports into one real example.
for module in bufferdiff contextmenu gpuilist; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" \
    -no-skip-unused -shared -o "build/lib${module}.so" "$module_path"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_56_58_60 examples/ranks_56_58_60
./build/ranks_56_58_60
