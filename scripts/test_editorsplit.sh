#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
for test_source in modules/editor/editorsplit/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/editorsplit_${test_name}" "$test_source"
    log="build/editorsplit_${test_name}.log"
    if ! "build/editorsplit_${test_name}" > "$log" 2>&1; then
        cat "$log"
        exit 1
    fi
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "$log"; then
        cat "$log"
        exit 1
    fi
    printf '%s: passed\n' "$test_name"
done
