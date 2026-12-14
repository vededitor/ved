#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
OWNERSHIP_CC="${OWNERSHIP_CC:-gcc}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
for source in modules/language/languagebuffer/*_test.v; do
    name="$(basename "$source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -gc none \
        -cc "$OWNERSHIP_CC" -cflags '-fsanitize=address -fno-omit-frame-pointer -g' \
        -ldflags '-fsanitize=address' -o "build/languagebuffer_${name}_asan" "$source" \
        > "build/languagebuffer_${name}_asan_compile.log" 2>&1 || {
        cat "build/languagebuffer_${name}_asan_compile.log"; exit 1;
    }
    ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 "build/languagebuffer_${name}_asan" \
        > "build/languagebuffer_${name}_asan.log" 2>&1 || {
        cat "build/languagebuffer_${name}_asan.log"; exit 1;
    }
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "build/languagebuffer_${name}_asan.log"; then
        cat "build/languagebuffer_${name}_asan.log"; exit 1
    fi
    printf '%s: AddressSanitizer passed\n' "$name"
done
