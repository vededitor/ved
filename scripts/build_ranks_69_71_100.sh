#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_69_71_100 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Check and compile every production declaration, including functions not
# referenced by the combined example. All ownership checks remain enabled.
for module in gpuijournal actionlog buffercodegen; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_69_71_100/lib${module}.so" "$module_path"
done

"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_69_71_100/example examples/ranks_69_71_100
./build/ranks_69_71_100/example > build/ranks_69_71_100/example.log 2>&1
cat build/ranks_69_71_100/example.log
python3 - <<'PY'
from pathlib import Path
import re
output = Path('build/ranks_69_71_100/example.log').read_text()
if re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I):
    raise SystemExit('The combined example emitted a runtime diagnostic.')
PY
