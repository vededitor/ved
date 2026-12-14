#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/elicitation build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -g -no-parallel \
  -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer -fno-pie' \
  -ldflags '-fsanitize=address -no-pie' \
  -o build/elicitation/behavior_asan modules/agent/elicitation/elicitation_test.v
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 build/elicitation/behavior_asan
echo 'Elicitation: 7 behavior groups passed under AddressSanitizer'
