#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Native platform services have typed host contracts. Compile every translated
# production declaration, then import all three ports into one real example.
for module in debuggersession editorgit semantictokens; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" \
    -no-skip-unused -shared -o "build/lib${module}.so" "$module_path"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_88_90_92 examples/ranks_88_90_92
runtime_log="build/ranks_88_90_92.log"
runtime_status=0
./build/ranks_88_90_92 > "$runtime_log" 2>&1 || runtime_status=$?
cat "$runtime_log"
if [ "$runtime_status" -ne 0 ]; then exit "$runtime_status"; fi
if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' "$runtime_log"; then
  printf 'ranks 88/90/92: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
