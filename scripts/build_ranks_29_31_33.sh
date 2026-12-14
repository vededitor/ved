#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_29_31_33 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Include unused declarations so a small example cannot hide an invalid port.
for module in inlayhints projectcore gitrepository; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_29_31_33/lib${module}.so" "$module_path"
done

"$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
  -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
  -o build/ranks_29_31_33/project_debug examples/project_debug
./build/ranks_29_31_33/project_debug > build/ranks_29_31_33/project_debug.log 2>&1
cat build/ranks_29_31_33/project_debug.log
if grep -Eiq 'double[ -]free|double string\.free|AddressSanitizer|runtime error:' \
    build/ranks_29_31_33/project_debug.log; then
  echo 'The debugger example emitted a runtime diagnostic.' >&2
  exit 1
fi

V_COMPILER="$V_COMPILER" python3 scripts/check_project_paths.py
