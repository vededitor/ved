#!/usr/bin/env bash
# Check each seventh-batch V module without claiming a successful build.
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
out="$PWD/build/top1400_seventh30"
mkdir -p "$out"
if [[ ! -x "$compiler" ]]; then
    echo "Build the latest upstream V compiler using scripts/update_v.sh" >&2
    exit 1
fi
if [[ ! -d build/ui-modules/ui ]]; then
    bash scripts/install_ui.sh
fi
{
    "$compiler" version
    git -C build/toolchain/v rev-parse HEAD
    git -C build/ui-modules/ui rev-parse HEAD
} | tee "$out/toolchain.txt"
flags=(-ownership -enable-globals -nocache -no-parallel -d ui_custom_rendering -path "$PWD|$PWD/build/ui-modules|@vlib")
modules=(
    modules/llm/modelcatalogcache
    modules/foundation/abspath
    modules/ui/uidivider
    modules/theme/themecolors
    modules/agent/draftpromptstore
    modules/network/cloudapitypes
    modules/language/lspinputhandler
    modules/git/gitjobdebugqueue
    modules/gpui/ownershipdataflow
    modules/git/hostingprovider
    modules/agent/edit_prediction/gitlogcontext
    modules/llm/providers/bedrockmodels
    modules/agent/messagequeue
    modules/project/gittraversal
    modules/collaboration/connectionpool
    tooling/benchmarks/modelsearchbench
    modules/ui/uitabbar
    modules/collaboration/mockparticipant
    modules/search/fuzzystrings
    modules/ui/iconnames
    modules/editor/inlays
    modules/gpui/keymapbinding
    modules/ui/tabledataengine
    tooling/benchmarks/extensioncompilationbench
    modules/ui/pickerpersistence
    modules/ui/pickerpreview
    modules/ui/tabularpreviewview
    modules/project/contextserverextension
    modules/gpui/deriveappcontext
    modules/agent/getcodeactionstool
)
printf 'module\tstatus\n' > "$out/results.tsv"
failed=0
for module in "${modules[@]}"; do
    log="$out/${module//\//_}.log"
    if "$compiler" "${flags[@]}" -check -shared "$module" > "$log" 2>&1; then
        printf '%s\tpass\n' "$module" | tee -a "$out/results.tsv"
    else
        printf '%s\tfail\n' "$module" | tee -a "$out/results.tsv"
        cat "$log"
        failed=1
    fi
done
exit "$failed"
