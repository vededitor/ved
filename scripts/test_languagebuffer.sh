#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
for source in modules/language/languagebuffer/*_test.v; do
    name="$(basename "$source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/languagebuffer_${name}" "$source" > "build/languagebuffer_${name}_compile.log" 2>&1 || {
        cat "build/languagebuffer_${name}_compile.log"; exit 1;
    }
    "build/languagebuffer_${name}" > "build/languagebuffer_${name}.log" 2>&1 || {
        cat "build/languagebuffer_${name}.log"; exit 1;
    }
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "build/languagebuffer_${name}.log"; then
        cat "build/languagebuffer_${name}.log"; exit 1
    fi
    printf '%s: passed\n' "$name"
done
