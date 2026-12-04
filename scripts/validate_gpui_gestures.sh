#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/gpui_gestures build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
run_logged() {
    local log="$1"
    shift
    if ! "$@" > "$log" 2>&1; then
        cat "$log"
        return 1
    fi
    cat "$log"
}
"$V_COMPILER" -version
git -C "$(dirname "$V_COMPILER")" rev-parse HEAD || true
run_logged build/gpui_gestures/check.log "$V_COMPILER" -ownership -W -nocache -no-parallel -check -shared gpuigestures
run_logged build/gpui_gestures/build.log "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -shared -o build/gpui_gestures/libgpuigestures.so gpuigestures
run_logged build/gpui_gestures/test_build.log "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -o build/gpui_gestures/behavior gpuigestures/gestures_test.v
run_logged build/gpui_gestures/behavior.log build/gpui_gestures/behavior
