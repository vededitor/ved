#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_89_97 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"

# Link every production declaration, including the platform alternatives and
# headless renderer, before publishing an individual completed translation.
modules=("$@")
if [[ ${#modules[@]} -eq 0 ]]; then
  for module in remotessh wgpurenderer; do
    if module_path="$(python3 scripts/repository_layout.py "$module" 2>/dev/null)" && [[ -d "$module_path" ]]; then
      modules+=("$module")
    fi
  done
  if [[ ${#modules[@]} -eq 0 ]]; then
    echo "No rank 89/97 translation is present in this checkout" >&2
    exit 2
  fi
fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    remotessh|wgpurenderer) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -W -gc none -cc gcc -cflags -pipe -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused \
    -shared -o "build/ranks_89_97/lib${module}.so" "$module_path"
done
