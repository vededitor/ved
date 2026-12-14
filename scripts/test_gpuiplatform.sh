#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/gpuiplatform
for source in modules/gpui/gpuiplatform/*_test.v; do
  name="$(basename "$source" _test.v)"
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -path "$PWD|@vlib|@vmodules" -o "build/gpuiplatform/$name" "$source" \
    > "build/gpuiplatform/${name}_compile.log" 2>&1
  "build/gpuiplatform/$name" > "build/gpuiplatform/${name}.log" 2>&1
  cat "build/gpuiplatform/${name}.log"
  if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' "build/gpuiplatform/${name}.log"; then
    exit 1
  fi
  echo "$name: passed"
done
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -d profiler \
  -path "$PWD|@vlib|@vmodules" -o build/gpuiplatform/regressions_profiler modules/gpui/gpuiplatform/platform_regression_test.v \
  > build/gpuiplatform/regressions_profiler_compile.log 2>&1
build/gpuiplatform/regressions_profiler > build/gpuiplatform/regressions_profiler.log 2>&1
cat build/gpuiplatform/regressions_profiler.log
if rg -q 'double .*free|ERROR: AddressSanitizer|runtime error:' build/gpuiplatform/regressions_profiler.log; then
  exit 1
fi
echo 'platform regression profiler build: passed'
