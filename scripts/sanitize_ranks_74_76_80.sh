#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/sanitizers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# Standard-library allocation internals retain V's documented GC policy.
# Check invalid accesses and frees; final native release has separate probes.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
if [ "$#" -eq 0 ]; then
  set -- terminalpanel randomizedelementtree remoteservers
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    terminalpanel|randomizedelementtree|remoteservers) ;;
    *) printf 'Unknown module: %s\n' "$module" >&2; exit 2 ;;
  esac
  found_suite=false
  for source_file in "$module_path"/*_test.v; do
    [ -f "$source_file" ] || continue
    found_suite=true
    suite_name="${source_file##*/}"
    suite_name="${suite_name%.v}"
    binary="build/sanitizers/${module}_${suite_name}"
    "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
      -gc none -cc gcc -g \
      -cflags '-fsanitize=address -fno-omit-frame-pointer -fno-pie' \
      -ldflags '-fsanitize=address -no-pie' \
      -path "$PWD|@vlib|@vmodules" -o "$binary" "$source_file"
    runtime_log="${binary}.log"
    runtime_status=0
    "$binary" > "$runtime_log" 2>&1 || runtime_status=$?
    cat "$runtime_log"
    if [ "$runtime_status" -ne 0 ]; then exit "$runtime_status"; fi
    if grep -Eq 'double .*free|ERROR: AddressSanitizer|AddressSanitizer:DEADLYSIGNAL|runtime error:' "$runtime_log"; then
      printf '%s: ownership runtime diagnostic detected\n' "$module" >&2
      exit 1
    fi
    printf '%s/%s: AddressSanitizer passed\n' "$module" "$suite_name"
  done
  if [ "$found_suite" != true ]; then
    printf '%s: no focused regression suite found\n' "$module" >&2
    exit 2
  fi
done
