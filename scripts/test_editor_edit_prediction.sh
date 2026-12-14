#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editor_edit_prediction/tmp
export TMPDIR="${EDITOR_EDIT_PREDICTION_TMPDIR:-$PWD/build/editor_edit_prediction/tmp}"
"$V_COMPILER" -nocache -ownership -W -gc none -cc gcc -cflags -pipe -no-parallel -no-skip-unused -shared -o build/editor_edit_prediction/libeditoreditprediction.so modules/editor/editoreditprediction
# Direct test compilation keeps vtest's own build outside this module's gate.
for suite in core render; do
 "$V_COMPILER" -nocache -ownership -W -gc none -cc gcc -cflags -pipe -no-parallel -no-skip-unused -o "build/editor_edit_prediction/$suite" "editoreditprediction/${suite}_test.v"
 "build/editor_edit_prediction/$suite"
done
V_COMPILER="$V_COMPILER" python3 scripts/check_editor_edit_prediction_ownership.py
