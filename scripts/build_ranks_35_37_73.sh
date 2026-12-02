#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_35_37_73 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -gc none -cc gcc -cflags -pipe -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
modules=(zedterminal gpuidiv textcore)
if [ "$#" -gt 0 ]; then
  case "$1" in zedterminal|gpuidiv|textcore) modules=("$1");; *) echo "Unknown module: $1" >&2; exit 2;; esac
fi
for module in "${modules[@]}"; do
  echo "Compiling every declaration in $module with V ownership"
  "$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o "build/ranks_35_37_73/lib${module}.so" "$module" 2>&1 | tee "build/ranks_35_37_73/${module}_compile.log"
  for source in "$module"/*_test.v; do
    [ -f "$source" ] || continue
    binary="build/ranks_35_37_73/${module}_$(basename "$source" .v)"
    "$V_COMPILER" "${flags[@]}" -o "$binary" "$source" 2>&1 | tee "${binary}_build.log"
    "$binary" 2>&1 | tee "$binary.log"
    if grep -Eiq 'double[ -]free|double string[.]free|AddressSanitizer|runtime error:' "$binary.log"; then
      echo "Runtime ownership diagnostic in $source" >&2
      exit 1
    fi
  done
done
