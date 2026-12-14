#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
OWNERSHIP_CC="${OWNERSHIP_CC:-gcc}"
mkdir -p build/bedrock-asan build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# V's standard library retains GC-managed values under -gc none. Native lease
# release counts are asserted separately; this gate checks use-after-free and
# double-free errors in every behavioral and ownership path exercised here.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
for test_source in modules/llm/providers/bedrock/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    test_binary="build/bedrock-asan/$test_name"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -gc none -cc "$OWNERSHIP_CC" \
        -cflags '-fsanitize=address -fno-omit-frame-pointer -g' \
        -ldflags '-fsanitize=address' -o "$test_binary" "$test_source"
    if ! "$test_binary" > "$test_binary.log" 2>&1; then
        cat "$test_binary.log"
        exit 1
    fi
    cat "$test_binary.log"
    if rg -i 'double.*free|AddressSanitizer|heap-use-after-free|runtime error:' "$test_binary.log"; then
        exit 1
    fi
done
