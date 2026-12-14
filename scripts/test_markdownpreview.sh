#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/markdownpreview build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/markdownpreview/regressions modules/ui/markdownpreview/markdown_preview_test.v
build/markdownpreview/regressions > build/markdownpreview/regressions.log 2>&1 || {
  cat build/markdownpreview/regressions.log
  exit 1
}
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/markdownpreview/regressions.log; then
  cat build/markdownpreview/regressions.log
  exit 1
fi
printf 'markdownpreview: 9 behavior and ownership regression groups passed\n'
