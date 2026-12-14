#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# The pinned compiler's v-test driver is not ownership-clean. Compile each
# native regression executable directly, with the same flags as the module.
for test_source in modules/agent/agentthread/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/agentthread_${test_name}" "$test_source"
    "build/agentthread_${test_name}"
done
