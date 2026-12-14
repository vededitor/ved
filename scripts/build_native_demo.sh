#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

V_COMPILER="$(bash scripts/select_v.sh)"
"$V_COMPILER" -version

repo_root="$(pwd -P)"
entrypoint=cmd/native_demo
output="$repo_root/build/zed_acp_thread"
stage_timeout="${NATIVE_BUILD_TIMEOUT:-900s}"
cc="${CC:-gcc}"
mkdir -p "$repo_root/build/tmp"
export TMPDIR="${TMPDIR:-$repo_root/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$repo_root/build/tmp"
fi

v_flags=(-ownership -enable-globals -nocache -no-parallel -cc "$cc")
case "${cc##*/}" in
    tcc|tcc.exe|tinyc|tinycc|*-tcc)
        # Let V find bundled TinyCC and handle its platform-specific link and signing steps.
        timeout "$stage_timeout" "$V_COMPILER" "${v_flags[@]}" \
            -no-retry-compilation -o "$output" "$entrypoint"
        ;;
    *)
        # Let V exit before starting the native compiler to keep their memory usage separate.
        project_dir="$repo_root/build/native-demo"
        mkdir -p "$project_dir"
        timeout "$stage_timeout" "$V_COMPILER" "${v_flags[@]}" -generate-c-project "$project_dir" "$entrypoint"
        timeout "$stage_timeout" sh "$project_dir/build.sh"

        # Upstream names the exported executable after the canonical input directory.
        cp "$project_dir/${entrypoint##*/}" "$output"
        ;;
esac
printf 'Built %s\n' "$output"
