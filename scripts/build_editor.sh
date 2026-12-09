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

# libzed-ui2 is a thin C ABI over unmodified UI2. Like V's standard library,
# UI2 keeps V's value semantics, so the same V source revision builds it
# without the ownership checker. The editor itself is built with -ownership.
V_VALUES="$(bash scripts/select_v.sh --values)"
library=build/libzed-ui2.so
# Each image keeps its own V runtime symbols.
library_flags=(-cflags -Wl,-soname,libzed-ui2.so -cflags -Wl,-Bsymbolic)
if [[ "$host_os" == Darwin ]]; then
    library=build/libzed-ui2.dylib
    library_flags=()
fi
"$V_VALUES" -enable-globals -gc boehm -shared -cc "$cc" -d ui2_custom_rendering ${library_flags[@]+"${library_flags[@]}"} \
    -path "$PWD/build/ui2-modules|@vlib" -o "$library" ui2host
if [[ "$host_os" == Darwin ]]; then
    install_name_tool -id @rpath/libzed-ui2.dylib "$library"
fi

"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -cc "$cc" -no-retry-compilation \
    -o build/zed-editor cmd/editor
printf 'Built %s/build/zed-editor\n' "$PWD"
