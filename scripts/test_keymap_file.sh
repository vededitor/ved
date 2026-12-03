#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/keymap_file build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -no-parallel -no-skip-unused -shared -o build/keymap_file/libkeymapfile.so keymapfile
# Compile this test directly: this avoids rebuilding vtest itself in ownership mode.
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -no-parallel -o build/keymap_file/behavior keymapfile/keymap_file_test.v
build/keymap_file/behavior
V_COMPILER="$V_COMPILER" python3 scripts/check_keymap_file_ownership.py
