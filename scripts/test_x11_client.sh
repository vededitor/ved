#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
V_FORMATTER="${V_FORMATTER:-v}"
mkdir -p build/x11_client build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_FORMATTER" fmt -verify x11client examples/x11client
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/x11_client/libx11client.so modules/platform/linux/x11/x11client
python3 - <<'PYCODE'
import json,subprocess
mapping=json.load(open('translations/mappings/platform/x11_client_translation_map.json'))
names={line.split()[-1] for line in subprocess.check_output(['nm','-a','--defined-only','build/x11_client/libx11client.so'],text=True).splitlines() if line.split()}
expected={symbol for group in ['functions','macros','closures','derives'] for row in mapping[group] for symbol in row['v_symbols']}
expected.update(mapping['support_symbols'])
missing=sorted(s for s in expected if 'x11client__'+s.replace('.','__') not in names)
assert not missing,missing
record={'mapped_symbols':len(expected),'missing':missing,'flags':['-ownership','-enable-globals','-nocache','-no-parallel','-no-skip-unused','-shared']}
open('build/x11_client/native_symbols.json','w').write(json.dumps(record,indent=2)+'\n')
print(f'Complete native library: {len(expected)} mapped production/support symbols present.')
PYCODE
"$V_COMPILER" "${flags[@]}" -o build/x11_client/behavior_test modules/platform/linux/x11/x11client/behavior_test.v
build/x11_client/behavior_test > build/x11_client/behavior_run.log 2>&1
cat build/x11_client/behavior_run.log
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' build/x11_client/behavior_run.log; then
  printf 'x11client: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
"$V_COMPILER" "${flags[@]}" -o build/x11_client/example examples/x11client
build/x11_client/example
V_COMPILER="$V_COMPILER" bash scripts/check_x11_client_ownership.sh
printf 'x11client: complete native build, behavior, lifetime, example and ownership gates passed\n'
