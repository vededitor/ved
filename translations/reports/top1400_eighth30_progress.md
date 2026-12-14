# Top1400 — eighth batch of 30 draft ports

Announced ranks: 1076, 1082, 1086, 1090, 1092, 1095, 1096, 1100, 1102, 1109, 1110, 1111, 1120, 1125, 1128, 1139, 1157, 1159, 1161, 1181, 1187, 1192, 1216, 1227, 1230, 1245, 1255, 1261, 1279, 1318.

Baseline: `5e1277596d956e6bc666d3ed6f7c0f403d233e60`. Pinned Zed source revision: `1ee5d079e0c70319134f3579db345be210b808bb`.

The 30 ranks were checked against the existing source manifest and the 210 announced ranks in the first seven batches before implementation. This is not an exhaustive audit of all supporting-source coverage.

## Draft status

All 30 source files have corresponding new V draft implementations, and one additional shared settings-name picker module is included. Ownership-oriented code uses explicit moves/borrows and shared/weak ownership where required. UI-facing ports target V UI; host interfaces express missing native, runtime and workspace integrations without silently inventing successful results. Some features remain incomplete behind these interfaces. The feature flag proc macro is lowered to validated V descriptors and generated V code.

The per-source comment reference files retain 124 extracted full-line source comment lines, with adapted explanatory comments also present in the port code. This count is not proof of complete comment or behavior parity.

| Rank | Rust source | V draft |
|---:|---|---|
| 1076 | `crates/gpui/examples/window_positioning.rs` | `modules/gpui/windowpositioningexample/window_positioning.v` |
| 1082 | `crates/gpui/examples/anchor.rs` | `modules/gpui/anchorexample/anchor.v` |
| 1086 | `crates/gpui/examples/svg_animation.rs` | `modules/gpui/svganimationexample/animation.v` |
| 1090 | `crates/editor/src/highlight_matching_bracket.rs` | `modules/editor/matchingbrackethighlight/highlight.v` |
| 1092 | `crates/workspace/src/toast_layer.rs` | `modules/workspace/toastlayer/toast_layer.v` |
| 1095 | `crates/recent_projects/src/disconnected_overlay.rs` | `modules/project/disconnectedoverlay/overlay.v` |
| 1096 | `crates/search/src/buffer_search/registrar.rs` | `modules/search/searchactionsregistrar/registrar.v` |
| 1100 | `crates/agent_ui/src/ui/agent_notification.rs` | `modules/agent/agentnotification/notification.v` |
| 1102 | `crates/markdown/examples/markdown.rs` | `modules/ui/markdownexample/example.v` |
| 1109 | `crates/languages/src/css.rs` | `modules/language/languages/csslsp/adapter.v` |
| 1110 | `crates/recent_projects/src/dev_container_suggest.rs` | `modules/project/devcontainersuggest/suggest.v` |
| 1111 | `crates/ui/src/components/tab.rs` | `modules/ui/uitab/tab.v` |
| 1120 | `crates/languages/src/tailwind.rs` | `modules/language/languages/tailwindlsp/adapter.v` |
| 1125 | `crates/ui_prompt/src/ui_prompt.rs` | `modules/ui/uiprompt/prompt.v` |
| 1128 | `crates/gpui_web/src/canvas_text.rs` | `modules/platform/web/canvastext/canvas_text.v` |
| 1139 | `crates/gpui/examples/popover.rs` | `modules/gpui/popoverexample/popover.v` |
| 1157 | `crates/editor/src/document_links.rs` | `modules/editor/editordocumentlinks/document_links.v` |
| 1159 | `crates/diagnostics/src/toolbar_controls.rs` | `modules/ui/diagnostictoolbar/controls.v` |
| 1161 | `crates/languages/src/yaml.rs` | `modules/language/languages/yamllsp/adapter.v` |
| 1181 | `crates/onboarding/src/base_keymap_picker.rs` | `modules/application/basekeymappicker/picker.v` |
| 1187 | `crates/git_ui/src/clone.rs` | `modules/git/gitcloneui/clone.v` |
| 1192 | `crates/feature_flags_macros/src/feature_flags_macros.rs` | `tooling/featureflagsmacros/derive.v` |
| 1216 | `crates/settings_ui/src/components/icon_theme_picker.rs` | `modules/settings/iconthemepicker/picker.v` |
| 1227 | `crates/settings_ui/src/components/font_picker.rs` | `modules/settings/fontpicker/picker.v` |
| 1230 | `crates/ui/src/components/indicator.rs` | `modules/ui/uiindicator/indicator.v` |
| 1245 | `crates/settings_ui/src/components/theme_picker.rs` | `modules/settings/themepicker/picker.v` |
| 1255 | `crates/ai_onboarding/src/agent_api_keys_onboarding.rs` | `modules/application/apikeysonboarding/onboarding.v` |
| 1261 | `crates/ui/src/components/ai/configured_api_card.rs` | `modules/ui/configuredapicard/card.v` |
| 1279 | `crates/edit_prediction/src/onboarding_modal.rs` | `modules/agent/edit_prediction/predictiononboardingmodal/modal.v` |
| 1318 | `crates/settings_ui/src/components/dropdown.rs` | `modules/settings/enumvariantdropdown/dropdown.v` |

## Validation

- Seven focused behavior test files added; none executed in the authoring environment.
- All 31 modules are listed in `scripts/check_top1400_eighth30.sh`, which uses `-ownership` with the upstream V compiler and V UI and records actual results and toolchain revisions.
- Run `bash scripts/update_v.sh`, `bash scripts/install_ui.sh`, then `bash scripts/check_top1400_eighth30.sh` from the repository root.
- CI workflow: `.github/workflows/top1400-eighth30.yml`.
- No local V compiler or independent translation-agent runner was available. Parallel source retrieval was used, but the implementation is not independently agent-reviewed.
- Compilation, integration, complete original logic and comment parity remain unverified. Entries are deliberately marked `draft_unvalidated` until actual results exist.

Machine-readable source mapping: [eighth batch manifest](top1400_eighth30_manifest.json).
