#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
OWNERSHIP_CC="${OWNERSHIP_CC:-gcc}"
mkdir -p build/zetaprompt-asan build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# V stdlib leaves GC-managed shared values in -gc none builds. This suite checks
# invalid accesses and double frees; Arc lifetime tests verify final destruction.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
for source in modules/agent/edit_prediction/zetaprompt/*_test.v; do
    name="$(basename "$source" .v)"
    binary="build/zetaprompt-asan/$name"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -gc none \
        -cc "$OWNERSHIP_CC" -cflags '-fsanitize=address -fno-omit-frame-pointer -g' \
        -ldflags '-fsanitize=address' -o "$binary" "$source"
    output="$binary.log"
    if ! "$binary" >"$output" 2>&1; then
        cat "$output"
        exit 1
    fi
    cat "$output"
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "$output"; then
        exit 1
    fi
    printf 'PASS zetaprompt ASAN/%s\n' "$name"
done
