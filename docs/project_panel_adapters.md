# Rank 23 project panel: ownership and native integration

`projectpanel` translates `crates/project_panel/src/project_panel.rs` from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The pinned file is 347,068 bytes and 8,461 lines, with 198 compiled function bodies and 249 comments. Its SHA-256 is `8d6614c543bd6d2b44e48abd648bd5dc2c8dc12897baee251a4161d2f41d6ee3`, and its Git blob is `3e31be758b9927d72db21369dfcd57c9be27444f`.

All 198 bodies are mapped, including the nested `handle_drag_move` and the unguarded public `select_path_for_test`. The latter is compiled production code despite its name. The external `project_panel_tests` and `tests` modules are outside this source file; no production suffix is omitted. `project_panel_translation_map.json` maps source bodies and closure continuations, `project_panel_comment_preservation.json` records every exact comment, and `projectpanel/source_comments.v` preserves their text. The constructor audit covers 20 source structs; the macro audit covers 62 invocations and the 41 `actions!` declarations.

The module builds with V ownership checking and as a native shared library. Its native boundaries are explicit. It does not create real files, report a native operation as complete without a reply, synthesize filesystem results, or supply production icon/comparator fixtures.

## Code organization

| File | Executable responsibility |
| --- | --- |
| `ownership.v` | Arc/Weak panel and render captures, shared selection ownership, borrowed state, synchronous native destruction and foreground cleanup reconciliation |
| `types.v`, `support.v` | Owned authorities, immutable sibling snapshots, path and selection helpers, diagnostic and Git summaries, typed native requests and replies, stable sorting |
| `entries.v` | Visible-tree derivation, folded ancestors, empty-directory detection, filtering, width candidate selection, diagnostic aggregation, lookup and selection sets |
| `navigation.v` | Selection movement, diagnostic/Git/directory searches, expansion and collapse, reveal, folding and scroll calculations |
| `core.v` | Construction, subscriptions, workspace action registration, source observers, task/timer completion, cleanup and panel traits |
| `actions.v`, `menus.v` | Opening, splitting, previews, clipboard, comparison, permalink and terminal actions, context menus and action dispatch |
| `editing.v`, `removal.v` | Validation, create/rename continuations, paste disambiguation, ordered transfers, removal prompts, partial failures, undo records and repository operations |
| `drag.v` | Drop targets, copy modifiers, hover tasks, external replacement prompts, downloads, folded-directory moves and refresh continuations |
| `render*.v`, `ui_types.v` | Typed native element descriptions, row/component/sticky rendering, indent-guide geometry, action and mouse callbacks, retained frame captures |
| `actions_generated.v`, `source_comments.v` | Expanded action names and exact upstream comment ledger |
| `example.v` | A side-effect-free owned lifecycle example with a genuinely pending native request |

## Canonical state and references

Create one `PanelContext` per integration context and one `ProjectPanel` per live panel. Both implement V's `Owned` marker. `ProjectPanel` has a single `arc.Arc[PanelLifetime]` owner; render captures clone that Arc, and callback captures contain `arc.Weak[PanelLifetime]`. `State`, entries, project/worktree/workspace snapshots, elements, requests and operation records own their strings/arrays/maps through V's recursive ownership inference. Independent snapshots use explicit cloning.

The ownership translation is concrete:

| Rust ownership | V ownership |
| --- | --- |
| A panel entity retained by an external-drag render closure | A `RenderFrame` stores strong `arc.Arc[PanelLifetime]` owners; scope exit drops them |
| Weak panel captures in listeners and callbacks | `WeakPanel` owns an `arc.Weak[PanelLifetime]`; invocation upgrades it and checks allocation identity with `arc.ptr_eq` |
| `Arc<[SelectedEntry]>` shared by rendered rows | `SharedSelections` contains `arc.Arc[[]SelectedEntry]`; all rows clone the same Arc and drag results receive an independent array |
| Shared native project, filesystem, editor, focus, scroll and undo ownership | The Arc-owned `PanelLifetime` retains their native resources and releases them in its V `drop()` |
| Subscriptions, pending requests and longer asynchronous capture scopes | The lifetime owns their teardown records; its destructor unsubscribes, cancels requests and releases captures |
| `&State` | `read_state[^a]() &^a State` borrows the canonical state; `state_snapshot()` returns an independent owned copy |

Use the snapshot getters when a value must survive a panel mutation. `edit_snapshot`, `context_menu_snapshot`, `clipboard_snapshot`, `pending_visibility_snapshot`, `ancestors_snapshot` and `state_snapshot` borrow their receiver and clone only the returned data. Reading an owned optional through a mutable receiver can transfer its payload in the pinned compiler, so the lifetime accessors also perform optional inspection through immutable receiver methods.

The integration assigns stable, context-unique `u64` labels to native entities and resources. Map native handle kinds into this namespace rather than reusing unrelated native IDs with the same integer. Seed `PanelContext.next_id` above all supplied handles, or reserve a disjoint allocation range. `PanelContext.refs` records native retention for diagnostics; it does not decide whether a V panel is alive. A stale callback cannot become live by reusing a numeric panel ID because its weak reference names the original Arc allocation. Workspace snapshots remain a native adapter projection: the host must mark a workspace unavailable when its native weak entity expires.

Install `NativeHost.lifecycle fn (NativeEffect)` **before creating panels**. This synchronous native bridge executes `retain`, `release`, `subscribe`, `unsubscribe` and `cancel_request`. The lifetime owns a copy of the bridge, so destruction never borrows a `PanelContext`. The bridge must retain any state it needs independently and support the thread on which its last owner is dropped. The default is a no-op for headless use with no external resource registry. Production adapters must implement actual native lifecycle operations. `cancel_request` must stop the request from accessing its captures before returning; V releases those captured handles afterwards.

Lifecycle entries in `PanelContext.effects` are an audit of bridge calls and must not be executed again. `drain_effects()` collects destructor bookkeeping and transfers queued effects; request draining, reply delivery and panel advancement also collect that bookkeeping automatically. Teardown is delivered synchronously even if both the panel and its context leave scope without an effect drain. The shared cleanup mailbox survives either owner and only reconciles the context's request/ref registries; it is not the native destruction mechanism.

`panel.release(mut cx)` drops the panel's strong owner explicitly. Frames that captured the panel keep its lifetime alive until their final Arc is dropped. `frame.release_with_panel(mut panel, mut cx)` remains a convenience for prompt bookkeeping; allowing a frame to leave scope also releases its strong captures. `collect_released` clears a retained local panel projection after its final owner is gone. All explicit release operations are idempotent, and subsequent automatic field destruction does not release a resource twice.

Final destruction cancels native requests, releases their retained captures, unsubscribes listeners and releases native resources, including menu and multi-request operation scopes. The foreground pump then removes undelivered requests and replies. A late reply is rejected, and no callback can upgrade the expired weak owner. A failed render acquires no strong panel captures. Successful frame captures are acquired only after every fallible render adapter has returned.

The pinned compiler omits cleanup for some helper-returned optional `Arc` temporaries. Successful temporary upgrades are therefore explicitly scoped with `defer { owner.drop() }`. This retains V's real Arc/Weak reference counting and prevents a liveness check from accidentally extending the lifetime. The resource destructor owns its collection state through another Arc, whose ordinary recursive cleanup releases the stored arrays, maps and mutex. The outer panel/frame also use recursive ownership cleanup so all their other fields are destroyed.

## Snapshot contract

The native owner supplies current `ProjectSnapshot`, `WorktreeSnapshot`, `WorkspaceSnapshot`, `WindowSnapshot` and `ProjectPanelSettings` values. These are input data from the actual sibling APIs, not a replacement filesystem implementation.

* `WorktreeSnapshot.entries` must have the same complete traversal order as the upstream worktree snapshot. Include root identity, directory loading kind, ignored/hidden/private flags, canonical paths, metadata, and the `GitSummary` produced by the real Git traversal. Hidden entries still participate in folding and child lookup before source visibility filtering.
* Relative paths use normalized `/` separators. Absolute paths carry their actual `abs_path_style`; display and native destination helpers preserve Windows separators. The window's platform flags represent the actual host platform. Project `path_style` may differ for remote worktrees.
* `repository_paths`, `dirty_paths`, diagnostic summaries, local/remote/collaboration flags and workspace active-item state must come from their sibling APIs. `short_full_paths` contains available results of the project's short-full-path display helper, keyed by `diagnostic_key(worktree_id, path)`; an absent result uses the source helper's relative-display fallback.
* `WindowSnapshot` and `ScrollHandle` must contain actual viewport bounds, list contents height, offsets, focus state, scale factor, font size, mouse position, visible range and sticky candidate. No native text measurement is inferred from a character count. The source's approximate width **candidate** calculation is implemented locally, while native layout still measures that row.
* `file_hide_gitignore` and `file_hide_hidden` represent the optional values in the settings file being edited. They are distinct from resolved global/project settings. The toggle closures use the stored optional values with the source's `false` default, then emit a requested settings update; emitting it does not claim that a settings write succeeded.

Apply authoritative sibling updates before delivering a completion that assumes the update already happened. For example, a successful create/rename/copy reply carries `created`, while the native worktree snapshot must already expose the entry when the continuation looks it up to open it or expand its ancestors. For a moved folded directory, the refresh continuation resolves the new entry's current worktree before requesting the leaf refresh.

The small deterministic sibling helpers for relative paths, severity filtering and missing parent directories were checked against `crates/path/src/rel_path.rs`, `crates/path/src/path.rs`, `crates/project/src/project_settings.rs` and `crates/project_panel/src/undo.rs` at the same commit. Validation uses the strict `RelPath::from_unix_str` behavior; confirmation uses normalizing `RelPath::new` behavior. Missing parents are captured synchronously before the rename and recorded shallowest-first before the rename change, preserving undo order. Diagnostic range bounds use the sibling severity ordering: the default minimum is hint and maximum is error.

## Synchronous adapters

Every `NativeHost` callback defaults to a descriptive error. Production callers must install actual sibling implementations where the feature is used.

| Callback | Required native behavior |
| --- | --- |
| `compare_paths` | `util::paths::compare_rel_paths_by` for both entries' paths/file kinds and the supplied mode/order |
| `file_icon` | Actual `FileIcons` file icon lookup, including the filename being edited |
| `folder_indicators` | Actual folder icon/chevron selection for the requested indicator setting and expansion state |
| `diagnostic_mark` | Actual diagnostic glyph and theme color for severity and placement |
| `git_label_color` | Actual Git/ignored/marked label color selection |
| `markdown_path` | `MarkdownPreviewView::is_markdown_path`, including language-registry behavior |
| `svg_path` | `SvgPreviewView::is_svg_path` |
| `reveal_label` | The platform/remote-aware `ui::utils::reveal_in_file_manager_label` |

Source-local traversal, folding, filtering, empty-directory logic, marking, diagnostics, menu construction and sorting remain in V. The parallel source sort becomes a stable sequential merge sort using the same external comparator. Missing adapters fail explicitly; the lexical comparator and decorative icons in the test file are test fixtures only.

## Asynchronous request protocol

`PanelContext.drain_requests()` transfers pending `NativeRequest` descriptions to the host. It does not execute or complete them. Each has its own request ID, original panel/project/workspace/worktree identity, input paths/options and retained handles. An operation ID is distinct from a request ID; one operation can issue several successive requests.

1. Execute the requested real sibling/native operation. For prompts, preserve the exact message, detail and button order. For path dialogs preserve file/directory/multiple semantics. For native file work preserve the supplied source and destination worktree identities.
2. Deliver its real result with `panel.complete_request(request_id, reply, mut cx)`. Alternatively, `cx.complete` queues the result and `panel.advance` processes it. Unknown, canceled and duplicate IDs are rejected.
3. Set `failure` on errors and preserve the error classification needed by the continuation. Prompt replies require `answer`; metadata replies require the observed `boolean`; create/rename replies require `created` or `excluded_abs_path`; trash requires `trash_id`; external copy supplies `entry_ids`; path dialogs supply `paths`. An explicit empty reply is appropriate only for a real unit-returning operation, deferred callback or frame boundary.
4. Deliver results in any arrival order. V consumes a vector of source tasks in its original await order, so a later successful task does not advance selection before an earlier task resolves. Only successful operations produce undo changes. Continuation captures are removed after terminal success, failure or cancellation.
5. Process newly emitted requests until the operation finishes. Preserve asynchronous boundaries: a `defer` request completes when the native deferred callback runs; each `next_frame` completes on its own subsequent native frame. Sticky scrolling schedules **two** separate frame requests before its final one-pixel offset adjustment.

The request families cover workspace opening/splitting/previews/permalinks/history, project create/rename/copy/trash/delete/expand/refresh, filesystem metadata/directory creation, external copy, downloads, repository checkout/exclusion changes, undo/redo/recording, and native prompts. Implement each at its actual sibling boundary. Error handling, continuation branching, selection updates and undo ordering remain in the V module.

Process `NativeEffect` values in order for notifications, focus, event emission, subscription lifetime, settings writes, clipboard, cursor, scrolling, application opening, telemetry and error display. `prompt_error` uses `message` as the title and `text` as the error text; its `flag` is true when the upstream mapping supplies a custom message and suppresses the misleading retry suggestion. Disconnect/unshared errors and the specific internal oversized-file error preserve this behavior.

The source emits an open-entry event, schedules opening, then updates selection and marks regardless of the eventual result. Preserve that order. Native cancellation may not roll back filesystem work that has already happened; the host must still cancel its pending callback ownership and reject delivery to the closed V owner.

## Source tasks, observers and UI callbacks

`update_visible_entries` derives a complete new state from cloned inputs in V. It stores that result as a pending visibility generation. `finish_visible_entries(generation, mut cx)` commits only the current generation, and `flush_visible_entries` is a deterministic headless convenience. Replacing work preserves accumulated editor-focus and autoscroll flags. A canceled generation cannot overwrite a newer state. The host can arrange execution on its worker scheduler without replacing the local derivation algorithm.

Feed subscription events into `on_project_event`, `on_git_event`, `on_editor_event`, `on_file_icons_changed` and `on_settings_changed`. Advance `now_ms` and call `advance` for diagnostic debounce and hover timers. Hover expansion checks both the saved target identity and the current mouse position inside the captured bounds. The pinned source's hover-scroll closure returns after its first successful update; the V translation preserves that actual control flow and its ready task handle, despite the preceding comment describing a loop.

`init` describes nine workspace action handlers plus the separate file-history action renderer. `dispatch_workspace_action_options` preserves `Delete.skip_prompt`; the simpler wrapper uses the default payload. `workspace_file_history_callback` performs the source's focus/selection checks when installing the capture. Its returned callback reads the current selected path when invoked, without incorrectly rechecking the old installation condition.

The 41 generated actions retain their Rust names and namespace. `Delete`, `Trash`, `SelectNextDiagnostic` and `SelectPrevDiagnostic` have typed payload structs with the source defaults. The native action/Serde bridge must honor the source `deny_unknown_fields` declarations and the diagnostic filter's untagged single-severity/range schema; the actual action methods accept the typed values. `dispatch_action` also supports sibling editor, workspace and Git actions used by this source.

`render` builds a structured `Element` tree with styles, theme roles, properties and typed callbacks. The host materializes it through GPUI/UI, preserving child order, IDs, action context, tooltip timing, event propagation, sticky placement and list/scrollbar geometry. It must not infer callback behavior from label text. Invoke the saved `Callback` through `invoke_callback` with an actual `UiEvent`; callback identities are checked before mutating the canonical panel. Source mouse/keyboard/range-selection/drop/drag logic executes in V. Native painting, icon rasterization, context-menu focus plumbing and sibling widgets remain native responsibilities.

## Headless example and validation

`projectpanel.example_summary()` creates an owned context and empty project/workspace, registers handlers, creates a panel, leaves a real deferred preload request pending and releases the owner. It performs no real filesystem or GUI operation. Its result is:

```text
project_panel: 7 subscriptions; 1 native task pending before release; 0 pending after cleanup
```

Use the pinned V revision `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76` with the compiler patches recorded in `docs/toolchain.json`, including the upstream Drop-receiver borrow-scope fix. Both checking and native compilation require `-ownership -enable-globals -nocache -no-parallel`. The test script compiles each `_test.v` directly and runs the native executable; it does not use the `v test` driver.

```sh
python3 scripts/record_project_panel_translation.py /path/to/exact/project_panel.rs
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -check projectpanel
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -shared -o build/projectpanel.so projectpanel
V_COMPILER="$V_COMPILER" bash scripts/test_projectpanel.sh
```

The original 16 focused regression cases exercise stale visibility generations and deep snapshots; ancestor diagnostics versus file badges and severity bounds; folded/disjoint selections; ordered transfer replies and partial failures; trash prompts and successful-only undo; validation and pending create results; context-menu focus and sticky geometry; hover target/cursor cleanup; frame retention and the two-frame continuation; removal prompt truncation; relative/native path behavior and collision state; rename parent-directory ordering; vanished-worktree iteration and render rollback; native open-error prompt classification; duplicate external paths with retained scopes and cancellation; and settings-file/action-renderer capture semantics. Native fixtures remain confined to the test file. The completed native build and validation record are in `project_panel_validation.json`.

Eight additional ownership regressions check native destruction on panel scope exit, destruction when both context and panel leave scope without a drain, destruction after the context has already disappeared, explicit release followed by automatic destruction, final render-frame capture release, rejection of a stale callback after numeric ID reuse, shared selection storage with independent drag output, and native cancellation before captured-resource release. All 24 cases run as native ownership-enabled executables. The scope tests count actual synchronous lifecycle bridge calls; they do not infer destruction from manual cleanup bookkeeping.

The focused suite also passes AddressSanitizer with `-gc none` and leak detection disabled. This validates automatic destruction without relying on the collector to mask invalid accesses. The folded-directory display-name helper borrows its inputs and returns an owned string, keeping entry paths valid across label calculation and subsequent traversal.
