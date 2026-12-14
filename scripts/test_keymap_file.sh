#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/keymap_file build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused \
 -shared -o build/keymap_file/libkeymapfile.so modules/settings/keymapfile > build/keymap_file/build.log 2>&1
# Compile this test directly: this avoids rebuilding vtest itself in ownership mode.
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused \
 -o build/keymap_file/behavior modules/settings/keymapfile/keymap_file_test.v > build/keymap_file/behavior_build.log 2>&1
build/keymap_file/behavior > build/keymap_file/behavior.log 2>&1
cat build/keymap_file/behavior.log
if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' build/keymap_file/behavior.log; then
 echo 'keymapfile: memory diagnostic detected' >&2
 exit 1
fi
V_COMPILER="$V_COMPILER" python3 scripts/check_keymap_file_ownership.py
