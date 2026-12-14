#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/sanitizers build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
# V documents that non-builtin standard-library allocations rely on its GC.
# Check invalid accesses and frees with -gc none; this is not a leak audit.
export ASAN_OPTIONS="${ASAN_OPTIONS:-detect_leaks=0:halt_on_error=1}"
if [ "$#" -eq 0 ]; then
  set -- buffersearch vimmotion openaicompletion
fi
for module in "$@"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
  case "$module" in
    buffersearch) source_file=modules/search/buffersearch/buffer_search_test.v ;;
    vimmotion) source_file=modules/vim/vimmotion/behavior_test.v ;;
    openaicompletion) source_file=modules/llm/providers/openaicompletion/behavior_test.v ;;
    *) printf 'Unknown module: %s\n' "$module" >&2; exit 2 ;;
  esac
  "$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
    -gc none -cc gcc -g \
    -cflags '-fsanitize=address -fno-omit-frame-pointer -fno-pie' \
    -ldflags '-fsanitize=address -no-pie' \
    -path "$PWD|@vlib|@vmodules" \
    -o "build/sanitizers/${module}" "$source_file"
  runtime_log="build/sanitizers/${module}.log"
  runtime_status=0
  "build/sanitizers/${module}" > "$runtime_log" 2>&1 || runtime_status=$?
  cat "$runtime_log"
  if [ "$runtime_status" -ne 0 ]; then
    exit "$runtime_status"
  fi
  # V can guard a duplicate string cleanup and return success. That diagnostic
  # is still a failed ownership check even when ASan sees no invalid access.
  if grep -Eq 'double string.free\(\) detected|ERROR: AddressSanitizer' "$runtime_log"; then
    printf '%s: ownership runtime diagnostic detected\n' "$module" >&2
    exit 1
  fi
  printf '%s: AddressSanitizer passed\n' "$module"
done
