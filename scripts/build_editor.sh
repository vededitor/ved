#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
if [[ -z "${V_COMPILER:-}" ]]; then
    bash scripts/update_v.sh
    V_COMPILER="$PWD/build/toolchain/v/v"
fi
"$V_COMPILER" -version
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o build/zed-editor cmd/editor
printf 'Built %s/build/zed-editor\n' "$PWD"
