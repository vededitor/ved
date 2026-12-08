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
v_flags=(-ownership -enable-globals -nocache -no-parallel)
if [[ -n "${CC:-}" ]]; then
    v_flags+=(-cc "$CC" -no-retry-compilation)
    case "$(uname -s):${CC##*/}" in
        Darwin:tcc|Darwin:tcc.exe|Darwin:tinyc|Darwin:tinycc|Darwin:*-tcc)
            # TinyCC links the AppKit bridge as a library. Clang compiles its Objective-C source.
            xcrun clang -dynamiclib -fobjc-arc editorplatform/native_macos.m \
                -framework AppKit -framework CoreText -framework CoreGraphics -framework ImageIO \
                -Wl,-install_name,@loader_path/libzed-appkit.dylib -o build/libzed-appkit.dylib
            v_flags+=(-d zed_appkit_dylib)
            ;;
    esac
fi
"$V_COMPILER" "${v_flags[@]}" -o build/zed-editor cmd/editor
printf 'Built %s/build/zed-editor\n' "$PWD"
