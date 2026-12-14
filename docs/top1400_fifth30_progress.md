# Top1400 fifth 30 — draft V ownership ports

Pinned Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.
Selection baseline: e1d480d60c6d86fe78dce74b3bac3992769ebe6d.

Announced before translation: 1123, 1126, 1130, 1133, 1134, 1137, 1140, 1141, 1143, 1144, 1145, 1153, 1167, 1168, 1169, 1173, 1176, 1185, 1196, 1198, 1207, 1212, 1220, 1232, 1265, 1277, 1302, 1323, 1367, 1374.

Excluded the previous 120 announced ranks and recognizable existing primary translations using the baseline tree. Selection is name/path based, not a comprehensive supporting-source audit. The batch adds 30 source implementation files across 29 modules (the Mermaid ports share a module).

| Rank | Pinned Rust path | V implementation |
| ---: | --- | --- |
| 1123 | `crates/mermaid_render/src/postprocess/strip_foreignobject.rs` | [`mermaidaccentcolors/strip_foreignobject.v`](../mermaidaccentcolors/strip_foreignobject.v) |
| 1126 | `crates/gpui/examples/image/image.rs` | [`imageexample/example.v`](../imageexample/example.v) |
| 1130 | `crates/ui/src/components/label/spinner_label.rs` | [`uispinnerlabel/spinner.v`](../uispinnerlabel/spinner.v) |
| 1133 | `crates/ui/src/components/data_table/table_row.rs` | [`uitable_row/row.v`](../uitable_row/row.v) |
| 1134 | `crates/git_ui/src/git_timestamp.rs` | [`gittimestamp/timestamp.v`](../gittimestamp/timestamp.v) |
| 1137 | `crates/ui/src/components/notification/announcement_toast.rs` | [`announcementtoast/toast.v`](../announcementtoast/toast.v) |
| 1140 | `crates/git_ui/src/picker_prompt.rs` | [`gitpickerprompt/prompt.v`](../gitpickerprompt/prompt.v) |
| 1141 | `crates/html_to_markdown/src/markdown.rs` | [`htmlmarkdownwriter/markdown.v`](../htmlmarkdownwriter/markdown.v) |
| 1143 | `crates/languages/src/package_json.rs` | [`packagejsondata/package.v`](../packagejsondata/package.v) |
| 1144 | `crates/path/src/windows_prefix.rs` | [`windowsprefix/prefix.v`](../windowsprefix/prefix.v) |
| 1145 | `crates/tabular_data_preview/src/renderer/row_identifiers.rs` | [`tabularrowidentifiers/identifiers.v`](../tabularrowidentifiers/identifiers.v) |
| 1153 | `crates/watch/src/snapshot.rs` | [`watchsnapshot/snapshot.v`](../watchsnapshot/snapshot.v) |
| 1167 | `crates/gpui/examples/opacity.rs` | [`opacityexample/example.v`](../opacityexample/example.v) |
| 1168 | `tooling/crates_io_client/src/types.rs` | [`cratesioclient/types.v`](../cratesioclient/types.v) |
| 1169 | `crates/ui/src/components/collab/collab_notification.rs` | [`collabnotification/notification.v`](../collabnotification/notification.v) |
| 1173 | `crates/util/src/path_list.rs` | [`pathlist/paths.v`](../pathlist/paths.v) |
| 1176 | `crates/dev_container/src/command_json.rs` | [`devcontainercommandjson/command.v`](../devcontainercommandjson/command.v) |
| 1185 | `crates/repl/src/outputs/html.rs` | [`replhtml/output.v`](../replhtml/output.v) |
| 1196 | `crates/worktree/src/worktree_settings.rs` | [`worktreesettings/settings.v`](../worktreesettings/settings.v) |
| 1198 | `crates/repl/src/outputs/image.rs` | [`replimage/output.v`](../replimage/output.v) |
| 1207 | `crates/tabular_data_preview/src/renderer/settings.rs` | [`tabularsettingsmenu/menu.v`](../tabularsettingsmenu/menu.v) |
| 1212 | `crates/mermaid_render/src/postprocess/accent_colors/class_diagram.rs` | [`mermaidaccentcolors/class_diagram.v`](../mermaidaccentcolors/class_diagram.v) |
| 1220 | `crates/ui/src/components/image.rs` | [`uivectorimage/vector.v`](../uivectorimage/vector.v) |
| 1232 | `crates/recent_projects/src/ssh_config.rs` | [`sshconfighosts/config.v`](../sshconfighosts/config.v) |
| 1265 | `crates/gpui/examples/move_entity_between_windows.rs` | [`moveentityexample/example.v`](../moveentityexample/example.v) |
| 1277 | `crates/editor/src/display_map/invisibles.rs` | [`editorinvisibles/invisibles.v`](../editorinvisibles/invisibles.v) |
| 1302 | `crates/gpui_web/examples/hello_web/dynamic_fonts.rs` | [`dynamicfontsexample/example.v`](../dynamicfontsexample/example.v) |
| 1323 | `crates/gpui/examples/drag_drop.rs` | [`dragdropexample/example.v`](../dragdropexample/example.v) |
| 1367 | `tooling/xtask/src/tasks/workflows/extension_auto_bump.rs` | [`extensionautobump/workflow.v`](../extensionautobump/workflow.v) |
| 1374 | `crates/livekit_client/src/remote_video_track_view.rs` | [`remotevideotrackview/view.v`](../remotevideotrackview/view.v) |

Ownership uses Arc/Weak where applicable, explicit owned transfers and clones, scoped borrows, named lifetimes and Drop guards. UI ports target upstream V UI. Native and sibling integrations use typed host interfaces, not implemented service claims. Production comments were carried over where translated; original inline test modules are outside the production scope. Complete function/comment audits, generic instantiation, native integration and behavioral parity remain pending.

## Adapter and parity boundaries

- **1123:** Existing XML event adapter; native-text scan and owned fallback event buffer.
- **1126:** V UI image, asset, menu and window host; EXIF and scroll behavior require host.
- **1130:** All glyph sequences and timing; V UI shared clock/redraw and some label styling require host.
- **1133:** Generic fixed-width owner; named borrows, explicit clone callbacks, indexed mutation instead of resizable mutable slices.
- **1134:** Time samples and selection logic; locale and date-format host.
- **1137:** V UI owned element composition and callbacks; approximate layout.
- **1140:** Fuzzy, highlighting, modal and one-shot host; sender cleanup and asynchronous result boundary.
- **1141:** Seven HTML handlers reuse the previous writer and DOM adapter.
- **1143:** Arc paths, dependency and script metadata merge; lenient JSON traversal supplies field snapshot.
- **1144:** Byte-preserving ASCII prefix logic; owned component copies rather than borrowed OsStr slices.
- **1145:** Row labels, widths and V UI settings toggle.
- **1153:** Arc snapshots and seen-version/waker logic; atomic publication and close/unsubscribe host; explicit endpoint closure not full Rust Drop equivalence.
- **1167:** V UI animation and native subtree opacity/image host.
- **1168:** Wire DTOs alongside existing placeholders; client codec and typed interface migration still pending.
- **1169:** V UI owned child elements and seven previews; avatar host.
- **1173:** Arc path and index arrays; normalization callback and original order restoration.
- **1176:** Literal command runner and generic JSON/YAML decoder, explicit result wrapper.
- **1185:** HTML parser host, ordered handlers and table normalization.
- **1196:** Existing matcher module, typed lenient compilation reporting, ancestor glob logic.
- **1198:** Arc encoded image and BGRA frame, decode and V UI rendering host.
- **1207:** Persistent V UI popover descriptors and settings mutations, dev-only entries.
- **1212:** Existing XML processor and node tracker; default class handler connected.
- **1220:** Vector asset names and sizing, V UI SVG tint and timed transformation host.
- **1232:** Host block parser, continuation and Git domain filtering.
- **1265:** V UI current-window routing, deferred move and task/subscription Drop guards.
- **1277:** Unicode ranges, replacements and grapheme-boundary checks.
- **1302:** V UI missing glyph and one-attempt download lifecycle; font/HTTP host.
- **1323:** V UI drag/drop payload and rendering host.
- **1367:** Workflow descriptor only; shared script, naming and serialization remain sibling boundaries.
- **1374:** Arc track/frame owners, task cleanup and V UI platform image/surface host.

## Validation

No local V compiler or separate agent runner was available. Source retrieval was parallelized, but independent agents did not perform translation. The focused CI uses the repository's latest unmodified upstream V policy and the current upstream V UI. It checks each module and invokes three individual behavior test files with ownership enabled. Individual test-file invocation avoids the upstream vtest tool build failure observed in the preceding batch. No successful results are asserted until CI has run.

```sh
bash scripts/update_v.sh
bash scripts/install_ui.sh
bash scripts/check_top1400_fifth30.sh
```

Fourth-batch initial validation: 27/29 module checks passed on V 0.5.3 b75fac3; four behavior suites were blocked by ownership errors compiling the upstream vtest tool. Commit 5c16a3b66fee4c5c257fce43af8851eb8ad91043 addresses both reported module errors, adjusts direct test-file execution, and connects the new class diagram handler. Follow-up CI: https://github.com/vededitor/ved/actions/runs/49312376800. No upstream compiler patches were applied.
