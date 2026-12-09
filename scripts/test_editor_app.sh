#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
v_compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$v_compiler" ]]; then
    printf 'Run bash scripts/update_v.sh before testing the editor.\n' >&2
    exit 1
fi
mkdir -p build/editor-ui build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
"$v_compiler" -version
V_COMPILER="$v_compiler" bash scripts/test_editor_app_ownership.sh
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -o build/editor-ui/document_tests editorapp/document_test.v
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' ./build/editor-ui/document_tests
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -o build/editor-ui/integration tests/editor_app
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' ./build/editor-ui/integration "$@"
V_COMPILER="$v_compiler" bash scripts/test_editor_platform.sh "$@"
V_COMPILER="$v_compiler" bash scripts/build_editor.sh
# Host tests import UI2 from the same managed checkout as the editor.
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -d ui2_custom_rendering \
    -path "$PWD/build/ui2-modules|@vlib" -o build/editor-ui/host_tests editorhost/host_test.v
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' ./build/editor-ui/host_tests
./build/zed-editor --help
if [[ "${1:-}" == "--x11" ]]; then
    bash scripts/test_editor_x11.sh
fi
