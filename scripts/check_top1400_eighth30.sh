#!/usr/bin/env bash
# Record actual ownership checks and behavior test results; no failures suppressed.
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
out="$PWD/build/top1400_eighth30"
mkdir -p "$out" "${TMPDIR:-$PWD/build/tmp}"
if [[ ! -x "$compiler" ]]; then
    echo "Build the latest upstream V compiler using scripts/update_v.sh" >&2
    exit 1
fi
if [[ ! -d build/ui-modules/ui ]]; then
    bash scripts/install_ui.sh
fi
{
    "$compiler" -version
    git -C build/toolchain/v rev-parse HEAD
    git -C build/ui-modules/ui rev-parse HEAD
} | tee "$out/toolchain.txt"
flags=(-ownership -enable-globals -nocache -no-parallel -d ui_custom_rendering -path "$PWD|$PWD/build/ui-modules|@vlib")
modules=(
    modules/gpui/windowpositioningexample
    modules/gpui/anchorexample
    modules/gpui/svganimationexample
    modules/editor/matchingbrackethighlight
    modules/workspace/toastlayer
    modules/project/disconnectedoverlay
    modules/search/searchactionsregistrar
    modules/agent/agentnotification
    modules/ui/markdownexample
    modules/language/languages/csslsp
    modules/project/devcontainersuggest
    modules/ui/uitab
    modules/language/languages/tailwindlsp
    modules/ui/uiprompt
    modules/platform/web/canvastext
    modules/gpui/popoverexample
    modules/editor/editordocumentlinks
    modules/ui/diagnostictoolbar
    modules/language/languages/yamllsp
    modules/application/basekeymappicker
    modules/git/gitcloneui
    tooling/featureflagsmacros
    modules/settings/iconthemepicker
    modules/settings/fontpicker
    modules/ui/uiindicator
    modules/settings/themepicker
    modules/application/apikeysonboarding
    modules/ui/configuredapicard
    modules/agent/edit_prediction/predictiononboardingmodal
    modules/settings/enumvariantdropdown
    modules/settings/settingsnamepicker
)
tests=(
    modules/gpui/windowpositioningexample/behavior_test.v
    modules/gpui/anchorexample/behavior_test.v
    modules/gpui/svganimationexample/behavior_test.v
    modules/platform/web/canvastext/behavior_test.v
    tooling/featureflagsmacros/behavior_test.v
    modules/git/gitcloneui/behavior_test.v
    modules/settings/enumvariantdropdown/behavior_test.v
)
printf 'kind\tpath\tstatus\n' > "$out/results.tsv"
failed=0
for module in "${modules[@]}"; do
    log="$out/${module//\//_}.log"
    if "$compiler" "${flags[@]}" -check -shared "$module" > "$log" 2>&1; then
        printf 'check\t%s\tpass\n' "$module" | tee -a "$out/results.tsv"
    else
        printf 'check\t%s\tfail\n' "$module" | tee -a "$out/results.tsv"
        cat "$log"
        failed=1
    fi
done
for test in "${tests[@]}"; do
    log="$out/${test//\//_}.log"
    if "$compiler" "${flags[@]}" -gc none "$test" > "$log" 2>&1; then
        printf 'test\t%s\tpass\n' "$test" | tee -a "$out/results.tsv"
    else
        printf 'test\t%s\tfail\n' "$test" | tee -a "$out/results.tsv"
        cat "$log"
        failed=1
    fi
done
exit "$failed"
