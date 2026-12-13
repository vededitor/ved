#!/usr/bin/env bash
# V and recoverable sanitizer diagnostics can accompany a successful exit.
set -euo pipefail
if LC_ALL=C grep -anHE \
    -e 'double .*free\(\) detected' \
    -e '(ERROR|SUMMARY): (Address|UndefinedBehavior|Leak)Sanitizer:' \
    -e '(Address|UndefinedBehavior)Sanitizer:DEADLYSIGNAL' \
    -e ':[0-9]+: runtime error:' -- "$@" >&2; then
    printf 'Duplicate free or sanitizer diagnostic in editor tests.\n' >&2
    exit 1
else
    # Only grep's "no matches" status means the logs are clean.
    status=$?
    if [[ "$status" != 1 ]]; then exit "$status"; fi
fi
