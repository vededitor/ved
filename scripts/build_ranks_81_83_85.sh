#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_81_83_85 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Check and link every production declaration, including unused branches.
# Named modules allow each completed translation to be verified before its push.
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  modules=(completionprovider geometry visualtestrunner)
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    completionprovider|geometry|visualtestrunner) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_81_83_85/lib${module}.so" "$module_path"
done

if [[ $# -eq 0 ]]; then
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -o build/ranks_81_83_85/example examples/ranks_81_83_85
  build/ranks_81_83_85/example
fi
