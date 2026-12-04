#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/editor_edit_prediction/tmp
export TMPDIR="${EDITOR_EDIT_PREDICTION_TMPDIR:-$PWD/build/editor_edit_prediction/tmp}"
for suite in core render; do
 "$V_COMPILER" -nocache -ownership -W -gc none -cc gcc -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer' -ldflags '-fsanitize=address' -no-parallel -no-skip-unused -o "build/editor_edit_prediction/${suite}_asan" "editoreditprediction/${suite}_test.v"
 ASAN_OPTIONS=detect_leaks=0 "build/editor_edit_prediction/${suite}_asan" >"build/editor_edit_prediction/${suite}_asan.log" 2>&1
 cat "build/editor_edit_prediction/${suite}_asan.log"
 if rg -q 'double string.free|ERROR: AddressSanitizer|DEADLYSIGNAL' "build/editor_edit_prediction/${suite}_asan.log"; then
  exit 1
 fi
done
