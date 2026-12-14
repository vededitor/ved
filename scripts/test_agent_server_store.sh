#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/agentserverstore build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/agentserverstore/libagentserverstore.so agentserverstore
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/agentserverstore/behavior \
  modules/project/agentserverstore/behavior_test.v
if ! ./build/agentserverstore/behavior > build/agentserverstore/behavior.log 2>&1; then
  cat build/agentserverstore/behavior.log
  exit 1
fi
cat build/agentserverstore/behavior.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/agentserverstore/behavior.log; then
  exit 1
fi
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/agentserverstore/example examples/agent_server_store
if ! ./build/agentserverstore/example > build/agentserverstore/example.log 2>&1; then
  cat build/agentserverstore/example.log
  exit 1
fi
cat build/agentserverstore/example.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/agentserverstore/example.log; then
  exit 1
fi
