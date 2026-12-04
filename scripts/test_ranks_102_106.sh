#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
run_sanitizers=false
case "${1:-}" in
  '') ;;
  --sanitizers) run_sanitizers=true ;;
  *) echo 'Usage: test_ranks_102_106.sh [--sanitizers]' >&2; exit 2 ;;
esac
if [[ $# -gt 1 ]]; then echo 'Expected at most one option' >&2; exit 2; fi
for port in inlay_map file_finder keymap_file elicitation editor_edit_prediction; do
  # Keep compiler header caches separate from concurrent translation sessions.
  mkdir -p "build/ranks_102_106/tmp/$port"
  export TMPDIR="$PWD/build/ranks_102_106/tmp/$port"
  bash "scripts/test_${port}.sh"
  if [[ "$port" == inlay_map ]]; then python3 scripts/check_inlay_map_ownership.py; fi
  if "$run_sanitizers"; then bash "scripts/sanitize_${port}.sh"; fi
done
mkdir -p build/ranks_102_106/tmp/combined
export TMPDIR="$PWD/build/ranks_102_106/tmp/combined"
bash scripts/test_ranks_102_106_combined.sh
