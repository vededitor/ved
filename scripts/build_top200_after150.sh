#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Use the latest unmodified upstream compiler, as required by AGENTS.md.
# Set V_COMPILER to an already refreshed compiler to reuse a prepared toolchain.
if [[ -z "${V_COMPILER:-}" ]]; then
    mkdir -p build/tmp
    export TMPDIR="$PWD/build/tmp"
    bash scripts/update_v.sh
    mkdir -p build/top200_after150
    "$PWD/build/toolchain/v/v" -nocache -d ownership -gc none -prealloc \
        -o "$PWD/build/top200_after150/v_ownership" build/toolchain/v/cmd/v
    V_COMPILER="$PWD/build/top200_after150/v_ownership"
fi
if [[ -z "${TMPDIR:-}" || ! -d "$TMPDIR" || ! -w "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
mkdir -p "$TMPDIR" build/top200_after150
"$V_COMPILER" -version

# Compile fresh: current module-cache headers can corrupt generic Arc methods.
# The default path builds the ownership compiler once; V_COMPILER may likewise
# name an already prepared ownership-enabled compiler to avoid bootstrapping.
flags=(-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel -path "$PWD|@vlib|@vmodules")
all_modules=(hangdetector bracketcolorization copilotmodel mermaid chatcompletion lspbutton worktreeservice projectsettings pendingkeystrokes promptformat)
modules=("${all_modules[@]}")
if (( $# > 0 )); then
    modules=("$@")
    for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
        if [[ " ${all_modules[*]} " != *" $module "* ]]; then
            printf 'Unknown batch module: %s\n' "$module" >&2
            exit 2
        fi
    done
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    "$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o "build/top200_after150/lib${module}.so" "$module_path"
    printf 'PRODUCTION_PASS %s\n' "$module"
    for source in "$module_path"/*_test.v; do
        [[ -f "$source" ]] || continue
        binary="build/top200_after150/${module}_$(basename "$source" .v)"
        "$V_COMPILER" "${flags[@]}" -o "$binary" "$source"
        "$binary"
        printf 'BEHAVIOR_PASS %s\n' "$source"
    done
done
if (( $# == 0 )) && [[ -f examples/top200_after150/main.v ]]; then
    "$V_COMPILER" "${flags[@]}" -no-skip-unused -o build/top200_after150/combined examples/top200_after150
    build/top200_after150/combined
fi
V_COMPILER="$V_COMPILER" python3 scripts/check_top200_after150_ownership.py
