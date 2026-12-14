#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
VISUAL_RUNNER_V="${V_COMPILER:-${V:-v}}"
: "${TMPDIR:=$PWD/build/tmp}"
export TMPDIR
mkdir -p "$TMPDIR"
work=$(mktemp -d "$TMPDIR/visualtestrunner.XXXXXX")
trap 'rm -rf "$work"' EXIT HUP INT TERM
"$VISUAL_RUNNER_V" -ownership -W -gc none -cc gcc -nocache -no-parallel -enable-globals -no-skip-unused -o "$work/behavior" modules/application/visualtestrunner/behavior_test.v
if ! "$work/behavior" >"$work/log" 2>&1; then cat "$work/log"; exit 1; fi
cat "$work/log"
if rg -i 'AddressSanitizer|runtime error:|double.{0,20}free|use.after.free' "$work/log"; then exit 1; fi
printf '%s\n' 'visualtestrunner: behavior, scenario and lifecycle checks passed'
