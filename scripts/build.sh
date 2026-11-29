#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -check -shared acpthread
"$V_COMPILER" -ownership -enable-globals -shared -o build/libacpthread.so acpthread
"$V_COMPILER" -ownership -enable-globals -o build/zed_acp_thread .
