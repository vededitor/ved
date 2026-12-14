#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
V_FORMATTER="${V_FORMATTER:-v}"
mkdir -p build/wayland_client build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_FORMATTER" fmt -verify waylandclient examples/waylandclient
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/wayland_client/libwaylandclient.so modules/platform/linux/wayland/waylandclient
python3 - <<'PY'
import json,subprocess
mapping=json.load(open('translations/mappings/platform/wayland_client_translation_map.json'))
names={s.split()[-1] for s in subprocess.check_output(['nm','-a','--defined-only','build/wayland_client/libwaylandclient.so'],text=True).splitlines() if s.split()}
expected={s for group in ['functions','macros','closures'] for item in mapping[group] for s in item['v_symbols']}
missing=sorted(s for s in expected if 'waylandclient__'+s.replace('.','__') not in names)
assert not missing,missing
print(f'Verified {len(expected)} mapped function/macro/closure symbols in complete native library.')
PY
"$V_COMPILER" "${flags[@]}" -o build/wayland_client/behavior_test modules/platform/linux/wayland/waylandclient/behavior_test.v
build/wayland_client/behavior_test > build/wayland_client/behavior_run.log 2>&1
cat build/wayland_client/behavior_run.log
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/wayland_client/behavior_run.log; then
  printf 'waylandclient: runtime ownership diagnostic detected\n' >&2
  exit 1
fi
"$V_COMPILER" "${flags[@]}" -o build/wayland_client/example examples/waylandclient
build/wayland_client/example
V_COMPILER="$V_COMPILER" bash scripts/check_wayland_client_ownership.sh
printf 'waylandclient: complete native library, behavior tests, example, and ownership gates passed\n'
