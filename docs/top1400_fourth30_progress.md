# Top1400 fourth 30 — draft V ownership ports

Pinned Zed revision: 1ee5d079e0c70319134f3579db345be210b808bb.
Selection baseline: 45cb3bdd3c8557035bfe70c04f0886f6f027538d.

Announced before translation: 1183, 1186, 1193, 1201, 1202, 1218, 1222, 1223, 1224, 1229, 1233, 1234, 1235, 1236, 1239, 1243, 1246, 1257, 1260, 1270, 1274, 1299, 1305, 1307, 1324, 1329, 1337, 1353, 1362, 1375.

Excluded the previous 90 announced ranks and recognizable existing primary translations using the baseline tree. This is a name/path-based selection check, not a complete supporting-source audit. Thirty source files have new draft implementations in 29 modules; the Wikipedia and Markdown writer ports share a module.

| Rank | Pinned Rust path | V implementation |
| ---: | --- | --- |
| 1183 | `crates/html_to_markdown/src/structure/wikipedia.rs` | [`htmlmarkdownwriter/wikipedia.v`](../htmlmarkdownwriter/wikipedia.v) |
| 1186 | `crates/ui/src/components/button/copy_button.rs` | [`uicopybutton/button.v`](../uicopybutton/button.v) |
| 1193 | `crates/settings_content/src/fallible_options.rs` | [`fallibleoptions/options.v`](../fallibleoptions/options.v) |
| 1201 | `crates/onboarding/src/multibuffer_hint.rs` | [`multibufferhint/hint.v`](../multibufferhint/hint.v) |
| 1202 | `crates/git_ui_core/src/worktree_labels.rs` | [`worktreelabels/labels.v`](../worktreelabels/labels.v) |
| 1218 | `crates/git_hosting_providers/src/providers/gerrit.rs` | [`gerritprovider/gerrit.v`](../gerritprovider/gerrit.v) |
| 1222 | `crates/html_to_markdown/src/markdown_writer.rs` | [`htmlmarkdownwriter/writer.v`](../htmlmarkdownwriter/writer.v) |
| 1223 | `crates/remote/src/remote_identity.rs` | [`remoteidentity/identity.v`](../remoteidentity/identity.v) |
| 1224 | `crates/languages/src/tailwindcss.rs` | [`tailwindcsslsp/adapter.v`](../tailwindcsslsp/adapter.v) |
| 1229 | `crates/project/src/lsp_store/vue_language_server_ext.rs` | [`vuelanguageserverext/vue.v`](../vuelanguageserverext/vue.v) |
| 1233 | `crates/gpui/src/platform/popup.rs` | [`platformpopup/options.v`](../platformpopup/options.v) |
| 1234 | `crates/gpui_apple/src/process_info.rs` | [`appleprocessinfo/process.v`](../appleprocessinfo/process.v) |
| 1235 | `crates/project_panel/src/project_panel_settings.rs` | [`projectpanelsettings/settings.v`](../projectpanelsettings/settings.v) |
| 1236 | `crates/git_ui_core/src/created_worktrees.rs` | [`createdworktrees/registry.v`](../createdworktrees/registry.v) |
| 1239 | `crates/component/src/component_layout.rs` | [`componentlayout/layout.v`](../componentlayout/layout.v) |
| 1243 | `crates/project/src/manifest_tree/path_trie.rs` | [`manifestpathtrie/trie.v`](../manifestpathtrie/trie.v) |
| 1246 | `crates/gpui_linux/src/linux/x11/event.rs` | [`x11eventmapping/event.v`](../x11eventmapping/event.v) |
| 1257 | `crates/collab_ui/src/collab_panel/contact_finder.rs` | [`contactfinder/finder.v`](../contactfinder/finder.v) |
| 1260 | `crates/ui/src/traits/styled_ext.rs` | [`uistyledext/style.v`](../uistyledext/style.v) |
| 1270 | `crates/ui/src/components/chip.rs` | [`uichip/chip.v`](../uichip/chip.v) |
| 1274 | `crates/text/src/locator.rs` | [`textlocator/locator.v`](../textlocator/locator.v) |
| 1299 | `crates/gpui/examples/text_wrapper.rs` | [`textwrapperexample/example.v`](../textwrapperexample/example.v) |
| 1305 | `crates/encoding_selector/src/active_buffer_encoding.rs` | [`activebufferencoding/encoding.v`](../activebufferencoding/encoding.v) |
| 1307 | `crates/collab_ui/src/notifications/incoming_call_notification.rs` | [`incomingcallnotification/notification.v`](../incomingcallnotification/notification.v) |
| 1324 | `crates/gpui_linux/src/linux/wayland/cursor.rs` | [`waylandcursor/cursor.v`](../waylandcursor/cursor.v) |
| 1329 | `crates/gpui/benches/focus_cleanup.rs` | [`focuscleanupbench/bench.v`](../focuscleanupbench/bench.v) |
| 1337 | `crates/gpui/examples/pattern.rs` | [`patternexample/example.v`](../patternexample/example.v) |
| 1353 | `crates/gpui_linux/src/linux/x11/xim_handler.rs` | [`ximhandler/handler.v`](../ximhandler/handler.v) |
| 1362 | `crates/markdown/examples/markdown_as_child.rs` | [`markdownaschild/example.v`](../markdownaschild/example.v) |
| 1375 | `crates/gpui_wgpu/benches/layout_line.rs` | [`layoutlinebench/bench.v`](../layoutlinebench/bench.v) |

The implementations preserve production algorithms and comments where translated, use owned values, named lifetimes, Arc/Weak sharing, scoped borrows and Drop guards, and target upstream V UI. Missing sibling services are typed interfaces, not claims of implemented native integration. Inline Rust test modules are excluded from the production ranking. API shape and behavior are adapted where Rust-specific macros, generic traits, native handles or schedulers are missing. Full comment inventory, generic instantiation, native behavior, and source parity remain unaudited.

## Adapter and parity boundaries

- **1183:** Wikipedia chrome, infobox and code handlers share the new Markdown writer.
- **1186:** V UI keyed state, icon, hover, clipboard and timer host.
- **1193:** Explicit recovery owner; caller-supplied lenient JSON and typed flattened decoders replace Serde macro.
- **1201:** V UI toolbar, app counter, persistence and owned subscription host.
- **1202:** Path-style, project snapshots and V UI icon/text layout adapters.
- **1218:** Remote parsing, URL joining and line fragment adapters.
- **1222:** DOM node snapshots, scoped writer and ordered mutable handlers.
- **1223:** Named lifetime on borrowed options, independent owned identity snapshot; native connection options attachment pending.
- **1224:** Node runtime, project settings and JSON merge adapters.
- **1229:** LSP forwarding, null replies, detached request and timeout host contracts.
- **1233:** Native popup options, bit flags and unsupported error; V UI platform attachment pending.
- **1234:** Native Foundation/V UI deferred observer delivery and explicit release adapter.
- **1235:** Resolved settings snapshot; enum and required-field conversion remains a sibling settings loader boundary.
- **1236:** JSON2 timestamp record, DB and repository stat adapters; ambiguous newline keys rejected, malformed timestamps fail closed.
- **1239:** Owned V UI render elements, manual layout; slash-pattern surface is approximated.
- **1243:** Shared Arc path components; arena-indexed trie with subtree release and canonical string labels instead of Rust generic BTreeMap.
- **1246:** Scalar event/modifier and valuator mask conversions.
- **1257:** Shared Arc contact snapshots, weak modal and V UI search field; async search/event host.
- **1260:** V UI box styles and sibling elevation enum; native layout host and single-shadow representation.
- **1270:** V UI rendering, icon, measurement, lazy tooltip and theme host.
- **1274:** Owned dynamic scalar array rather than SmallVec; caller-owned sentinel borrows.
- **1299:** V UI native window and text line limits; exact overflow/truncation and font behavior require shaping adapter.
- **1305:** V UI status item, buffer encoding, weak workspace and cancellable observer.
- **1307:** Arc/Weak notification state, per-display V UI windows, collaboration and scheduling host.
- **1324:** Native Wayland theme, surface and pointer adapter; release hooks and scaled cursor checks.
- **1329:** V UI benchmark focus/entity host, setup/run/verification and timing boundaries.
- **1337:** V UI vector slash paths and native linear gradient; shader edge behavior is approximate.
- **1353:** Owned XIM callback events and native XIM protocol adapter.
- **1362:** Arc markdown state, V UI render and selectable fixed example; general markdown and theme host.
- **1375:** Original benchmark corpus and existing font assets; V UI text-shaping and benchmark driver adapters.

## Validation

No local V executable or independent agent runner was available. Source retrieval was parallelized; translation was not performed by separate agents. The compiler policy in AGENTS.md requires the latest unmodified upstream V, production-built with -d ownership. The following focused workflow checks 29 modules and attempts four ownership-mode behavior test modules, retaining their actual diagnostics:

```sh
bash scripts/update_v.sh
bash scripts/install_ui.sh
bash scripts/check_top1400_fourth30.sh
```

The module gate is a focused type/ownership check (-check -shared), not a full combined editor build. Behavior tests cover Wikipedia handling/Markdown whitespace, text locator ordering and cloning, X11 valuators/modifiers and XIM callback ownership. No passing results are claimed before CI reports them.

## Previous batch compiler follow-up

The third-batch run [49285133078](https://github.com/vededitor/ved/actions/runs/49285133078) reported 28 of 30 modules passing the focused ownership check on V 0.5.3 d2a07f9 (d2a07f923da0f1dc7aca61ba249c44864254adc9), V UI 924c23da38834a944132fadf5ccad148161fa190. The failures were a moved prefix string in invaliditemview and the removed json module in appsessionstore. Commit 77c4b2ea6d0ec9bb5b74b19c32f29e83393d2d40 addresses these diagnostics. Revalidation [49294958096](https://github.com/vededitor/ved/actions/runs/49294958096) completed successfully: all 30 focused ownership checks passed on unmodified V 0.5.3 b75fac3 (b75fac38d470a18b932ee6c0ebe6656209db4ae2). This is a focused compiler check, not full runtime or integration validation.

## Fourth-batch CI follow-up

Run [49296927563](https://github.com/vededitor/ved/actions/runs/49296927563) on V 0.5.3 b75fac3 reported 27/29 module checks passing; remoteidentity and focuscleanupbench failed. The upstream `v test` tool itself failed to compile in ownership mode, so none of the four behavior suites executed. The fifth-batch follow-up adds heap eligibility for the borrowed connection options and unwraps optional focus IDs; the checker invokes individual `_test.v` files directly instead of building `vtest`. These changes need fresh validation. No compiler patches were applied.
