#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

target="${1:?expected a platform and architecture}"
name="zed-editor-$target"
mkdir -p build/dist
stage="$(mktemp -d build/package.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
package="$stage/$name"
mkdir "$package"
cp -R LICENSE LICENSES modules/platform/native/editorplatform/PANGO_COPYING "$package/"
binary=zed-editor
if [[ "$target" == macos-arm64 ]]; then
    cp assets/fonts/lilex/OFL.txt "$package/LICENSES/Lilex-OFL.txt"
    cp assets/fonts/ibm-plex-sans/license.txt "$package/LICENSES/IBM-Plex-Sans-OFL.txt"
fi

if [[ "$target" == windows-x86_64 ]]; then
    binary=zed-editor.exe
    # Cairo and Pango are loaded at runtime. Follow their PE imports as well
    # as the executable's, copying only dependencies provided by UCRT64.
    bin="$(dirname "$(command -v gcc)")"
    cp -R "$bin/../share/licenses" "$package/runtime-licenses"
    pending=(build/zed-editor.exe "$bin/libcairo-2.dll" "$bin/libpangocairo-1.0-0.dll"
             "$bin/libpango-1.0-0.dll" "$bin/libgobject-2.0-0.dll" "$bin/libglib-2.0-0.dll")
    for ((i=0; i<${#pending[@]}; i++)); do
        file="${pending[i]}"
        [[ -f "$package/${file##*/}" ]] && continue
        cp "$file" "$package/"
        imports="$(objdump -p "$file" | awk '/DLL Name:/ { sub(/\r$/, "", $3); print $3 }')"
        while read -r dll; do
            if [[ -f "$bin/$dll" ]]; then pending+=("$bin/$dll"); fi
        done <<< "$imports"
    done
else
    cp build/zed-editor "$package/"
fi

# Exercise the staged binary without relying on the developer's DLL search path.
(
    cd "$package"
    if [[ "$binary" == *.exe ]]; then
        # V's GUI entry point redirects stdout to the parent console or NUL.
        export PATH="/c/Windows/System32"
        "./$binary" --version
    else
        version=$("./$binary" --version)
        echo "$version"
        [[ -z "${ZED_EDITOR_VERSION:-}" || "$version" == "zed-editor $ZED_EDITOR_VERSION "* ]]
    fi
    "./$binary" --render ../smoke.png
    test -s ../smoke.png
)

if [[ "$binary" == *.exe ]]; then
    powershell.exe -NoProfile -Command "Compress-Archive -ErrorAction Stop -Force -Path '$package' -DestinationPath 'build/dist/$name.zip'"
else
    tar -czf "build/dist/$name.tar.gz" -C "$stage" "$name"
fi
