#!/usr/bin/env bash
# V and recoverable sanitizer diagnostics can accompany a successful exit.
set -euo pipefail

check_editor_logs() {
    if LC_ALL=C grep -anHE \
        -e 'double .*free\(\) detected' \
        -e '(ERROR|SUMMARY): (Address|UndefinedBehavior|Leak)Sanitizer:' \
        -e '(Address|UndefinedBehavior)Sanitizer:DEADLYSIGNAL' \
        -e ':[0-9]+: runtime error:' -- "$@" >&2; then
        printf 'Duplicate free or sanitizer diagnostic in editor tests.\n' >&2
        return 1
    else
        # Only grep's "no matches" status means the logs are clean.
        status=$?
        if [[ "$status" != 1 ]]; then return "$status"; fi
    fi
}

if [[ "${1:-}" != --capture ]]; then
    check_editor_logs "$@"
    exit
fi

# Check this run's private log before atomically publishing it. Another
# invocation of the same executable may finish while this one is running.
destination=$2
shift 2
capture=$(mktemp "$destination.XXXXXX")
trap 'if [[ -f "$capture" ]]; then unlink "$capture"; fi' EXIT
result=0
"$@" 2>&1 | tee "$capture" || result=$?
if [[ "$result" == 0 ]]; then
    check_editor_logs "$capture" || result=$?
fi
mv "$capture" "$destination"
exit "$result"
