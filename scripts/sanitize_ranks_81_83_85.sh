#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_81_83_85/sanitizers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Check invalid accesses and frees. Resource-release counters in the behavior
# tests check native lifetimes; this command does not claim leak freedom for V's
# standard-library allocations under -gc none.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"

if [[ $# -eq 0 ]]; then
  set -- completionprovider geometry visualtestrunner
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    completionprovider|geometry|visualtestrunner) ;;
    *) echo "Unknown module: $module" >&2; exit 2 ;;
  esac
  count=0
  for source in "$module_path"/*_test.v; do
    [[ -f "$source" ]] || continue
    count=$((count + 1))
    name="$(basename "$source" .v)"
    binary="build/ranks_81_83_85/sanitizers/${module}_${name}"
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
