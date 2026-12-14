# Top1400 third 30 — draft V ownership ports

Pinned Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.
Selection baseline: 0c0ff44eda16a3233bc0487500b39cff21da9d8f.

Announced before translation: 1240, 1247, 1248, 1252, 1253, 1258, 1266, 1267, 1271, 1275, 1278, 1295, 1298, 1306, 1311, 1319, 1327, 1331, 1334, 1340, 1358, 1359, 1366, 1371, 1373, 1380, 1393, 1397, 1398, 1399.

Selection excluded ranks listed in the two preceding top1400 progress documents and recognizable existing primary module names. The repository tree and README were inspected; this is not a complete audit of supporting-source claims. The following are new implementation files, not complete source-coverage or compiler-pass claims.

| Rank | Pinned Rust path | V implementation |
| ---: | --- | --- |
| 1240 | `tooling/lints/src/owned_string_into_shared.rs` | [`ownedstringintoshared/lint.v`](../ownedstringintoshared/lint.v) |
| 1247 | `crates/line_ending_selector/src/line_ending_selector.rs` | [`lineendingselector/selector.v`](../lineendingselector/selector.v) |
| 1248 | `crates/language_detection/src/language_detection.rs` | [`languagedetection/detect.v`](../languagedetection/detect.v) |
| 1252 | `crates/edit_prediction_context/src/assemble_excerpts.rs` | [`assembleexcerpts/excerpts.v`](../assembleexcerpts/excerpts.v) |
| 1253 | `crates/collections/src/vecmap.rs` | [`vecmap/vecmap.v`](../vecmap/vecmap.v) |
| 1258 | `crates/workspace/src/invalid_item_view.rs` | [`invaliditemview/view.v`](../invaliditemview/view.v) |
| 1266 | `crates/workspace/src/workspace_error.rs` | [`workspaceerror/error.v`](../workspaceerror/error.v) |
| 1267 | `crates/command_palette_hooks/src/command_palette_hooks.rs` | [`commandpalettehooks/hooks.v`](../commandpalettehooks/hooks.v) |
| 1271 | `crates/acp_thread/src/auth_methods.rs` | [`acpauthmethods/auth.v`](../acpauthmethods/auth.v) |
| 1275 | `crates/proto/src/typed_envelope.rs` | [`typedprotoenvelope/envelope.v`](../typedprotoenvelope/envelope.v) |
| 1278 | `crates/gpui_windows/src/util.rs` | [`windowsplatformutil/util.v`](../windowsplatformutil/util.v) |
| 1295 | `crates/project/src/yarn.rs` | [`projectyarn/yarn.v`](../projectyarn/yarn.v) |
| 1298 | `crates/feedback/src/feedback.rs` | [`feedbackactions/feedback.v`](../feedbackactions/feedback.v) |
| 1306 | `crates/context_server/src/transport/stdio_transport.rs` | [`mcpstdiotransport/transport.v`](../mcpstdiotransport/transport.v) |
| 1311 | `crates/extension_host/src/capability_granter.rs` | [`extensioncapabilitygranter/granter.v`](../extensioncapabilitygranter/granter.v) |
| 1319 | `crates/zed/src/zed/mac_only_instance.rs` | [`maconlyinstance/instance.v`](../maconlyinstance/instance.v) |
| 1327 | `crates/keymap_editor/src/action_completion_provider.rs` | [`keymapactioncompletion/completion.v`](../keymapactioncompletion/completion.v) |
| 1331 | `crates/session/src/session.rs` | [`appsessionstore/session.v`](../appsessionstore/session.v) |
| 1334 | `crates/edit_prediction_ui/src/edit_prediction_ui.rs` | [`editpredictionuiinit/init.v`](../editpredictionuiinit/init.v) |
| 1340 | `crates/agent_ui/src/external_source_prompt.rs` | [`externalsourceprompt/prompt.v`](../externalsourceprompt/prompt.v) |
| 1358 | `crates/picker/src/highlighted_match_with_paths.rs` | [`highlightedmatchpaths/match.v`](../highlightedmatchpaths/match.v) |
| 1359 | `crates/agent_ui/src/ui/end_trial_upsell.rs` | [`endtrialupsell/banner.v`](../endtrialupsell/banner.v) |
| 1366 | `crates/zed/src/reliability/hang_detection.rs` | [`reliabilityhangdetection/hang.v`](../reliabilityhangdetection/hang.v) |
| 1371 | `crates/language_onboarding/src/python.rs` | [`basedpyrightbanner/banner.v`](../basedpyrightbanner/banner.v) |
| 1373 | `crates/edit_prediction_cli/src/git.rs` | [`predictioncligit/git.v`](../predictioncligit/git.v) |
| 1380 | `crates/agent_servers/src/agent_servers.rs` | [`agentserversapi/server.v`](../agentserversapi/server.v) |
| 1393 | `crates/ztracing/src/lib.rs` | [`ztracingcore/tracing.v`](../ztracingcore/tracing.v) |
| 1397 | `crates/gpui/examples/view_example/example_text_area.rs` | [`exampletextarea/textarea.v`](../exampletextarea/textarea.v) |
| 1398 | `crates/cloud_api_client/src/websocket/native.rs` | [`cloudnativewebsocket/websocket.v`](../cloudnativewebsocket/websocket.v) |
| 1399 | `crates/cli/src/cli.rs` | [`cliprotocol/protocol.v`](../cliprotocol/protocol.v) |

The ports use explicit borrowed parameters, consuming owned values, independent copies, named lifetimes and Drop guards where applicable. Missing sibling services have typed adapter contracts; native resources and weak/shared application handles still need concrete owner integration. V UI renders the selected views rather than GPUI. Original production comments are carried into the draft code; inline Rust test modules are outside the ranking's production scope. Comment completeness, function parity, generic instantiation and actual UI integration have not been audited.

## Adapter and parity boundaries

- **1240:** Resolved compiler AST/type adapters; frontend registration pending.
- **1247:** V UI modal, buffer/project entity and deferred-save adapters.
- **1248:** Detector and registry adapter; host schedules background task.
- **1252:** Buffer/outline snapshot adapter.
- **1253:** Scoped index/callback API replaces Rust entry guards and iterator loans; generic instantiation pending.
- **1258:** V UI focus/navigation/default-app services and approximate layout.
- **1266:** V UI action registry and shared-string snapshots.
- **1267:** App-owned filter and callback; host dispatch and task scheduling pending.
- **1271:** Owned ACP DTOs; metadata codec and wire integration pending.
- **1275:** Generic codec and type-ID/wire adapter replace Rust associated types and boxed downcast.
- **1278:** Native Windows/V UI services and application-scoped cursor cache.
- **1295:** UTF-8 normalized paths, owned temporary directories, archive adapter; platform parity pending.
- **1298:** V UI clipboard/URL/specs/prompt service.
- **1306:** Owned child lifetime and pipe/channel/executor host contract.
- **1311:** Manifest and granted-capability policy adapter; no implicit authorization.
- **1319:** Local socket/thread service.
- **1327:** Anchor and fuzzy matching adapters; scheduler pending.
- **1331:** DB, V UI window stack and cancellable timer/subscription services.
- **1334:** V UI action and feature/settings observers.
- **1340:** Owned prompt and named borrow; Unicode behavior tests pending.
- **1358:** V UI highlighting/measurement service and approximate geometry.
- **1359:** V UI plan content, events, URL and telemetry service.
- **1366:** V UI developer actions, reporter and native thread/executor adapter.
- **1371:** V UI banner, settings and subscription lifetime.
- **1373:** Owned lock guard and managed cache/process adapter; stricter cache path validation.
- **1380:** ACP connection, watch, config and host type-ID adapter; sibling re-exports not yet attached.
- **1393:** Tracing callbacks and explicit guards replace macros; Tracy/browser allocator and layer host services.
- **1397:** V UI multiline editor view, cached layout and event adapters.
- **1398:** Native TLS/transport/frame/keepalive/executor adapter.
- **1399:** Owned protocol DTOs, external-tagged IPC codec and endpoint adapter.

## Validation

No local V compiler or independent agent execution was available. Source fetches were parallelized, but these are not separate agent-authored translations. No build, behavior test or sanitizer result is asserted. Run the current upstream compiler per AGENTS.md:

```sh
bash scripts/update_v.sh
bash scripts/install_ui.sh
bash scripts/check_top1400_third30.sh
```

The focused ownership checker attempts each of the 30 modules independently and records the actual compiler and V UI revisions and all diagnostics. A successful syntax/type check alone would not establish runtime parity or complete native service attachment. See the [machine-readable source manifest](top1400_third30_manifest.json).
