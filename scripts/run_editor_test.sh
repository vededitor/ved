#!/usr/bin/env bash
set -euo pipefail
log="build/editor-ui/${1##*/}.log"
bash scripts/check_editor_log.sh --capture "$log" \
    python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' "$@"
