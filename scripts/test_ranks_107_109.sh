#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
if [[ $# -ne 0 ]]; then echo 'Usage: test_ranks_107_109.sh' >&2; exit 2; fi
# These focused gates include native execution, ownership boundary checks,
# and each port's documented sanitizer suite. Refresh the compiler first.
for port in sandbox rust_language gpui_gestures; do
  mkdir -p "build/ranks_107_109/tmp/$port"
  export TMPDIR="$PWD/build/ranks_107_109/tmp/$port"
  bash "scripts/validate_${port}.sh"
  case "$port" in
    sandbox)
      python3 scripts/check_sandbox_ownership.py
      bash scripts/sanitize_sandbox.sh
      ;;
    rust_language) bash scripts/sanitize_rust_language.sh ;;
  esac
done
bash scripts/test_ranks_107_109_combined.sh --sanitizers
