#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# The pinned compiler's `v test` driver does not itself pass -ownership.
# Compile each suite directly so both the translated editor module and its
# regressions are checked with ownership enabled. Prefix these executables to
# keep their names distinct from other translated modules' regression suites.
for test_file in modules/editor/editorelement/*_test.v; do
    test_name="${test_file##*/}"
    test_binary="build/tests/editor_element_${test_name%.v}"
    printf 'Ownership-checking and running %s\n' "$test_file"
    "$V_COMPILER" -ownership -enable-globals -nocache -o "$test_binary" "$test_file"
    "$test_binary"
done
printf 'All editor element regression suites passed.\n'
