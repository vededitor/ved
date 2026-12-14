#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${V_COMPILER:?Set V_COMPILER to the latest unmodified upstream V compiler}"
mkdir -p build/sandbox/asan build/tmp
export TMPDIR="$PWD/build/tmp"
for test_file in modules/sandbox/sandbox/*_test.v; do
  test_name="$(basename "$test_file" .v)"
  binary="$PWD/build/sandbox/asan/$test_name"
  "$V_COMPILER" -ownership -W -enable-globals -gc none -cc gcc -g \
    -cflags '-fsanitize=address -fno-omit-frame-pointer' -ldflags '-fsanitize=address' \
    -nocache -no-parallel -no-skip-unused -o "$binary" "$test_file"
  # V's standard-library values retain GC semantics, and test globals remain
  # live at exit. Native-resource destruction is asserted explicitly by tests.
  log="$PWD/build/sandbox/asan/${test_name}.run.log"
  ASAN_OPTIONS=detect_leaks=0:abort_on_error=1 "$binary" 2>&1 | tee "$log"
  # A V guard can intercept a second free before ASan and still return zero.
  if grep -Ei 'double.*free|AddressSanitizer|runtime error:' "$log"; then
    echo "Memory diagnostic in $log" >&2
    exit 1
  fi
done
