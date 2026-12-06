#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Follow the compiler policy used by scripts/build.sh. An explicit V_COMPILER
# must already be the latest unmodified upstream V compiler.
if [[ -z "${V_COMPILER:-}" ]]; then
    bash scripts/update_v.sh
    V_COMPILER="$PWD/build/toolchain/v/v"
fi
"$V_COMPILER" -version

repo_root="$(pwd -P)"
project_dir="$repo_root/build/native-demo"
stage_timeout="${NATIVE_BUILD_TIMEOUT:-900s}"
mkdir -p "$project_dir" "$repo_root/build/tmp"
export TMPDIR="${TMPDIR:-$repo_root/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$repo_root/build/tmp"
fi

# Export the complete C program with ownership checking enabled, then allow V
# to exit before starting the C compiler. This avoids overlapping their memory
# usage on the combined application. V supplies every native source, flag and
# library in build.sh; do not reconstruct or maintain a separate linker recipe.
timeout "$stage_timeout" "$V_COMPILER" \
    -ownership -enable-globals -nocache -no-parallel -cc "${CC:-gcc}" \
    -generate-c-project "$project_dir" .
timeout "$stage_timeout" sh "$project_dir/build.sh"

# Upstream names the exported executable after the canonical input directory.
cp "$project_dir/$(basename "$repo_root")" "$repo_root/build/zed_acp_thread"
printf 'Built %s\n' "$repo_root/build/zed_acp_thread"
