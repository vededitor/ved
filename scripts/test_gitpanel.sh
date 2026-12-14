#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# The pinned compiler's `v test` driver does not itself pass -ownership.
# Compile each test executable directly so the translated module and every
# regression are still checked with ownership enabled.
for test_file in modules/git/gitpanel/*_test.v; do
    test_name="${test_file##*/}"
    test_binary="build/tests/${test_name%.v}"
    printf 'Ownership-checking and running %s\n' "$test_file"
    "$V_COMPILER" -ownership -enable-globals -nocache -o "$test_binary" "$test_file"
    "$test_binary"
done
printf 'All Git panel regression suites passed.\n'
