#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-v}"
mkdir -p build/collabrpc build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$compiler" -ownership -enable-globals -nocache -no-parallel -o build/collabrpc/regression modules/collaboration/collabrpc/regression_test.v

build/collabrpc/regression
