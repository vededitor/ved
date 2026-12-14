#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile each real regression executable directly: the pinned compiler's
# bundled `v test` driver does not itself pass ownership checking.
for test_source in modules/agent/acp/acpv1/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/acpv1_${test_name}" "$test_source"
    "build/acpv1_${test_name}"
done
