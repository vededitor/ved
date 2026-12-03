#!/usr/bin/env bash
# Compile the translated documentation and behavioral regressions in ownership mode.
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/geometry build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -W -gc none -cc gcc -enable-globals -nocache -no-parallel)
if [[ "${GEOMETRY_SANITIZERS:-0}" == 1 ]]; then
  flags+=(-cflags '-fsanitize=address,undefined -fno-omit-frame-pointer' -ldflags '-fsanitize=address,undefined')
  # Ownership-mode standard-library code retains V's GC semantics. This checks
  # invalid access/undefined behavior, not leaks in the unmodified stdlib.
  export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0}"
fi
for suite in behavior api_examples serde; do
  source="geometry/${suite}_test.v"
  binary="build/geometry/$suite"
  "$V_COMPILER" "${flags[@]}" -path "$PWD|@vlib|@vmodules" -o "$binary" "$source" > "$binary.build.log" 2>&1 || {
    cat "$binary.build.log"
    exit 1
  }
  "$binary" > "$binary.log" 2>&1 || {
    cat "$binary.log"
    exit 1
  }
  if rg -q 'double .*free|AddressSanitizer|runtime error:' "$binary.log"; then
    cat "$binary.log"
    exit 1
  fi
  count=$(rg -c '^fn test_' "$source")
  printf 'geometry: %s %s test groups passed with -ownership\n' "$count" "$suite"
done
