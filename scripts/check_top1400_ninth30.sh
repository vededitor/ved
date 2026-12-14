#!/usr/bin/env bash
# Record actual ownership checks and behavior test results; no failures suppressed.
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
out="$PWD/build/top1400_ninth30"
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
    modules/agent/createthreadtool
    modules/editor/activeindentguides
    modules/agent/agentoutline
    modules/ui/tabularrendertable
    tooling/deriveaction
    modules/agent/symbollocator
    modules/application/githubreleaseapi
    modules/agent/contextserverconfiguration
    modules/ui/inspectorpanel
    modules/gpui/windowprompts
    modules/settings/settingsfacade
    modules/remote/remoteglobalskills
    tooling/benchmarks/editorsearchbench
    modules/gpui/profileractions
    modules/llm/providers/anthropicbatches
    modules/project/lspemmetext
    modules/llm/providers/opencodeapi
    modules/vim/vimrewrap
    modules/application/quickactionpreview
    modules/application/installclibinary
    modules/agent/websearchtool
    modules/application/componentpreviewexample
    modules/debugger/debugsession
    modules/llm/providers/providerheaders
    modules/agent/edit_prediction/predictionollama
    modules/settings/featureflagpage
    modules/agent/applycodeactiontool
    tooling/benchmarks/keptratebench
    modules/vim/whichkeymodal
    modules/agent/renametool
)
tests=(
    modules/agent/symbollocator/behavior_test.v
    modules/agent/agentoutline/behavior_test.v
    modules/llm/providers/providerheaders/behavior_test.v
    modules/agent/applycodeactiontool/behavior_test.v
    modules/vim/whichkeymodal/behavior_test.v
    modules/gpui/profileractions/behavior_test.v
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
