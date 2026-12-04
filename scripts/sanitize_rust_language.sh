#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/rust_language build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
trap 'status=$?; if [ "$status" -ne 0 ]; then for f in build/rust_language/*san*.log; do [ ! -f "$f" ] || cat "$f"; done; fi; exit "$status"' EXIT
flags=(-ownership -gc none -cc gcc -nocache -no-parallel -no-skip-unused -g
  -cflags '-fsanitize=address,undefined -fno-omit-frame-pointer -g'
  -ldflags '-fsanitize=address,undefined')
"$V_COMPILER" "${flags[@]}" -o build/rust_language/behavior_asan rustlang/rust_language_test.v > build/rust_language/sanitizer_build.log 2>&1
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
  build/rust_language/behavior_asan > build/rust_language/sanitizer_behavior.log 2>&1
cp rustlang/ownership_fixtures/positive.v.txt build/rust_language/positive_asan.v
"$V_COMPILER" "${flags[@]}" -o build/rust_language/positive_asan build/rust_language/positive_asan.v > build/rust_language/sanitizer_positive_build.log 2>&1
ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
  build/rust_language/positive_asan > build/rust_language/sanitizer_positive.log 2>&1
python3 - <<'PY'
import json
from pathlib import Path
record={'address_sanitizer':True,'undefined_behavior_sanitizer':True,'gc':'none','leak_detection':False,'behavior_groups':14,'retained_ownership_fixture':True,'passed':True}
Path('build/rust_language/sanitizer_validation.json').write_text(json.dumps(record,indent=2)+'\n')
print(json.dumps(record,indent=2))
PY
