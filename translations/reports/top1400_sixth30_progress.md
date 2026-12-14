# Top1400 — sixth batch of 30 draft ports

Announced ranks: 1104, 1113, 1119, 1122, 1142, 1156, 1165, 1170, 1171, 1180, 1182, 1188, 1194, 1200, 1210, 1215, 1221, 1225, 1242, 1250, 1256, 1259, 1262, 1264, 1268, 1269, 1272, 1284, 1289, 1381.

Source revision: `1ee5d079e0c70319134f3579db345be210b808bb`. Existing five batch manifests were excluded; this is not an exhaustive audit of every supporting source reference in the repository.

30 source ports in 29 modules, on master. Source paths and blob IDs are recorded in `top1400_sixth30_manifest.json`.

## Validation status

**Draft, unvalidated.** No V compiler was available in the authoring environment and no independent translation agents were run. The batch uses V ownership conventions (borrowed parameters, owned values, cloning when retaining data, Arc/Weak for shared lifetimes). It has not been accepted by `v -ownership`. Missing native/UI/transport/parser services are represented by typed host boundaries; their implementations and integration are not complete. Rust unit-test parity, complete comment parity and behavior parity have not been audited. Macro ports use typed descriptors and plans rather than Rust token streams. Do not count these files as fully translated or compiler-verified.

Run `bash scripts/update_v.sh`, `bash scripts/install_ui.sh` and `bash scripts/check_top1400_sixth30.sh`. The check script retains actual compiler revision/version, UI revision, and per-module logs; it fails if any ownership check fails.

| Rank | Source | V file |
|---:|---|---|
| 1104 | `crates/util/src/disambiguate.rs` | `disambiguatedetails/disambiguate.v` |
| 1113 | `crates/git_hosting_providers/src/providers/gitee.rs` | `giteeprovider/provider.v` |
| 1119 | `crates/vim/src/mode_indicator.rs` | `vimmodeindicator/indicator.v` |
| 1122 | `crates/language_core/src/queries.rs` | `languagequeryfiles/queries.v` |
| 1142 | `crates/git/src/stash.rs` | `gitstashdata/stash.v` |
| 1156 | `crates/edit_prediction_metrics/src/tokenize.rs` | `predictiontokenize/tokenize.v` |
| 1165 | `crates/opencode/src/catalog.rs` | `opencodecatalog/catalog.v` |
| 1170 | `crates/vim/src/change_list.rs` | `vimchangelist/change_list.v` |
| 1171 | `crates/gpui_apple/src/open_type.rs` | `appleopentype/features.v` |
| 1180 | `crates/vim/src/normal/toggle_comments.rs` | `vimtogglecomments/comments.v` |
| 1182 | `crates/task/src/vscode_debug_format.rs` | `vscodedebugformat/format.v` |
| 1188 | `crates/ui_macros/src/dynamic_spacing.rs` | `uidynamicspacing/spacing.v` |
| 1194 | `crates/ui/src/components/banner.rs` | `uibanner/banner.v` |
| 1200 | `crates/title_bar/src/onboarding_banner.rs` | `titlebaronboarding/banner.v` |
| 1210 | `crates/gpui/examples/list_example.rs` | `bottomlistexample/example.v` |
| 1215 | `crates/zed/src/reliability/hang_detection/logging.rs` | `hangreportlogging/logging.v` |
| 1221 | `crates/gpui/examples/view_example/view_example_main.rs` | `viewcompositionexample/example.v` |
| 1225 | `crates/gpui/examples/system_notifications.rs` | `systemnotificationexample/example.v` |
| 1242 | `tooling/xtask/src/tasks/workflow_checks.rs` | `workflowchecks/checks.v` |
| 1250 | `crates/settings_ui/src/pages/audio_input_output_setup.rs` | `settingsaudioio/dropdown.v` |
| 1256 | `crates/refineable/src/refineable.rs` | `refinementcascade/cascade.v` |
| 1259 | `tooling/xtask/src/tasks/gpui/validation/apache_licensed.rs` | `apachelicensecheck/license.v` |
| 1262 | `crates/migrator/src/migrations/m_2026_09_16/settings.rs` | `migrator/settings_2026_09_16.v` |
| 1264 | `crates/acp_thread/src/compaction.rs` | `acpcompaction/compaction.v` |
| 1268 | `crates/context_server/src/protocol.rs` | `contextserverprotocol/protocol.v` |
| 1269 | `crates/worktree/src/ignore.rs` | `worktreeignore/ignore.v` |
| 1272 | `crates/migrator/src/migrations/m_2026_02_25/settings.rs` | `migrator/settings_2026_02_25.v` |
| 1284 | `crates/settings_macros/src/settings_macros.rs` | `settingsmacros/macros.v` |
| 1289 | `crates/collab_ui/src/notifications/project_shared_notification.rs` | `projectsharednotification/notification.v` |
| 1381 | `crates/gpui/examples/view_example/example_input.rs` | `viewinputexample/input.v` |
