#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_94_96_98 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile every production declaration, including functions not called by the
# small examples. Native dependencies remain explicit typed adapter contracts.
for module in openlistener hyperlinks contextserveroauth; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
    -o "build/ranks_94_96_98/lib${module}.so" "$module"
done
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_94_96_98/example examples/ranks_94_96_98
./build/ranks_94_96_98/example > build/ranks_94_96_98/example.log 2>&1
cat build/ranks_94_96_98/example.log
if grep -Eiq 'double[ -]free|double string\.free|AddressSanitizer|runtime error:' build/ranks_94_96_98/example.log; then
  echo 'Combined example emitted a runtime diagnostic.' >&2
  exit 1
fi
