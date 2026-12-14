#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_102_106 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  for module in inlaymap filefinder keymapfile elicitation editoreditprediction; do
    if module_path="$(python3 scripts/repository_layout.py "$module" 2>/dev/null)" && [[ -d "$module_path" ]]; then
      modules+=("$module")
    fi
  done
fi
if [[ ${#modules[@]} -eq 0 ]]; then echo 'No rank 102–106 module is present' >&2; exit 2; fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in inlaymap|filefinder|keymapfile|elicitation|editoreditprediction) ;; *) echo "Unknown module: $module" >&2; exit 2 ;; esac
  "$V_COMPILER" -ownership -W -gc none -enable-globals -cc gcc -cflags -pipe \
    -nocache -no-parallel -no-skip-unused -path "$PWD|@vlib|@vmodules" \
    -shared -o "build/ranks_102_106/lib${module}.so" "$module_path"
done
