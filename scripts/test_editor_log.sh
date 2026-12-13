#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tmp
work="$(mktemp -d "$PWD/build/tmp/editor-log.XXXXXX")"
trap 'rm -rf "$work"' EXIT
ln -s "$PWD/scripts" "$work/scripts"
cd "$work"
mkdir -p build/editor-ui

expect_status() {
    local expected=$1 actual=0
    shift
    "$@" >result.log 2>&1 || actual=$?
    if [[ "$actual" -ne "$expected" ]]; then
        cat result.log >&2
        printf 'Expected exit %s, got %s for %s\n' "$expected" "$actual" "$*" >&2
        exit 1
    fi
}

printf 'AddressSanitizer initialized\n' >clean.log
expect_status 0 bash scripts/check_editor_log.sh clean.log
expect_status 2 bash scripts/check_editor_log.sh clean.log missing.log
expect_status 0 bash scripts/run_editor_test.sh bash -c 'echo ok'
expect_status 7 bash scripts/run_editor_test.sh bash -c 'echo "double string.free() detected"; exit 7'
expect_status 1 bash scripts/run_editor_test.sh bash -c 'echo "double string.free() detected"'
expect_status 1 bash scripts/run_editor_test.sh bash -c 'echo "example.c:4:2: runtime error: signed integer overflow" >&2'
expect_status 2 bash scripts/run_editor_test.sh --timeout 0 true
expect_status 2 bash scripts/run_editor_test.sh --timeout invalid true
expect_status 7 bash scripts/run_editor_test.sh --timeout 5 bash -c 'exit 7'
# The helper holds the log pipe whether the parent waits or exits first.
for mode in wait exit; do
    expect_status 124 bash scripts/run_editor_test.sh --timeout 1 bash -c '
        echo started
        (sleep 3; echo survived) &
        if [[ "$1" == wait ]]; then wait; fi
    ' bash "$mode"
    grep -Fxq started build/editor-ui/bash.log
    grep -Fq 'bash timed out after 1s' build/editor-ui/bash.log
    if grep -Fq survived build/editor-ui/bash.log; then exit 1; fi
done
# Early EOF must not hide a running process or its exit status.
expect_status 7 bash scripts/run_editor_test.sh bash -c 'exec >&- 2>&-; exit 7'
expect_status 124 bash scripts/run_editor_test.sh --timeout 1 bash -c 'exec >&- 2>&-; sleep 3'
# A short-lived helper can still report a diagnostic after its parent exits.
expect_status 1 bash scripts/run_editor_test.sh bash -c '
    (sleep 0.1; echo "double string.free() detected" >&2) &
    exit 0
'
# Start a second command with the same name after the first warning reaches
# tee. The clean inner run must not erase the outer run's diagnostic.
expect_status 1 bash scripts/run_editor_test.sh bash -c '
    echo "double string.free() detected"
    for attempt in {1..100}; do
        if grep -Fq "double string.free()" result.log; then
            bash scripts/run_editor_test.sh bash -c "echo clean" >inner.log 2>&1 || exit 8
            exit 0
        fi
        sleep 0.02
    done
    exit 9
'
grep -Fxq clean inner.log
grep -Fxq 'double string.free() detected' build/editor-ui/bash.log
for message in 'ERROR: AddressSanitizer: heap-use-after-free' 'AddressSanitizer:DEADLYSIGNAL' 'SUMMARY: UndefinedBehaviorSanitizer: undefined-behavior'; do
    printf 'output\0bytes\n%s\n' "$message" >bad.log
    expect_status 1 bash scripts/check_editor_log.sh clean.log bad.log
    grep -Fq 'bad.log:2:' result.log
done
printf 'Editor log checks passed\n'
