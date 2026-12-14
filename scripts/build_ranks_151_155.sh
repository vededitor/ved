#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/ranks_151_155 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
flags=(-ownership -W -gc none -enable-globals -cc gcc -nocache -no-parallel -path "$PWD|@vlib|@vmodules")
cat > build/ranks_151_155/ownership_probe.v <<'V'
fn main() {
    $if !ownership ? { $compile_error('ownership mode is required') }
    original := 'ownership enabled'.to_owned()
    independent := original.clone()
    assert original == independent
}
V
"$V_COMPILER" "${flags[@]}" -o build/ranks_151_155/ownership_probe build/ranks_151_155/ownership_probe.v
build/ranks_151_155/ownership_probe
status=0
if [[ -f scripts/audit_ranks_151_155.py ]]; then
    python3 scripts/audit_ranks_151_155.py || status=1
fi
for module in codelens projectdiff markdownparser macosseatbelt vimvisual; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    # This permits incremental commits while the five source ports are prepared.
    [[ -d "$module_path" ]] || continue
    module_status=0
    if "$V_COMPILER" "${flags[@]}" -no-skip-unused -shared -o "build/ranks_151_155/lib${module}.so" "$module_path"; then
        printf 'PORT_PRODUCTION_PASS %s\n' "$module"
        for test_file in "$module_path"/*_test.v; do
            [[ -f "$test_file" ]] || continue
            test_name="$(basename "$test_file" .v)"
            test_binary="build/ranks_151_155/${module}_${test_name}"
            # Compile test executables directly, keeping ownership checks on
            # program code without bootstrapping upstream vtest in that mode.
            if "$V_COMPILER" "${flags[@]}" -o "$test_binary" "$test_file"; then
                if "$test_binary"; then
                    printf 'PORT_TEST_PASS %s %s\n' "$module" "$test_name"
                else
                    module_status=1
                fi
            else
                module_status=1
            fi
        done
    else
        module_status=1
    fi
    if [[ "$module_status" == 0 ]]; then
        printf 'PORT_MODULE_PASS %s\n' "$module"
    else
        printf 'PORT_MODULE_FAIL %s\n' "$module"
        status=1
    fi
done
if [[ -d macosseatbelt && -f scripts/compare_macos_seatbelt_reference.py ]]; then
    python3 scripts/compare_macos_seatbelt_reference.py || status=1
fi
if [[ -f scripts/check_ranks_151_155_ownership.py ]]; then
    python3 scripts/check_ranks_151_155_ownership.py || status=1
fi
if [[ -f examples/ranks_151_155/main.v ]]; then
    "$V_COMPILER" "${flags[@]}" -o build/ranks_151_155/example examples/ranks_151_155 || status=1
    if [[ -x build/ranks_151_155/example ]]; then build/ranks_151_155/example || status=1; fi
fi
exit "$status"
