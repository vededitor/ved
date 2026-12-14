#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Directly compile each suite: the pinned V test runner itself does not pass
# ownership checking. The tested module and every suite retain -ownership.
for test_file in modules/project/gitstore/*_test.v; do
    test_name="${test_file##*/}"
    test_binary="build/tests/gitstore_${test_name%.v}"
    printf 'Ownership-checking and running %s\n' "$test_file"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o "$test_binary" "$test_file"
    "$test_binary"
done
printf 'All Git store regression suites passed.\n'
