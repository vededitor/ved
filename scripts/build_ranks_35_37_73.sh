#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_35_37_73 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Include unused declarations so every translated branch is checked and linked.
# Optional module arguments support validation before each incremental main push.
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  modules=(terminalcore gpuidiv textbuffer)
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    terminalcore|gpuidiv|textbuffer) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_35_37_73/lib${module}.so" "$module_path"
done
