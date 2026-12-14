#!/usr/bin/env bash
# Compile every production declaration in the ten-file ownership translation batch.
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/top200_batch build/tmp
export TMPDIR="$PWD/build/tmp"
flags=(-ownership -W -gc none -no-parallel -cc gcc -path "$PWD|@vlib|@vmodules")
modules=(golang linewrapper editreversal typescriptlang textline shellcommandparser defaultcolors acpmention vscodeimport formatprompt)
if (( $# > 0 )); then modules=("$@"); fi
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    case "$module" in
        golang|linewrapper|editreversal|typescriptlang|textline|shellcommandparser|defaultcolors|acpmention|vscodeimport|formatprompt) ;;
        *) printf 'Unknown batch module: %s\n' "$module" >&2; exit 1 ;;
    esac
    "$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o "build/top200_batch/${module}.so" "$module_path"
    printf 'PRODUCTION_PASS %s\n' "$module"
    for test_file in "$module_path"/*_test.v; do
        [[ -f "$test_file" ]] || continue
        test_binary="build/top200_batch/${module}_$(basename "$test_file" .v)"
        "$V_COMPILER" "${flags[@]}" -o "$test_binary" "$test_file"
        test_log="${test_binary}.log"
        if ! "$test_binary" >"$test_log" 2>&1; then
            cat "$test_log" >&2
            printf 'BEHAVIOR_FAIL %s %s\n' "$module" "$(basename "$test_file")" >&2
            exit 1
        fi
        if grep -En 'double .*free\(\) detected|AddressSanitizer|runtime error:' "$test_log"; then
            printf 'RUNTIME_DIAGNOSTIC_FAIL %s %s\n' "$module" "$(basename "$test_file")" >&2
            exit 1
        fi
        cat "$test_log"
        printf 'BEHAVIOR_PASS %s %s\n' "$module" "$(basename "$test_file")"
    done
done
