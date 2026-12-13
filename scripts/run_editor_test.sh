#!/usr/bin/env bash
# V reports duplicate frees on stdout even when the test exits successfully.
set -euo pipefail
log="build/editor-ui/${1##*/}.log"
python3 -c 'import subprocess, sys; sys.exit(subprocess.call(sys.argv[1:], timeout=60))' "$@" 2>&1 | tee "$log"
if grep -Eq 'double .*free\(\) detected' "$log"; then
    printf 'V reported a duplicate free in %s\n' "$1" >&2
    exit 1
fi
