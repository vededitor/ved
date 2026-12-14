#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
V_FORMATTER="${V_FORMATTER:-v}"
mkdir -p build/terminalview build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_FORMATTER" fmt -verify terminalview examples/terminalview
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/terminalview/libterminalview.so modules/terminal/terminalview
python3 - <<'PY'
import json, subprocess
mapping = json.load(open('translations/mappings/terminal/terminal_view_translation_map.json'))
output = subprocess.check_output(['nm', '-a', '--defined-only', 'build/terminalview/libterminalview.so'], text=True)
names = {line.split()[-1] for line in output.splitlines() if line.split()}
expected = {symbol for category in ['functions', 'macros', 'closures'] for item in mapping[category] for symbol in item['v_symbols']}
missing = sorted(s for s in expected if 'terminalview__' + s not in names)
assert not missing, missing
print(f"Verified all {len(expected)} mapped function/macro/closure symbols in complete native library.")
PY
"$V_COMPILER" "${flags[@]}" -o build/terminalview/behavior modules/terminal/terminalview/behavior_test.v
build/terminalview/behavior > build/terminalview/behavior.log 2>&1
cat build/terminalview/behavior.log
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/terminalview/behavior.log; then
  printf 'terminalview: runtime ownership diagnostic detected\n' >&2
  exit 1
fi
"$V_COMPILER" "${flags[@]}" -o build/terminalview/example examples/terminalview
build/terminalview/example
V_COMPILER="$V_COMPILER" python3 scripts/check_terminalview_ownership.py
printf 'terminalview: complete native library, 14 behavior groups, example, and ownership gates passed\n'
