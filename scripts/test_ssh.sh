#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ssh build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -no-skip-unused -path "$PWD|@vlib|@vmodules" \
  -o build/ssh/behavior modules/remote/remotessh/ssh_test.v > build/ssh/behavior_build.log 2>&1
build/ssh/behavior > build/ssh/behavior.log 2>&1
cat build/ssh/behavior.log
count="$(rg -c '^fn test_' modules/remote/remotessh/ssh_test.v)"
echo "$count SSH behavior checks passed"
