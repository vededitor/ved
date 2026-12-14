#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/threadmetadatastore build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 scripts/record_thread_metadata_store_translation.py --test-sql
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/threadmetadatastore/behavior_tests modules/agent/threadmetadatastore/behavior_test.v
./build/threadmetadatastore/behavior_tests
