#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile real regression executables directly. The pinned vtest driver itself
# does not pass -ownership, so using it would test the driver instead of this port.
for test_source in modules/ui/markdownview/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/markdownview_${test_name}" "$test_source"
    "build/markdownview_${test_name}"
done
