#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
V_FORMATTER="${V_FORMATTER:-v}"
mkdir -p build/contextmenu build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_FORMATTER" fmt -verify contextmenu examples/contextmenu
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/contextmenu/libcontextmenu.so modules/ui/contextmenu
python3 - <<'PY'
import json, subprocess
mapping = json.load(open('translations/mappings/ui/context_menu_translation_map.json'))
symbols = subprocess.check_output(['nm', '--defined-only', 'build/contextmenu/libcontextmenu.so'], text=True)
names = {line.split()[-1] for line in symbols.splitlines() if line.split()}
missing = [f['v_symbols'][0] for f in mapping['functions'] if 'contextmenu__' + f['v_symbols'][0] not in names]
assert not missing, missing
print(f"Verified all {len(mapping['functions'])} primary mapped symbols in complete native library.")
PY
"$V_COMPILER" "${flags[@]}" -o build/contextmenu/behavior modules/ui/contextmenu/behavior_test.v
build/contextmenu/behavior > build/contextmenu/behavior.log 2>&1
cat build/contextmenu/behavior.log
if grep -Eq 'double .*free|ERROR: AddressSanitizer|runtime error:' build/contextmenu/behavior.log; then
  printf 'contextmenu: runtime ownership diagnostic detected\n' >&2
  exit 1
fi
"$V_COMPILER" "${flags[@]}" -o build/contextmenu/example examples/contextmenu
build/contextmenu/example
V_COMPILER="$V_COMPILER" python3 scripts/check_contextmenu_ownership.py
printf 'contextmenu: complete native library, behavior, example, and ownership gates passed\n'
