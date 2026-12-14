#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_77_87_99/sanitizers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# This suite checks invalid accesses and frees. Native-resource lifetimes are
# asserted by the behavior fixtures; it does not claim a leak-freedom audit.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"

if [ "$#" -eq 0 ]; then
  set -- branchpicker settingsstore agentserverstore
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    branchpicker|settingsstore|agentserverstore) ;;
    *) printf 'Unknown module: %s\n' "$module" >&2; exit 2 ;;
  esac
  binary="build/ranks_77_87_99/sanitizers/${module}"
  "$V_COMPILER" -ownership -gc none -cc gcc -g -enable-globals \
    -nocache -no-parallel -path "$PWD|@vlib|@vmodules" \
    -cflags '-pipe -fsanitize=address -fno-omit-frame-pointer -fno-pie' \
    -ldflags '-fsanitize=address -no-pie' \
    -o "$binary" "$module_path/behavior_test.v"
  runtime_status=0
  timeout 60s "$binary" > "${binary}.log" 2>&1 || runtime_status=$?
  cat "${binary}.log"
  if [ "$runtime_status" -ne 0 ]; then exit "$runtime_status"; fi
  if rg -iq 'double[ -]free|double .*free|AddressSanitizer|runtime error:' "${binary}.log"; then
    printf '%s: memory diagnostic detected\n' "$module" >&2
    exit 1
  fi
  printf '%s: AddressSanitizer behavior suite passed\n' "$module"
done
