#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_75_78_79 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Include unused declarations so every translated branch is checked and linked.
# Optional module arguments support validation before each incremental main push.
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  modules=(editoritems recentprojects editorinput)
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    editoritems|recentprojects|editorinput) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_75_78_79/lib${module}.so" "$module_path"
done

if [[ $# -eq 0 ]]; then
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -o build/ranks_75_78_79/example examples/ranks_75_78_79
  build/ranks_75_78_79/example
fi
