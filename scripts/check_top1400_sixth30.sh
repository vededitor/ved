#!/usr/bin/env bash
# Isolated ownership checks for 30 draft top1400 source ports (29 modules). No behavior suite is claimed yet.
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$compiler" ]]; then
    echo "Build the latest upstream V compiler: bash scripts/update_v.sh" >&2
    exit 1
fi
out=build/top1400_sixth30
mkdir -p "$out" build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d build/ui-modules/ui/.git ]]; then
    bash scripts/install_ui.sh
fi
{
    "$compiler" -version
    if [[ -d build/toolchain/v/.git ]]; then git -C build/toolchain/v rev-parse HEAD; fi
    git -C build/ui-modules/ui rev-parse HEAD
} > "$out/toolchain.txt"
cat "$out/toolchain.txt"
modules=(
    disambiguatedetails
    giteeprovider
    vimmodeindicator
    languagequeryfiles
    gitstashdata
    predictiontokenize
    opencodecatalog
    vimchangelist
    appleopentype
    vimtogglecomments
    vscodedebugformat
    uidynamicspacing
    uibanner
    titlebaronboarding
    bottomlistexample
    hangreportlogging
    viewcompositionexample
    systemnotificationexample
    workflowchecks
    settingsaudioio
    refinementcascade
    apachelicensecheck
    migrator
    acpcompaction
    contextserverprotocol
    worktreeignore
    settingsmacros
    projectsharednotification
    viewinputexample
)
test_modules=()
flags=(-ownership -enable-globals -nocache -no-parallel -d ui_custom_rendering -path "$PWD|$PWD/build/ui-modules|@vlib")
failures=0
printf 'module\tstatus\n' > "$out/results.tsv"
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    echo "Checking $module with -ownership"
    if "$compiler" "${flags[@]}" -check -shared "$module_path" > "$out/$module.log" 2>&1; then
        printf '%s\tpass\n' "$module" >> "$out/results.tsv"
    else
        printf '%s\tfail\n' "$module" >> "$out/results.tsv"
        cat "$out/$module.log"
        failures=$((failures + 1))
    fi
done
printf 'module\tstatus\n' > "$out/tests.tsv"
for module in "${test_modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    echo "Running $module behavior tests with -ownership"
    if "$compiler" "${flags[@]}" -gc none "$module_path/behavior_test.v" > "$out/$module-tests.log" 2>&1; then
        printf '%s\tpass\n' "$module" >> "$out/tests.tsv"
    else
        printf '%s\tfail\n' "$module" >> "$out/tests.tsv"
        cat "$out/$module-tests.log"
        failures=$((failures + 1))
    fi
done
cat "$out/results.tsv" "$out/tests.tsv"
printf '%d failed gates\n' "$failures"
(( failures == 0 ))
