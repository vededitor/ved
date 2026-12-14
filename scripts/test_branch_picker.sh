#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/branch_picker build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -no-skip-unused -shared -path "$PWD|@vlib|@vmodules" \
  -o build/branch_picker/libbranchpicker.so branchpicker
"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/branch_picker/behavior modules/git/branchpicker/behavior_test.v
./build/branch_picker/behavior > build/branch_picker/behavior.log 2>&1
cat build/branch_picker/behavior.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/branch_picker/behavior.log; then
  exit 1
fi
