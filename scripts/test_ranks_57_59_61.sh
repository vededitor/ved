#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_57_59_61/tests build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

run_binary() {
  local binary="$1"
  local log="${binary}.log"
  local status=0
  "$binary" > "$log" 2>&1 || status=$?
  cat "$log"
  if [ "$status" -ne 0 ]; then return "$status"; fi
  if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' "$log"; then
    printf 'Native runtime diagnostic: %s\n' "$binary" >&2
    return 1
  fi
  printf '%s: passed\n' "$binary"
}

for module in gpuiapp collabrpc gpuiplatform; do
  module_path="$(python3 scripts/repository_layout.py "$module")"
  for source_file in "$module_path"/*_test.v; do
    [ -f "$source_file" ] || continue
    suite_name="${source_file##*/}"
    suite_name="${suite_name%.v}"
    binary="build/ranks_57_59_61/tests/${module}_${suite_name}"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
      -path "$PWD|@vlib|@vmodules" -o "$binary" "$source_file"
    run_binary "$binary"
  done
done

# The platform frame-signal source has a separate profiler feature branch.
binary=build/ranks_57_59_61/tests/gpuiplatform_profiler
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -d profiler \
  -path "$PWD|@vlib|@vmodules" -o "$binary" modules/gpui/gpuiplatform/platform_regression_test.v
run_binary "$binary"

# Imported modules exercise cleanup metadata across a real module boundary.
for example in gpuiapp gpuiapp_callbacks collabrpc gpuiplatform; do
  binary="build/ranks_57_59_61/tests/${example}_imported"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -o "$binary" "examples/$example"
  run_binary "$binary"
done
