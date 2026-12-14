#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Compile each suite directly: the pinned compiler's bundled test runner fails
# its own ownership checks. All translated code and these suites use -ownership.
for test_file in modules/editor/outlinepanel/*_test.v; do
    test_name="${test_file##*/}"
    test_binary="build/tests/outlinepanel_${test_name%.v}"
    printf 'Ownership-checking and running %s\n' "$test_file"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o "$test_binary" "$test_file"
    "$test_binary"
done
printf 'All Outline panel regression suites passed.\n'
