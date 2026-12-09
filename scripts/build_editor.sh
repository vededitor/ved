#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
V_COMPILER="$(bash scripts/select_v.sh)"
"$V_COMPILER" -version
# UI2 owns the editor window. Use latest upstream UI2, not ~/.vmodules.
bash scripts/install_ui2.sh
printf 'UI2 source revision: %s\n' "$(git -C build/ui2-modules/ui2 rev-parse HEAD)"

host_os="$(uname -s)"
cc="${CC:-}"
if [[ -z "$cc" ]]; then
    # Sokol's macOS backend and the AppKit bridge are Objective-C.
    cc=$([[ "$host_os" == Darwin ]] && printf clang || printf cc)
fi
case "${cc##*/}" in
    tcc|tcc.exe|tinyc|tinycc|*-tcc)
        printf 'The UI2 window host needs Clang or GCC; TinyCC cannot build Sokol.\n' >&2
        exit 1
        ;;
esac
printf 'Editor C compiler: %s\n' "$cc"

# UI2's v.mod declares value semantics, so the ownership-checked editor
# imports it like the standard library.
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -cc "$cc" -no-retry-compilation \
    -d ui2_custom_rendering -path "$PWD/build/ui2-modules|@vlib" -o build/zed-editor cmd/editor
printf 'Built %s/build/zed-editor\n' "$PWD"
