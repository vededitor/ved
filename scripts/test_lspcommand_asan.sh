#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
export ASAN_OPTIONS=detect_leaks=0:halt_on_error=1
sources=("$@")
if [ "${#sources[@]}" -eq 0 ]; then sources=(modules/project/lspcommand/*_test.v); fi
for source in "${sources[@]}"; do
    name="$(basename "$source" .v)"
    binary="build/lspcommand_${name}_asan"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -gc none -cc gcc \
        -cflags '-fsanitize=address -fno-omit-frame-pointer -g' -ldflags '-fsanitize=address' \
        -o "$binary" "$source" > "${binary}_compile.log" 2>&1 || { cat "${binary}_compile.log"; exit 1; }
    "$binary" > "${binary}.log" 2>&1 || { cat "${binary}.log"; exit 1; }
    if rg -q 'AddressSanitizer|runtime error:|double .*free' "${binary}.log"; then
        cat "${binary}.log"
        exit 1
    fi
    printf '%s: ASAN passed\n' "$name"
done
