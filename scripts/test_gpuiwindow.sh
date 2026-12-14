#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Compile suites directly; the pinned V test driver fails its own ownership
# checks. Every suite and all translated code still compile with -ownership.
for test_file in modules/gpui/gpuiwindow/*_test.v; do
    test_name="${test_file##*/}"
    test_binary="build/tests/gpuiwindow_${test_name%.v}"
    printf 'Ownership-checking and running %s\n' "$test_file"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o "$test_binary" "$test_file"
    "$test_binary"
done
printf 'All GPUI window regression suites passed.\n'
