#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/filefinder build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
 -nocache -no-parallel -no-skip-unused -path "$PWD|@vlib|@vmodules" \
 -shared -o build/filefinder/libfilefinder.so modules/search/filefinder > build/filefinder/build.log 2>&1
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
 -nocache -no-parallel -no-skip-unused -path "$PWD|@vlib|@vmodules" \
 -o build/filefinder/behavior modules/search/filefinder/file_finder_test.v > build/filefinder/behavior_build.log 2>&1
build/filefinder/behavior > build/filefinder/behavior.log 2>&1
cat build/filefinder/behavior.log
if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' build/filefinder/behavior.log; then
 echo 'filefinder: memory diagnostic detected' >&2
 exit 1
fi
python3 scripts/check_file_finder_ownership.py
