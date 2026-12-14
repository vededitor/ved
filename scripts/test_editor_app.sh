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
bash scripts/test_editor_log.sh
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -o build/editor-ui/document_tests modules/application/editorapp/document_test.v
bash scripts/run_editor_test.sh ./build/editor-ui/document_tests
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -o build/editor-ui/integration tests/desktop/editor_app
bash scripts/run_editor_test.sh ./build/editor-ui/integration "$@"
V_COMPILER="$v_compiler" bash scripts/test_editor_platform.sh "$@"
V_COMPILER="$v_compiler" bash scripts/build_editor.sh
# Host tests import V UI from the same managed checkout as the editor.
"$v_compiler" -ownership -enable-globals -nocache -no-parallel -d ui_custom_rendering \
    -path "$PWD/build/ui-modules|@vlib" -o build/editor-ui/host_tests modules/application/editorhost/host_test.v
bash scripts/run_editor_test.sh ./build/editor-ui/host_tests
bash scripts/run_editor_test.sh ./build/zed-editor --help
if [[ "${1:-}" == "--x11" ]]; then
    bash scripts/test_editor_x11.sh
fi
