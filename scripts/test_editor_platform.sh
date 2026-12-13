#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
v_compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$v_compiler" ]]; then
  printf 'Run bash scripts/update_v.sh before testing the native editor host.\n' >&2
  exit 1
fi
mkdir -p build/editor-platform build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
"$v_compiler" -version
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -o build/editor-platform/probe examples/editor_platform_probe
./build/editor-platform/probe build/editor-platform/raster.png "$@" 2>&1 | tee build/editor-platform/probe.log
bash scripts/check_editor_log.sh build/editor-platform/probe.log
