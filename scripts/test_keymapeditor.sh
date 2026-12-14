#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/keymapeditor build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/keymapeditor/regressions modules/settings/keymapeditor/keymap_editor_test.v
build/keymapeditor/regressions > build/keymapeditor/regressions.log 2>&1 || {
  cat build/keymapeditor/regressions.log
  exit 1
}
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/keymapeditor/regressions.log; then
  cat build/keymapeditor/regressions.log
  exit 1
fi
cat build/keymapeditor/regressions.log
