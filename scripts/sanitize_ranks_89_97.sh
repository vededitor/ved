#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_89_97/sanitizers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Native release counters check resource ownership. AddressSanitizer checks
# invalid memory access and frees; leak freedom of V's standard library with
# -gc none is outside this check's scope.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"

if [[ $# -eq 0 ]]; then
  modules=()
  for module in remotessh wgpurenderer; do
    if module_path="$(python3 scripts/repository_layout.py "$module" 2>/dev/null)" && [[ -d "$module_path" ]]; then
      modules+=("$module")
    fi
  done
  if [[ ${#modules[@]} -eq 0 ]]; then
    echo "No rank 89/97 translation is present in this checkout" >&2
    exit 2
  fi
  set -- "${modules[@]}"
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    remotessh|wgpurenderer) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  count=0
  for source in "$module_path"/*_test.v; do
    [[ -f "$source" ]] || continue
    count=$((count + 1))
    name="$(basename "$source" .v)"
    binary="build/ranks_89_97/sanitizers/${module}_${name}"
    "$V_COMPILER" -ownership -gc none -cc gcc -g -enable-globals \
      -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
      -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer -fno-pie' \
      -ldflags '-fsanitize=address -no-pie' -o "$binary" "$source"
    status=0
    timeout 60s "$binary" > "${binary}.log" 2>&1 || status=$?
    cat "${binary}.log"
    if [[ $status -ne 0 ]]; then exit "$status"; fi
    if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' "${binary}.log"; then
      echo "$source: memory diagnostic detected" >&2
      exit 1
    fi
    echo "$source: AddressSanitizer passed"
  done
  if [[ $count -eq 0 ]]; then
    echo "$module: no behavior test files found" >&2
    exit 1
  fi
done
