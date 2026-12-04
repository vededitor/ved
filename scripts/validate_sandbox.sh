#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${V_COMPILER:?Set V_COMPILER to the latest unmodified upstream V compiler}"
mkdir -p build/sandbox build/tmp
export TMPDIR="$PWD/build/tmp"
"$V_COMPILER" -version
git -C "$(dirname "$V_COMPILER")" rev-parse HEAD
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared sandbox
"$V_COMPILER" -ownership -enable-globals -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -shared -o build/sandbox/libsandbox.so sandbox
for test_file in sandbox/*_test.v; do
  test_name="$(basename "$test_file" .v)"
  "$V_COMPILER" -ownership -enable-globals -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -o "build/sandbox/$test_name" "$test_file"
  "build/sandbox/$test_name"
done
