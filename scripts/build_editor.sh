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
# V UI owns the editor window. Use latest upstream V UI, not ~/.vmodules.
bash scripts/install_ui.sh
printf 'V UI source revision: %s\n' "$(git -C build/ui-modules/ui rev-parse HEAD)"

host_os="$(uname -s)"
cc="${CC:-}"
ui_modules="$PWD/build/ui-modules"
flags=(-ownership -enable-globals -nocache -no-parallel)
case "$host_os" in
    Darwin)
        # Development builds resolve $embed_file against the source tree.
        # The macOS host needs its fonts and icons after the checkout is gone.
        flags+=(-prod)
        ;;
    MINGW*|MSYS*)
        cc="${cc:-gcc}"
        ui_modules="$(cygpath -m "$ui_modules")"
        ;;
esac
if [[ -z "$cc" ]]; then
    # Sokol's macOS backend and the AppKit bridge are Objective-C.
    cc=$([[ "$host_os" == Darwin ]] && printf clang || printf cc)
fi
case "${cc##*/}" in
    tcc|tcc.exe|tinyc|tinycc|*-tcc)
        printf 'The V UI window host needs Clang or GCC; TinyCC cannot build Sokol.\n' >&2
        exit 1
        ;;
esac
printf 'Editor C compiler: %s\n' "$cc"

# V UI's v.mod declares value semantics, so the ownership-checked editor
# imports it like the standard library.
"$V_COMPILER" "${flags[@]}" -cc "$cc" -no-retry-compilation \
    -d ui_custom_rendering -path "$ui_modules|@vlib" -o build/zed-editor cmd/editor
printf 'Built %s/build/zed-editor\n' "$PWD"
