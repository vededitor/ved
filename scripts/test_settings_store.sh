#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/settings_store build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/settings_store/libsettingsstore.so settingsstore
"$V_COMPILER" -ownership -gc none -cc gcc -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -o build/settings_store/behavior_test \
  modules/settings/settingsstore/behavior_test.v
./build/settings_store/behavior_test > build/settings_store/behavior.log 2>&1
cat build/settings_store/behavior.log
python3 - <<'PY'
from pathlib import Path
import re
text = Path('build/settings_store/behavior.log').read_text()
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', text, re.I), text
print('settingsstore: all declarations compiled and behavior checks passed with V -ownership')
PY
