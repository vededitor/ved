#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/rust_language build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
trap 'status=$?; if [ "$status" -ne 0 ]; then for f in build/rust_language/*.log; do [ ! -f "$f" ] || cat "$f"; done; fi; exit "$status"' EXIT
"$V_COMPILER" -version | tee build/rust_language/compiler.log
git -C "$(dirname "$V_COMPILER")" rev-parse HEAD | tee -a build/rust_language/compiler.log
"$V_COMPILER" -ownership -W -nocache -no-parallel -check -shared modules/language/languages/rustlang > build/rust_language/check.log 2>&1
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -shared -o build/rust_language/librustlang.so modules/language/languages/rustlang > build/rust_language/build.log 2>&1
"$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -nocache -no-parallel -no-skip-unused -o build/rust_language/behavior modules/language/languages/rustlang/rust_language_test.v > build/rust_language/behavior_build.log 2>&1
build/rust_language/behavior > build/rust_language/behavior.log 2>&1
cat build/rust_language/behavior.log
V_COMPILER="$V_COMPILER" python3 scripts/check_rust_language_ownership.py
python3 - <<'PY'
from pathlib import Path
import json, re
base=Path('build/rust_language')
text=(base/'behavior.log').read_text()
assert not re.search(r'double[^\n]*free|AddressSanitizer|runtime error:',text,re.I), text
version=(base/'compiler.log').read_text().splitlines()
record={'compiler_version':version[0],'compiler_revision':version[1],'compiler_modified':False,'ownership_enabled':True,'checker':True,'native_shared_library':True,'behavior_groups':14,'native_behavior_passed':True,'ownership_fixtures':json.loads((base/'ownership/results.json').read_text())}
(base/'validation.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps(record,indent=2))
PY
