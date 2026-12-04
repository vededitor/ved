#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
run_sanitizers=false
case "${1:-}" in
  '') ;;
  --sanitizers) run_sanitizers=true ;;
  *) echo 'Usage: test_ranks_107_109_combined.sh [--sanitizers]' >&2; exit 2 ;;
esac
if [[ $# -gt 1 ]]; then echo 'Expected at most one option' >&2; exit 2; fi
mkdir -p build/ranks_107_109/tmp/combined
export TMPDIR="$PWD/build/ranks_107_109/tmp/combined"
run_checked() {
  local log="$1"
  shift
  "$@" 2>&1 | tee "$log"
  python3 - "$log" <<'PY'
from pathlib import Path
import re
import sys
text = Path(sys.argv[1]).read_text()
if re.search(r'double[^\n]*free|AddressSanitizer|runtime error:', text, re.I):
    raise SystemExit('Memory diagnostic in ' + sys.argv[1])
PY
}
flags=(-ownership -W -gc none -enable-globals -cc gcc -nocache -no-parallel
  -no-skip-unused -path "$PWD|@vlib|@vmodules")
"$V_COMPILER" "${flags[@]}" -cflags -pipe \
  -o build/ranks_107_109/combined examples/ranks_107_109
run_checked build/ranks_107_109/combined_runtime.log build/ranks_107_109/combined
if "$run_sanitizers"; then
  "$V_COMPILER" "${flags[@]}" -g \
    -cflags '-pipe -fsanitize=address,undefined -fno-omit-frame-pointer -g' \
    -ldflags '-fsanitize=address,undefined' \
    -o build/ranks_107_109/combined_sanitized examples/ranks_107_109
  ASAN_OPTIONS=detect_leaks=0:halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1 \
    run_checked build/ranks_107_109/combined_sanitized_runtime.log \
      build/ranks_107_109/combined_sanitized
fi
