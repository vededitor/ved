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
import os, select, signal, subprocess, sys, time

seconds = int(sys.argv[1])
command = sys.argv[2:]
# Wait for both output EOF and process exit under one deadline. A helper
# can inherit the pipe and keep writing after the main command exits.
with subprocess.Popen(command, start_new_session=True, stdout=subprocess.PIPE,
                      stderr=subprocess.STDOUT) as process:
    deadline = time.monotonic() + seconds
    try:
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([process.stdout], [], [], remaining)[0]:
                raise subprocess.TimeoutExpired(command, seconds)
            chunk = process.stdout.read1(65536)
            if not chunk:
                break
            sys.stdout.buffer.write(chunk)
            sys.stdout.buffer.flush()
        result = process.wait(timeout=max(0, deadline - time.monotonic()))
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
