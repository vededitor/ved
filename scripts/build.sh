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
"$V_COMPILER" -ownership -enable-globals -check -shared modules/agent/acp/acpthread
"$V_COMPILER" -ownership -enable-globals -shared -o build/libacpthread.so modules/agent/acp/acpthread
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/agent/conversation
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libconversation.so modules/agent/conversation
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/workspace/workspace
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libworkspace.so modules/workspace/workspace
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/project/lspstore
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/liblspstore.so modules/project/lspstore
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/git/gitpanel
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libgitpanel.so modules/git/gitpanel
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/editor/editorelement
"$V_COMPILER" -ownership -enable-globals -nocache -shared -o build/libeditorelement.so modules/editor/editorelement
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/agent/agentpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libagentpanel.so modules/agent/agentpanel
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/project/gitstore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgitstore.so modules/project/gitstore
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/settings/settingspage
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsettingspage.so modules/settings/settingspage
"$V_COMPILER" -ownership -enable-globals -nocache -check -shared modules/editor/outlinepanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liboutlinepanel.so modules/editor/outlinepanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/editor/editorcore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libeditorcore.so modules/editor/editorcore
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/agent/nativeagent
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libnativeagent.so modules/agent/nativeagent
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/project/devcontainer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libdevcontainer.so modules/project/devcontainer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/application/zedapp
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libzedapp.so modules/application/zedapp
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/gpui/gpuiwindow
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgpuiwindow.so modules/gpui/gpuiwindow
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/agent/acp/acpv1
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libacpv1.so modules/agent/acp/acpv1
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/workspace/workspacepane
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworkspacepane.so modules/workspace/workspacepane
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/agent/acp/acpv2
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libacpv2.so modules/agent/acp/acpv2
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/git/gitgraph
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libgitgraph.so modules/git/gitgraph
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/agent/agentthread
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libagentthread.so modules/agent/agentthread
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/ui/markdownview
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libmarkdownview.so modules/ui/markdownview
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/search/projectsearch
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libprojectsearch.so modules/search/projectsearch
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/project/projectpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libprojectpanel.so modules/project/projectpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/workspace/sidebar
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsidebar.so modules/workspace/sidebar
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/text/multibuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libmultibuffer.so modules/text/multibuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/project/worktree
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworktree.so modules/project/worktree
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/settings/settingsui
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libsettingsui.so modules/settings/settingsui
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/workspace/workspacepersistence
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libworkspacepersistence.so modules/workspace/workspacepersistence
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/llm/providers/bedrock
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libbedrock.so modules/llm/providers/bedrock
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/agent/edit_prediction/zetaprompt
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libzetaprompt.so modules/agent/edit_prediction/zetaprompt
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/editor/blockmap
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libblockmap.so modules/editor/blockmap
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/language/languagebuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liblanguagebuffer.so modules/language/languagebuffer
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/project/lspcommand
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/liblspcommand.so modules/project/lspcommand
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -check -shared modules/editor/editorsplit
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/libeditorsplit.so modules/editor/editorsplit
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -o build/zed_acp_thread cmd/native_demo
