#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/displaymap build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/displaymap/regressions modules/editor/displaymap/display_map_test.v
build/displaymap/regressions > build/displaymap/regressions.log 2>&1 || {
  cat build/displaymap/regressions.log
  exit 1
}
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/displaymap/regressions.log; then
  cat build/displaymap/regressions.log
  exit 1
fi
printf 'displaymap: 14 behavior and ownership regressions passed\n'
