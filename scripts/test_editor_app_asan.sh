#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
v_compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$v_compiler" ]]; then
    printf 'Run bash scripts/update_v.sh before sanitizer validation.\n' >&2
    exit 1
fi
mkdir -p build/editor-ui build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
# Native text libraries retain process-wide caches. This gate checks invalid
# accesses and undefined behavior; it does not claim a process-wide leak audit.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
export UBSAN_OPTIONS="${UBSAN_OPTIONS:-halt_on_error=1:print_stacktrace=1}"
"$v_compiler" -version
flags=(-ownership -enable-globals -nocache -no-parallel -gc none -cc gcc
       -cflags '-fsanitize=address,undefined -fno-omit-frame-pointer -g'
       -ldflags '-fsanitize=address,undefined')
"$v_compiler" "${flags[@]}" -o build/editor-ui/document_asan editorapp/document_test.v
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' ./build/editor-ui/document_asan
"$v_compiler" "${flags[@]}" -o build/editor-ui/integration_asan tests/editor_app
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' ./build/editor-ui/integration_asan
