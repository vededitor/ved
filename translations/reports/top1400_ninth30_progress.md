# Top 1400 — ninth batch of 30 draft ports

Announced ranks: 1073, 1075, 1080, 1084, 1107, 1115, 1129, 1158, 1160, 1164, 1175, 1179, 1184, 1197, 1208, 1213, 1214, 1217, 1228, 1231, 1244, 1251, 1280, 1287, 1293, 1313, 1316, 1321, 1338, 1385.

Baseline: `d9f3bc154a58c5cd9fdc14691db94ebfbff43c8d`. Pinned Zed source revision: `1ee5d079e0c70319134f3579db345be210b808bb`.

## Status

All 30 draft ports and their source-comment reference files have been pushed to master. Selection excluded the existing source manifest and the 240 previously announced ranks; this is not an exhaustive audit of supporting-source coverage. The drafts use ownership-oriented V types, explicit moves, borrows and shared ownership as appropriate. UI code targets V UI. Native services that are not yet translated have typed host boundaries; integration remains incomplete.

233 extracted full-line source comments are retained in per-source files. Adapted comments also occur in implementation files. Complete logic and comment parity are not yet verified.

## Validation

No local V compiler or independent translation-agent runner was available. Source retrieval was parallelized; translation was not performed by independent agents. Six focused behavior-test files were added but not executed locally. The batch-specific checker records compiler and V UI revisions, runs ownership checks and focused tests, and fails on unsuccessful results. CI results must be inspected before treating any module as ownership-validated.

- Checker: `scripts/check_top1400_ninth30.sh`
- Workflow: `.github/workflows/top1400-ninth30.yml`
- Manifest: `translations/reports/top1400_ninth30_manifest.json`

| Rank | Rust source | V draft |
|---:|---|---|
| 1073 | `crates/agent/src/tools/create_thread_tool.rs` | `modules/agent/createthreadtool/tool.v` |
| 1075 | `crates/editor/src/indent_guides.rs` | `modules/editor/activeindentguides/guides.v` |
| 1080 | `crates/agent/src/outline.rs` | `modules/agent/agentoutline/outline.v` |
| 1084 | `crates/tabular_data_preview/src/renderer/render_table.rs` | `modules/ui/tabularrendertable/render.v` |
| 1107 | `crates/gpui_macros/src/derive_action.rs` | `tooling/deriveaction/derive.v` |
| 1115 | `crates/agent/src/tools/symbol_locator.rs` | `modules/agent/symbollocator/locator.v` |
| 1129 | `crates/github_releases/src/releases.rs` | `modules/application/githubreleaseapi/releases.v` |
| 1158 | `crates/agent_ui/src/context_server_configuration.rs` | `modules/agent/contextserverconfiguration/wizard.v` |
| 1160 | `crates/inspector_ui/src/inspector.rs` | `modules/ui/inspectorpanel/inspector.v` |
| 1164 | `crates/gpui/src/window/prompts.rs` | `modules/gpui/windowprompts/prompts.v` |
| 1175 | `crates/settings/src/settings.rs` | `modules/settings/settingsfacade/settings.v` |
| 1179 | `crates/remote_server/src/global_skills.rs` | `modules/remote/remoteglobalskills/service.v` |
| 1184 | `crates/editor_benchmarks/src/main.rs` | `tooling/benchmarks/editorsearchbench/benchmark.v` |
| 1197 | `crates/gpui/src/profiler/actions.rs` | `modules/gpui/profileractions/actions.v` |
| 1208 | `crates/anthropic/src/batches.rs` | `modules/llm/providers/anthropicbatches/batches.v` |
| 1213 | `crates/project/src/lsp_store/emmet_ext.rs` | `modules/project/lspemmetext/expand.v` |
| 1214 | `crates/opencode/src/opencode.rs` | `modules/llm/providers/opencodeapi/api.v` |
| 1217 | `crates/vim/src/rewrap.rs` | `modules/vim/vimrewrap/rewrap.v` |
| 1228 | `crates/zed/src/zed/quick_action_bar/preview.rs` | `modules/application/quickactionpreview/preview.v` |
| 1231 | `crates/install_cli/src/install_cli_binary.rs` | `modules/application/installclibinary/install.v` |
| 1244 | `crates/agent/src/tools/web_search_tool.rs` | `modules/agent/websearchtool/tool.v` |
| 1251 | `crates/component_preview/examples/component_preview.rs` | `modules/application/componentpreviewexample/example.v` |
| 1280 | `crates/debugger_ui/src/session.rs` | `modules/debugger/debugsession/session.v` |
| 1287 | `crates/language_models/src/provider.rs` | `modules/llm/providers/providerheaders/headers.v` |
| 1293 | `crates/edit_prediction/src/ollama.rs` | `modules/agent/edit_prediction/predictionollama/ollama.v` |
| 1313 | `crates/settings_ui/src/pages/feature_flags.rs` | `modules/settings/featureflagpage/page.v` |
| 1316 | `crates/agent/src/tools/apply_code_action_tool.rs` | `modules/agent/applycodeactiontool/tool.v` |
| 1321 | `crates/edit_prediction/benches/kept_rate.rs` | `tooling/benchmarks/keptratebench/benchmark.v` |
| 1338 | `crates/which_key/src/which_key_modal.rs` | `modules/vim/whichkeymodal/modal.v` |
| 1385 | `crates/agent/src/tools/rename_tool.rs` | `modules/agent/renametool/tool.v` |
