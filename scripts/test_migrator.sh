#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/migrator build/tmp
export TMPDIR="$PWD/build/tmp"
compiler="${V_COMPILER:-v}"
log="$PWD/build/migrator/regressions.log"
if ! "$compiler" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" modules/settings/migrator/migrator_test.v >"$log" 2>&1; then
  cat "$log"
  exit 1
fi
cat "$log"
if rg -i 'double free|AddressSanitizer|runtime error:' "$log"; then
  exit 1
fi
echo 'migrator: ten source behavior and resource lifetime scenarios passed'
