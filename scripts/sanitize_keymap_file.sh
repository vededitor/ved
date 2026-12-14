#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/keymap_file build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -g \
 -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer -fno-pie' \
 -ldflags '-fsanitize=address -no-pie' -nocache -no-parallel -no-skip-unused \
 -o build/keymap_file/behavior_asan modules/settings/keymapfile/keymap_file_test.v \
 > build/keymap_file/asan_build.log 2>&1
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 \
 build/keymap_file/behavior_asan > build/keymap_file/asan.log 2>&1
cat build/keymap_file/asan.log
if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' build/keymap_file/asan.log; then
 echo 'keymapfile: sanitizer or memory diagnostic detected' >&2
 exit 1
fi
