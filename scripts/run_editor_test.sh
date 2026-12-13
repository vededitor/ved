#!/usr/bin/env bash
set -euo pipefail
log="build/editor-ui/${1##*/}.log"
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' "$@" 2>&1 | tee "$log"
bash scripts/check_editor_log.sh "$log"
