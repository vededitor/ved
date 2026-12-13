#!/usr/bin/env bash
# V reports duplicate frees on stdout even when the process exits successfully.
set -euo pipefail
if grep -nHE 'double .*free\(\) detected' "$@" >&2; then
    printf 'V reported a duplicate free in the editor tests.\n' >&2
    exit 1
else
    # Only grep's "no matches" status means the logs are clean.
    status=$?
    if [[ "$status" != 1 ]]; then exit "$status"; fi
fi
