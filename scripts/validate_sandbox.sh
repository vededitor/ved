#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${V_COMPILER:?Set V_COMPILER to the latest unmodified upstream V compiler}"
mkdir -p build/sandbox build/tmp
export TMPDIR="$PWD/build/tmp"
run_checked() {
  local log="$1"
  shift
  "$@" 2>&1 | tee "$log"
  # V can report a guarded double free while still exiting successfully.
  if grep -Ei 'double.*free|AddressSanitizer|runtime error:' "$log"; then
    echo "Memory diagnostic in $log" >&2
    return 1
  fi
}
"$V_COMPILER" -version
git -C "$(dirname "$V_COMPILER")" rev-parse HEAD
"$V_COMPILER" -ownership -W -enable-globals -nocache -no-parallel -check -shared modules/sandbox/sandbox
"$V_COMPILER" -ownership -W -enable-globals -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -shared -o build/sandbox/libsandbox.so modules/sandbox/sandbox
for test_file in modules/sandbox/sandbox/*_test.v; do
  test_name="$(basename "$test_file" .v)"
  "$V_COMPILER" -ownership -W -enable-globals -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -o "build/sandbox/$test_name" "$test_file"
  run_checked "build/sandbox/${test_name}.run.log" "build/sandbox/$test_name"
done
# Also retain the compiler's default dead-code elimination: exported teardown
# must keep its custom destructors reachable without -no-skip-unused.
"$V_COMPILER" -ownership -W -enable-globals -gc none -cc gcc -cflags -pipe -nocache -no-parallel -o build/sandbox/runtime_default modules/sandbox/sandbox/runtime_behavior_test.v
run_checked build/sandbox/runtime_default.run.log build/sandbox/runtime_default
