#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/hoverpopover build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/hoverpopover/regressions modules/editor/hoverpopover/hover_popover_test.v
build/hoverpopover/regressions > build/hoverpopover/regressions.log 2>&1 || { cat build/hoverpopover/regressions.log; exit 1; }
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/hoverpopover/regressions.log; then
  cat build/hoverpopover/regressions.log
  exit 1
fi
printf 'hoverpopover: 8 behavior and lifecycle regressions passed\n'
