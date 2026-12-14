#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="$PWD/build/tmp"
sources=("$@")
if [ "${#sources[@]}" -eq 0 ]; then sources=(modules/project/lspcommand/*_test.v); fi
for source in "${sources[@]}"; do
    name="$(basename "$source" .v)"
    binary="build/lspcommand_${name}"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o "$binary" "$source" > "${binary}_compile.log" 2>&1 || { cat "${binary}_compile.log"; exit 1; }
    "$binary" > "${binary}.log" 2>&1 || { cat "${binary}.log"; exit 1; }
    if rg -q 'double .*free|AddressSanitizer|runtime error:' "${binary}.log"; then
        cat "${binary}.log"
        exit 1
    fi
    printf '%s: passed\n' "$name"
done
