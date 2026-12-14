#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/elicitation build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -cflags -pipe \
  -no-parallel -nocache -no-skip-unused -shared -o build/elicitation/libelicitation.so modules/agent/elicitation
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -cflags -pipe \
  -no-parallel -nocache -o build/elicitation/behavior modules/agent/elicitation/elicitation_test.v
build/elicitation/behavior
echo 'Elicitation: 7 behavior groups passed'
V_COMPILER="$V_COMPILER" python3 scripts/check_elicitation_ownership.py
