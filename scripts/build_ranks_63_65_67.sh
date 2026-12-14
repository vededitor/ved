#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
build_dir=build/integration_63_65_67
mkdir -p "$build_dir" build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Compile every production body, including functions the example does not call.
for module in terminaltool pythonlang vimobject; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" \
    -cflags '-pipe' -no-skip-unused -shared -o "$build_dir/lib${module}.so" "$module_path"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" \
  -cflags '-pipe' -o "$build_dir/example" examples/ranks_63_65_67
runtime_log="$build_dir/example.log"
runtime_status=0
"$build_dir/example" > "$runtime_log" 2>&1 || runtime_status=$?
cat "$runtime_log"
if [ "$runtime_status" -ne 0 ]; then exit "$runtime_status"; fi
if rg -q 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' "$runtime_log"; then
  printf 'ranks 63/65/67: ownership runtime diagnostic detected\n' >&2
  exit 1
fi
