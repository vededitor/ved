#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_39_41_43 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Compile every declaration, including code that the behavior examples do not
# invoke. Optional module arguments permit verification before each main push.
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  modules=(messageeditor worktreepicker hoverlinks)
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    messageeditor|worktreepicker|hoverlinks) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_39_41_43/lib${module}.so" "$module_path"
done
