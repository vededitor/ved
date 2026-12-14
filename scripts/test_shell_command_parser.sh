#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-$PWD/build/toolchain/v/v}"
mkdir -p build/shell_command_parser build/tmp
if [[ -z "${TMPDIR:-}" || ! -d "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
flags=(-ownership -W -gc none -cc gcc -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
"$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o build/shell_command_parser/libshellcommandparser.so modules/tasks/shellcommandparser
"$V_COMPILER" "${flags[@]}" -o build/shell_command_parser/behavior modules/tasks/shellcommandparser/behavior_test.v
build/shell_command_parser/behavior
cp modules/tasks/shellcommandparser/ownership_fixtures/program_move.v.txt build/shell_command_parser/program_move.v
if "$V_COMPILER" "${flags[@]}" -o build/shell_command_parser/program_move build/shell_command_parser/program_move.v >build/shell_command_parser/program_move.log 2>&1; then
    printf 'Ownership rejection fixture unexpectedly compiled: program_move\n' >&2
    exit 1
fi
rg -q 'use of moved value|cannot borrow.*moved' build/shell_command_parser/program_move.log
