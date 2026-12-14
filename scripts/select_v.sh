#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

has_unicode() {
    local v_root
    v_root="$("$1" env VROOT 2>/dev/null)" || return 1
    v_root="${v_root%$'\r'}"
    [[ -n "$v_root" ]] || return 1
    case "$v_root" in
        [A-Za-z]:*) v_root="$(cygpath -u "$v_root")" || return 1 ;;
    esac
    [[ -d "$v_root/vlib/unicode" ]]
}

if [[ -n "${V_COMPILER:-}" ]]; then
    if ! has_unicode "$V_COMPILER"; then
        printf 'Cannot find the upstream unicode module for V_COMPILER=%s. Update that V installation or unset V_COMPILER to use automatic selection.\n' "$V_COMPILER" >&2
        exit 1
    fi
    printf '%s\n' "$V_COMPILER"
elif has_unicode v; then
    printf 'v\n'
else
    printf 'The V on PATH is unavailable or lacks the upstream unicode module. Using repository-managed upstream V.\n' >&2
    (
        # A C compiler selected for Zed must not be used to bootstrap V.
        unset CC CPPFLAGS CFLAGS LDFLAGS MAKEFLAGS MFLAGS MAKEOVERRIDES VFLAGS VEXE
        bash scripts/update_v.sh --reuse
    ) >&2
    printf '%s/build/toolchain/v/v\n' "$PWD"
fi
