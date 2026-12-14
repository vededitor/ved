#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_91_93_95 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Compile every translated declaration, including functions the example does
# not call. Ownership and borrow checks remain enabled throughout compilation.
for module in cloudmodels columnarselection editorselection; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_91_93_95/lib${module}.so" "$module_path"
done

"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_91_93_95/example examples/ranks_91_93_95
./build/ranks_91_93_95/example > build/ranks_91_93_95/example.log 2>&1
cat build/ranks_91_93_95/example.log
if grep -Eiq 'double[ -]free|double string\.free|AddressSanitizer|runtime error:' \
    build/ranks_91_93_95/example.log; then
  echo 'The combined example emitted a runtime diagnostic.' >&2
  exit 1
fi
