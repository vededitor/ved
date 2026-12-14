#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile the actual tests directly; the pinned V test driver fails ownership.
for test_source in modules/search/projectsearch/*_test.v; do
    test_name="$(basename "$test_source" .v)"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
        -o "build/projectsearch_${test_name}" "$test_source"
    "build/projectsearch_${test_name}"
done
