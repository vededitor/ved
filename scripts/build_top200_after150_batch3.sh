#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p build/top200_after150_batch3/tmp
if [[ -z "${TMPDIR:-}" || ! -d "$TMPDIR" || ! -w "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/top200_after150_batch3/tmp"
fi

# Refresh unmodified upstream V for a new run. A prepared ownership compiler
# may be supplied to reuse the same measured compiler across parallel work.
if [[ -z "${V_COMPILER:-}" ]]; then
    bash scripts/update_v.sh
    "$PWD/build/toolchain/v/v" -nocache -d ownership -gc none -prealloc \
        -o "$PWD/build/toolchain/v/v_ownership" build/toolchain/v/cmd/v
    export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
    export V_SOURCE_ROOT="$PWD/build/toolchain/v"
fi

exec python3 scripts/verify_top200_after150_batch3.py "$@"
