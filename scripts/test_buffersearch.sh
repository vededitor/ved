#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/buffersearch build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/buffersearch/regressions modules/search/buffersearch/buffer_search_test.v
if ! build/buffersearch/regressions > build/buffersearch/regressions.log 2>&1; then
  cat build/buffersearch/regressions.log
  exit 1
fi
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/buffersearch/regressions.log; then
  cat build/buffersearch/regressions.log
  exit 1
fi
printf 'buffersearch: 9 focused behavior and lifecycle regressions passed\n'
