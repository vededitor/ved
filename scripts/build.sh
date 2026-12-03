#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Refresh the managed compiler for every default build. An explicit V_COMPILER
# must already be updated to the latest upstream V (see README.md).
if [[ -z "${V_COMPILER:-}" ]]; then
    bash scripts/update_v.sh
    V_COMPILER="$PWD/build/toolchain/v/v"
fi
"$V_COMPILER" -version
# Thirty-five translated source files share thirty-four modules; ThreadView is in conversation.
# This script compiles production code only and does not invoke test runners.
mkdir -p build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -check -shared acpthread
"$V_COMPILER" -ownership -enable-globals -shared -o build/libacpthread.so acpthread
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared conversation
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libconversation.so conversation
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared workspace
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libworkspace.so workspace
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared lspstore
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/liblspstore.so lspstore
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared gitpanel
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libgitpanel.so gitpanel
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared editorelement
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libeditorelement.so editorelement
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared agentpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libagentpanel.so agentpanel
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared gitstore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgitstore.so gitstore
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared settingspage
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsettingspage.so settingspage
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared outlinepanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liboutlinepanel.so outlinepanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared editorcore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libeditorcore.so editorcore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared nativeagent
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libnativeagent.so nativeagent
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared devcontainer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libdevcontainer.so devcontainer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared zedapp
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libzedapp.so zedapp
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared gpuiwindow
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgpuiwindow.so gpuiwindow
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared acpv1
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libacpv1.so acpv1
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared workspacepane
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworkspacepane.so workspacepane
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared acpv2
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libacpv2.so acpv2
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared gitgraph
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgitgraph.so gitgraph
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared agentthread
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libagentthread.so agentthread
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared markdownview
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libmarkdownview.so markdownview
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared projectsearch
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libprojectsearch.so projectsearch
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared projectpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libprojectpanel.so projectpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared sidebar
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsidebar.so sidebar
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared multibuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libmultibuffer.so multibuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared worktree
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworktree.so worktree
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared settingsui
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsettingsui.so settingsui
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared workspacepersistence
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworkspacepersistence.so workspacepersistence
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared bedrock
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libbedrock.so bedrock
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared zetaprompt
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libzetaprompt.so zetaprompt
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared blockmap
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libblockmap.so blockmap
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared languagebuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liblanguagebuffer.so languagebuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared lspcommand
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liblspcommand.so lspcommand
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared editorsplit
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libeditorsplit.so editorsplit
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o build/zed_acp_thread .
