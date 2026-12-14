# Git graph translation and native adapter contract

The `gitgraph` module translates the production prefix of `crates/git_ui/src/git_graph.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. It implements all 151 production function bodies, including the nested SHA-selection helper, and the source-local callbacks used by the graph, table, search stream, context menus, detail panel, workspace actions, and restoration task. Seven test-only helpers and the trailing test module are excluded. The complete indexed ledger preserves all 109 comments from the 5,439-line prefix, including documentation on excluded helpers.

The upstream crate explicitly declares `GPL-3.0-or-later` in `crates/git_ui/Cargo.toml`. Each V source carries that SPDX identifier. The source SHA-256 is `85115cccded365d0cbf28773e2721bfefe055a8a544a335f0fa47c67a755f2f3`.

## Public entry points

- `new_graph_data`, `GraphData.add_commits`, `LaneState.to_commit_lines`, and `CommitLine.get_first_visible_segment_idx` implement the incremental graph layout without a native backend.
- `build_changed_file_tree_entries`, `flatten_changed_file_tree`, and `compact_changed_file_directory_chain` implement changed-file hierarchy, lexical ordering, compact directory chains, and expansion masks.
- `init`, `on_new_workspace`, `render_workspace_actions`, `dispatch_workspace_action`, and `open_or_reuse_graph` implement workspace registration and opening/reusing graph items.
- `new_git_graph` constructs a view from registered native identities and authoritative repository/workspace snapshots. Its `Host` contract supplies GPUI, repository, settings, and sibling APIs.
- `GitGraph.render` produces an owned `UiElement` tree. `GitGraph.dispatch_ui`, `render_table_range`, `ChangedFilesListSnapshot.render_range`, `compute_indents`, `paint_canvas`, and `CanvasSnapshot.paint_graph_canvas` implement the callbacks represented by that tree.
- `GitGraph.advance_tasks` processes actual delivered search, commit-diff, and commit-message completions. `DeserializeTask.advance_deserialize` resumes restoration after a real initial-scan completion.
- `GitGraph.serialize`, `deserialize`, `cleanup`, `save_git_graph`, and `get_git_graph` preserve persisted state and database operations. `GraphQueryResult` represents Rust's `Result<Option<_>>` without nesting V's result/option return syntax.
- `example_summary()` constructs an empty production `GraphData` and reports its actual counters and action descriptor count. It does not synthesize repository/native completions or execute tests.

`gitstore` supplies the existing commit, diff, source/order DTOs and OID/RepoPath parsing. `devcontainer.unicode_lowercase` supplies the pinned Rust-compatible Unicode lowercase conversion, including expansions and contextual final sigma. Imports are one-way; neither existing module is modified.

## Ownership and object lifetimes

`Host.register_external` installs a real native object identity. Register the GitStore, repository entities, workspace/project entities, global database, language registry, and any existing graph items before providing snapshots that reference them. `StrongLease` is a retain obligation with a unique token, not a plain object ID. `Host.retain` and `release` emit ordered native retain/release operations. The native adapter must honor this ordering before performing subsequent native calls.

`WeakEntity` never retains an object. `upgrade` checks the registered object's lifetime and obtains a temporary strong lease. Each UI callback and asynchronous update performs its own weak upgrade. `dispatch_ui` also rejects a graph binding whose identity differs from the receiving graph. A reply from an older canceled task has a different request ID and cannot overwrite a newer selection.

`create_local_entity` owns its constructor arguments. Its retained dependency tokens are stored on `NativeObject`, and are separately described by `NativeRequest.constructor_dependencies`. They are not released when the constructor request completes. `drop_local_entity` drops local ownership; final destruction and dependency release wait until all remaining strong leases are released. This is used for the Markdown language registry and the context-menu focus handle. `attach_dependency` adds an owned constructor dependency when construction is staged.

The view owns the GitStore and its child focus/editor/table/column/scroll entities. `GitGraph.dispose` cancels retained tasks, drops context-menu and detail-message ownership, and releases these entities. Replacement of a detail message uses `drop_selected_commit_message`; a rendered Markdown element can continue to retain the old Markdown and scroll handle independently.

Rendered `UiElement.strong_dependencies` own native objects for the life of that frame. Table elements and individual row callback objects retain both focus handles captured by Rust's table closures. Header/body column elements retain their column state. Search/tooltip buttons retain the appropriate focus handles. Detail/list elements retain their scroll handles. The rendered context menu retains its actual native identity as well as its callback captures. `clone_ui_retained` creates independent retain tokens when cloning an escaping tree. Call `Host.release_ui` once for each owned rendered tree when the native renderer releases it; ordinary `.clone()` is a data snapshot and must not be treated as a new native retention owner.

Native request records carry their own `leases` for awaited repository operations, initial-scan futures, and database operations. Constructors and native futures must own all dependencies passed to them. Complete or cancel requests through `finish_request` to release their request leases. A routine native call represented by an already supplied synchronous snapshot still needs acknowledgement after its queued native operation has been serviced; it is not an artificial success completion. Observer/subscription requests remain registered until their native owner is disposed or their subscription is canceled.

## Repository snapshots and events

Populate `Host.repositories`, `store_repositories`, `workspaces`, `projects`, and the corresponding registered identities from the actual application. `RepositoryGraphSnapshot` contains the source/order pair, ordered initial commit data, OID index, loading flag, and optional error. The DTO is an owned copy of native state. `repository_graph_data` records the precise requested range and returns the available snapshot range. With no snapshot it remains loading. It does not fabricate a loaded empty graph.

Deliver store events through `GitGraph.on_store_event`. That handler filters repository IDs. `on_repository_event` filters source/order for graph events, appends only the newly requested range on count updates, resolves pending SHA selections from the repository OID index, and preserves the fully-loaded transition. Tag changes invalidate immediately; head/branch changes require scan ID greater than 1; stash changes require `All` and scan ID greater than 2.

`fetch_commit` represents the sibling repository call. Supply `CommitDataState` with either loaded commit data or its real receiver ticket. If no cache snapshot exists, a listener request remains pending under its own ticket. For a previously supplied loading receiver, deliver the completion to that receiver ID. Native repository futures own their captured backend dependencies.

A load-diff completion contains the actual `gitstore.CommitDiff` and the synchronous `language::line_diff` results required by the source callback. `NativeReply.line_diffs` has one `LineDiffResult` per file, in order, containing the exact old/new text and returned hunks. `compute_diff_stats` checks those input texts and folds every hunk's old/new lengths. Missing or mismatched sibling results produce an explicit adapter error and leave the continuation pending; they never become a successful zero-change diff. No source-local diff-stat fold is delegated to an opaque host action.

Selection preserves the source's early returns: it clears a pending SHA before returning for an already-selected row; a different row with the same selected SHA scrolls and emits without resetting details; a genuinely new SHA replaces the diff task. Message loading keeps a cached same-SHA message/task, otherwise cancels the previous receiver before handling loaded versus loading data.

## Search channel and task cancellation

A `search_commits` request contains the captured source, query, case-sensitivity flag, repository lease, and weak graph. Deliver OIDs in `NativeReply.oids`; use `closed` only when the channel actually closes, or an error when it fails. `advance_search` drains immediately available replies in source order, selects the first OID before extending its insertion-ordered match set, and notifies after the batch. End-of-stream performs a separate weak update and applies the error text style only if there are no matches.

Replacing `QueryState::Confirmed`, changing branch state to pending, or clearing the query cancels the previous task. Pending queries restart during render. Source handlers for case sensitivity, confirmation, previous/next match wraparound, focus tab stops, select-all, and cursor display are local V functions. `Host.focus_order` and `focused_handle` must be authoritative GPUI focus snapshots when invoking focus handlers.

The copied-state feedback uses the supplied monotonic `now_ms`, a two-second duration, and detached timer records. Advancing that clock and calling `advance_copy_timers` triggers the source notification phase. Clipboard/open-URL/scheduling operations are typed requests and do not claim that the external operation succeeded.

## Rendering and callback routing

`UiElement` is a declarative native UI contract. Its layout/style fields, child order, selected/disabled state, tooltip metadata, colors, callbacks, and explicit native leases are consumed by the GPUI adapter. `UiBinding` names a local dispatcher branch; it is not a host-side implementation of a source algorithm. Honor disabled controls before routing click events.

For uniform table lists, invoke `GitGraph.render_table_range(table, start, end, mut host)`. It fetches metadata outside the visible viewport, renders all four cells, computes Unicode-safe highlight ranges, and applies captured row selection/hover/context-menu state. Table row callbacks preserve center scrolling and focus; graph gutter callbacks preserve nearest scrolling and right-click behavior.

Changed-file uniform lists own `ChangedFilesListSnapshot` copies of flat/tree entries and the weak commit-view targets. Invoke `render_range` and `compute_indents` for the requested range. Flat entries retain stable status ordering, while tree entries retain sorted paths and compact directory chains. Folder callbacks use the captured expansion value, matching the Rust closure.

Canvas elements own `CanvasSnapshot` copies of rows and lines. Their paint callback computes row bands, ref connectors, three concentric node fills, and every straight/merge/checkout path segment locally. Paths are painted in sorted color order, with nodes before paths. The native adapter builds/paints the supplied path operations and ignores native path-build failures, as Rust does. `paint_canvas` records layout bounds; the ref-label layout binding records its own bounds. Ref labels use the same scroll arithmetic, prefer the checked-out ref, retain a +N submenu, and paint highlight bands before labels.

GPUI table sizing, native resizing primitives, avatar rendering, Markdown rendering, and sibling commit-context-menu/task resolution remain typed external boundaries. Supply resolved menu/task snapshots and remote provider permalink results; the module performs its own source-local parsing, branching, menu construction, and action dispatch. Relative date strings and optional custom absolute date results come from the original sibling formatter; the local fallback formats the validated timestamp with the supplied local UTC offset and the source day/month/year/hour/minute format.

## Persistence and macro preservation

`git_graph_database_migrations` contains all four source migrations, in order. `save_git_graph_sql` and `get_git_graph_sql` preserve both complete query statements and positional parameter order. The generator compares normalized SQL token sequences with the pinned Rust macro bodies. `register_git_graph_database` represents the `static_connection!` domain dependency on `WorkspaceDb`.

The eight action descriptors preserve seven `actions!` entries plus `OpenAtCommit { sha }`. The macro map also records the `Action`/`RegisterSetting` derives, database domain/migrations, static connection, and both queries. `GitGraph`'s thirty source fields are explicitly mapped, including the two task fields, native column state, bounds cells, and navigation history.

For reads, provide `database_rows` or an explicit `database_loaded_keys` absence, or a `database_failures` error. An unprovided query result is an adapter error. `save_git_graph` queues a real database write without changing the read snapshot or claiming success. `deserialize` captures a GitStore lease across the initial-scan await, checks the window and repository path after that await, creates the graph, restores selection, rejects an all-hidden column mask, applies case sensitivity, and then starts any nonempty restored query.

Hidden-column masks retain the source compatibility layout: path history uses `[0, 1, 2, 3]`; other graph layouts use `[5, 0, 1, 2, 3, 4]`. Unknown source/order values fall back to `All`/`DateOrder`, and invalid SHA/path values use the same existing parsers as `gitstore`.

## Reproducibility and checks

Run `python3 scripts/record_git_graph_translation.py /path/to/pinned/crates/git_ui/src/git_graph.rs` to regenerate the inventory, function/macro/field map, indexed comments, and source/file hashes. It refuses a different source SHA-256 and verifies coverage counts, all mapped V declarations, constructor-field coverage, and complete SQL macro text.

The module is compiled with the patched V 0.5.2 ownership compiler from the shared toolchain using `-ownership -enable-globals -nocache -no-parallel -message-limit 1000 -check -shared`. Formatting uses the separate ordinary V formatter. Native integration/build checks are coordinated by the root agent. No tests are written, translated, or run for this task.
