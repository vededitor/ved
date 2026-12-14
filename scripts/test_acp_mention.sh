#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-$PWD/build/toolchain/v/v}"
mkdir -p build/acp_mention build/tmp
if [[ -z "${TMPDIR:-}" || ! -d "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
flags=(-ownership -W -gc none -cc gcc -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/acp_mention/libacpmention.so modules/agent/acp/acpmention
"$V_COMPILER" "${flags[@]}" -o build/acp_mention/behavior modules/agent/acp/acpmention/behavior_test.v
build/acp_mention/behavior
for fixture in mention_move path_escape; do
    cp "modules/agent/acp/acpmention/ownership_fixtures/$fixture.v.txt" "build/acp_mention/$fixture.v"
    if "$V_COMPILER" "${flags[@]}" -o "build/acp_mention/$fixture" "build/acp_mention/$fixture.v" >"build/acp_mention/$fixture.log" 2>&1; then
        printf 'Ownership rejection fixture unexpectedly compiled: %s\n' "$fixture" >&2
        exit 1
    fi
    if [[ "$fixture" == mention_move ]]; then
        rg -q 'use of moved value|cannot borrow.*moved' "build/acp_mention/$fixture.log"
    else
        rg -q 'cannot return a reference to local storage|cannot return.*local' "build/acp_mention/$fixture.log"
    fi
done
if [[ "${1:-}" == --asan ]]; then
    "$V_COMPILER" "${flags[@]}" -g -cflags '-fsanitize=address -fno-omit-frame-pointer' \
        -ldflags '-fsanitize=address' -o build/acp_mention/behavior_asan modules/agent/acp/acpmention/behavior_test.v
    ASAN_OPTIONS=detect_leaks=0 build/acp_mention/behavior_asan
fi
