#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Inspection modes do not refresh the compiler or run any native code.
for argument in "$@"; do
    case "$argument" in
        --help|-h|--plan)
            exec python3 scripts/verify_top200_after150_batch4.py "$@"
            ;;
    esac
done

mkdir -p build/top200_after150_batch4/tmp
if [[ -z "${TMPDIR:-}" || ! -d "$TMPDIR" || ! -w "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/top200_after150_batch4/tmp"
fi

# New runs refresh unmodified upstream V. A prepared ownership compiler may
# be supplied to measure every gate against the same freshly built revision.
if [[ -z "${V_COMPILER:-}" ]]; then
    bash scripts/update_v.sh
    "$PWD/build/toolchain/v/v" -nocache -d ownership -gc none -prealloc \
        -o "$PWD/build/toolchain/v/v_ownership" build/toolchain/v/cmd/v
    export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
    export V_SOURCE_ROOT="$PWD/build/toolchain/v"
fi

exec python3 scripts/verify_top200_after150_batch4.py "$@"
