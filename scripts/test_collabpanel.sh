#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/collabpanel build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/collabpanel/regressions modules/collaboration/collabpanel/collab_panel_test.v
build/collabpanel/regressions > build/collabpanel/regressions.log 2>&1 || { cat build/collabpanel/regressions.log; exit 1; }
if rg -q 'double .*free|AddressSanitizer|runtime error:' build/collabpanel/regressions.log; then
  cat build/collabpanel/regressions.log
  exit 1
fi
cat build/collabpanel/regressions.log
