#!/usr/bin/env bash
set -euo pipefail
seconds=60
if [[ "${1:-}" == --timeout ]]; then
    if [[ $# -lt 3 || ! "$2" =~ ^[1-9][0-9]*$ ]]; then
        printf 'Usage: %s [--timeout SECONDS] COMMAND [ARG ...]\n' "$0" >&2
        exit 2
    fi
    seconds=$2
    shift 2
fi
log="build/editor-ui/${1##*/}.log"
bash scripts/check_editor_log.sh --capture "$log" python3 -c '
import os, signal, subprocess, sys

seconds = int(sys.argv[1])
command = sys.argv[2:]
# Stop the whole test group so helpers cannot hold the log pipe open.
with subprocess.Popen(command, start_new_session=True) as process:
    try:
        result = process.wait(timeout=seconds)
    except (subprocess.TimeoutExpired, KeyboardInterrupt) as error:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        if isinstance(error, KeyboardInterrupt):
            sys.exit(130)
        print(f"{command[0]} timed out after {seconds}s", file=sys.stderr)
        sys.exit(124)
    sys.exit(result)
' "$seconds" "$@"
