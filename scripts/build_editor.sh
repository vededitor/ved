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

host_os="$(uname -s)"
cc="${CC:-}"
v_c_options='(^|[[:space:]])(-prod|-cc)([[:space:]]|$)'
if [[ -z "$cc" && "$host_os" == Darwin && ! ${VFLAGS:-} =~ $v_c_options ]]; then
    v_root="$("$V_COMPILER" env VROOT)"
    bundled_tcc="$v_root/thirdparty/tcc/tcc.exe"
    if [[ -x "$bundled_tcc" ]] && "$bundled_tcc" -v >/dev/null 2>&1; then
        cc="$bundled_tcc"
    fi
fi

v_flags=(-ownership -enable-globals -nocache -no-parallel)
if [[ -n "$cc" ]]; then
    printf 'Editor C compiler: %s\n' "$cc"
    v_flags+=(-cc "$cc" -no-retry-compilation)
    case "$host_os:${cc##*/}" in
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
