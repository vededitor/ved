#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/filefinder build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -g \
 -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer -fno-pie' \
 -ldflags '-fsanitize=address -no-pie' \
 -enable-globals -nocache -no-parallel -no-skip-unused \
 -path "$PWD|@vlib|@vmodules" \
 -o build/filefinder/behavior_asan modules/search/filefinder/file_finder_test.v \
 > build/filefinder/asan_build.log 2>&1
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 \
 build/filefinder/behavior_asan > build/filefinder/asan.log 2>&1
cat build/filefinder/asan.log
if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' build/filefinder/asan.log; then
 echo 'filefinder: sanitizer or memory diagnostic detected' >&2
 exit 1
fi
