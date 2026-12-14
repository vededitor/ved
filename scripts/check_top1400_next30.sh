#!/usr/bin/env bash
# Isolated ownership checks for the next 30 top1400 draft ports.
# Do not let the existing combined application errors mask these modules.
set -euo pipefail
cd "$(dirname "$0")/.."
compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$compiler" ]]; then
    echo "Build the latest upstream V compiler: bash scripts/update_v.sh" >&2
    exit 1
fi
mkdir -p build/top1400_next30 build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d build/ui-modules/ui/.git ]]; then
    bash scripts/install_ui.sh
fi
{
    "$compiler" -version
    if [[ -d build/toolchain/v/.git ]]; then git -C build/toolchain/v rev-parse HEAD; fi
    git -C build/ui-modules/ui rev-parse HEAD
} > build/top1400_next30/toolchain.txt
cat build/top1400_next30/toolchain.txt

modules=(
    basekeymapsetting
    fontfeatures
    titlebarsettings
    uielevation
    waylandserial
    gpuisharedstring
    themeplayers
    iosevents
    uidisclosure
    mermaidaccentcolors
    mermaidutil
    uilistsubheader
    editorscrollactions
    languagemodelutil
    uiicondecoration
    hangmonitor
    webglyphcache
    uiprogressbar
    migrator
    uilist
    windowsvsync
    patchmetrics
    githostingproviders
    uifacepile
    grammars
    evalutils
    anthropictelemetry
    htmlextension
)
failures=0
printf 'module\tstatus\n' > build/top1400_next30/results.tsv
for module in "${modules[@]}"; do
    module_path="$(python3 scripts/repository_layout.py "$module")"
    log="build/top1400_next30/$module.log"
    printf 'Checking %s with -ownership\n' "$module"
    if "$compiler" -ownership -enable-globals -nocache -no-parallel -d ui_custom_rendering \
        -path "$PWD/build/ui-modules|@vlib" -check -shared "$module_path" > "$log" 2>&1; then
        printf '%s\tpass\n' "$module" >> build/top1400_next30/results.tsv
    else
        printf '%s\tfail\n' "$module" >> build/top1400_next30/results.tsv
        cat "$log"
        failures=$((failures + 1))
    fi
done
cat build/top1400_next30/results.tsv
printf '%d of %d modules failed ownership checks\n' "$failures" "${#modules[@]}"
(( failures == 0 ))
