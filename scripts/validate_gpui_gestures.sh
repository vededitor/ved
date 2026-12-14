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
    # V can guard a second free and still exit zero; treat that as a failure.
    python3 - "$log" <<'PY'
from pathlib import Path
import re
import sys
text = Path(sys.argv[1]).read_text()
if re.search(r'double[^\n]*free|AddressSanitizer|runtime error:', text, re.I):
    raise SystemExit('Memory diagnostic in ' + sys.argv[1])
PY
}
"$V_COMPILER" -version
git -C "$(dirname "$V_COMPILER")" rev-parse HEAD || true
run_logged build/gpui_gestures/check.log "$V_COMPILER" -ownership -W -nocache -no-parallel -check -shared modules/gpui/gpuigestures
run_logged build/gpui_gestures/build.log "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -shared -o build/gpui_gestures/libgpuigestures.so modules/gpui/gpuigestures
run_logged build/gpui_gestures/test_build.log "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -o build/gpui_gestures/behavior modules/gpui/gpuigestures/gestures_test.v
run_logged build/gpui_gestures/behavior.log build/gpui_gestures/behavior
V_COMPILER="$V_COMPILER" python3 scripts/check_gpui_gestures_ownership.py
run_logged build/gpui_gestures/sanitizer_build.log "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags "-pipe -fsanitize=address,undefined -fno-omit-frame-pointer" -ldflags "-fsanitize=address,undefined" -nocache -no-parallel -no-skip-unused -o build/gpui_gestures/behavior_sanitized modules/gpui/gpuigestures/gestures_test.v
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1 run_logged build/gpui_gestures/sanitizer.log build/gpui_gestures/behavior_sanitized
