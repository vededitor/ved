#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
for test_source in modules/agent/edit_prediction/zetaprompt/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/zetaprompt_${test_name}" "$test_source"
    output="build/zetaprompt_${test_name}.log"
    if ! "build/zetaprompt_${test_name}" >"$output" 2>&1; then
        cat "$output"
        exit 1
    fi
    cat "$output"
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "$output"; then
        exit 1
    fi
    printf 'PASS zetaprompt/%s\n' "$test_name"
done
