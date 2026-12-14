#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_77_87_99 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

build_example=0
if [ "$#" -eq 0 ]; then
  set -- branchpicker settingsstore agentserverstore
  build_example=1
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    branchpicker|settingsstore|agentserverstore) ;;
    *) printf 'Unknown module: %s\n' "$module" >&2; exit 2 ;;
  esac
  # Keep every production declaration in the build, including native boundary
  # adapters and functions not reached by the behavior fixture.
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_77_87_99/lib${module}.so" "$module_path"
  printf '%s: all production declarations compiled with ownership checking\n' "$module"
done

if [ "$build_example" -eq 1 ]; then
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
    -o build/ranks_77_87_99/example examples/ranks_77_87_99
  ./build/ranks_77_87_99/example
fi
