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
expect_status 7 bash scripts/run_editor_test.sh bash -c 'exit 7'
expect_status 1 bash scripts/run_editor_test.sh bash -c 'echo "double string.free() detected"'
expect_status 1 bash scripts/run_editor_test.sh bash -c 'echo "example.c:4:2: runtime error: signed integer overflow" >&2'
for message in 'ERROR: AddressSanitizer: heap-use-after-free' 'AddressSanitizer:DEADLYSIGNAL' 'SUMMARY: UndefinedBehaviorSanitizer: undefined-behavior'; do
    printf 'output\0bytes\n%s\n' "$message" >bad.log
    expect_status 1 bash scripts/check_editor_log.sh clean.log bad.log
    grep -Fq 'bad.log:2:' result.log
done
printf 'Editor log checks passed\n'
