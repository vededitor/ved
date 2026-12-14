#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
OWNERSHIP_CC="${OWNERSHIP_CC:-gcc}"
mkdir -p build/ownership-asan build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# V's stdlib keeps GC-managed values in -gc none builds. Check invalid accesses
# and double frees here; native lifetime tests separately count final releases.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
for module in projectpanel sidebar multibuffer; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    for test_source in "$module_path"/*_test.v; do
        test_name="$(basename "$test_source" .v)"
        test_binary="build/ownership-asan/${module}_${test_name}"
        "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
            -gc none -cc "$OWNERSHIP_CC" \
            -cflags '-fsanitize=address -fno-omit-frame-pointer -g' \
            -ldflags '-fsanitize=address' -o "$test_binary" "$test_source"
        "$test_binary"
    done
done
