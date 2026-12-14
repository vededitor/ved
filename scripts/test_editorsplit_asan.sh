#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
OWNERSHIP_CC="${OWNERSHIP_CC:-gcc}"
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
for test_source in modules/editor/editorsplit/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -gc none \
        -cc "$OWNERSHIP_CC" -cflags '-fsanitize=address -fno-omit-frame-pointer -g' \
        -ldflags '-fsanitize=address' -o "build/editorsplit_${test_name}_asan" "$test_source"
    log="build/editorsplit_${test_name}_asan.log"
    if ! ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 "build/editorsplit_${test_name}_asan" > "$log" 2>&1; then
        cat "$log"
        exit 1
    fi
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "$log"; then
        cat "$log"
        exit 1
    fi
    printf '%s: AddressSanitizer passed\n' "$test_name"
done
