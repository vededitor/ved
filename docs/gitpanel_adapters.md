# Git panel translation and adapter contracts

This module translates the production prefix of `crates/git_ui/src/git_panel.rs`
at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, the fifth entry in
`top 200.txt`. The source has 329 production function entries, including two
conditional implementations of `potential_co_authors`; the V method selects
the corresponding behavior through `PanelContext.call_enabled`. The four
test-only helpers and the inline test module are excluded, following the
ranking file's declared scope.

The complete source-to-symbol inventory is in `gitpanel_translation_map.json`.
`gitpanel_comment_preservation.json` indexes all 280 production-prefix comments
in `gitpanel/source_comments.v`; adapted explanations also accompany the code.
The source Git blob was verified as
`5dd4210f543af1d7e7083c464b4c4df46c46268e` before translation.

## Ownership

Build with `-ownership -enable-globals -nocache` and the compiler pinned in
`toolchain.json`. The module requires ownership mode at compile time. The
additional globals flag is shared with the existing repository modules.

Rust-owned strings, vectors, maps, enum payloads and closure captures become
owning V values. Read receivers use `&Type`; mutation uses `mut Type`. Records
that need independent retained snapshots implement `IClone`, and the code
explicitly clones those snapshots. Source enum payloads are represented by
tagged records. Tree nodes live in an owned arena; child indices preserve the
tree topology without unsafe pointers. The tree-state accessors return actual
borrowed references to the corresponding state.

An owning optional field needs special care: an `if value := receiver.field`
through a mutable receiver can take the value in V ownership mode. Source
`as_ref` or `clone` reads therefore go through immutable snapshot helpers.
Runtime regressions check repeated operations, because a legal ownership move
can still change the intended application behavior. No unsafe blocks or flags
disable ownership checks in this module.

Repository, workspace and editor references from other modules are represented
by stable identities and supplied snapshots. They are not independent live Git
implementations. `Editor.id`, `Editor.buffer_id`, and `Editor.focus_handle`
remain distinct identities. `PanelContext.focused_ancestor_handles` supplies
the ancestry needed for GPUI's `contains_focused` behavior.

## Host boundary

`PanelContext.effects` records external requests. Each request has an ID,
operation kind, relevant repository/workspace identities and owned input data.
`project_paths` retains worktree identity separately from the path string.
Metadata records settings, flags and rendering parameters that belong to an
external API.

A host must execute or reject these requests, supply updated snapshots and
invoke the appropriate completion. Creating a request does not mark a Git,
filesystem, editor, transport or GUI operation successful. A missing response
stays pending. A missing provider URL adapter returns an explicit error.

Consume each request once. Honor cancelled request records and cancellation
effects, including cancellation after a request has already started. Keep
requests routed to their originating panel/context, since IDs are allocated by
that context. Deliver notifications from the source subscriptions to the
translated handlers rather than reimplementing their decisions in the host.

Update `Project.repositories` and `active_repository_id` when the Git store
changes. The panel's update functions refresh its active snapshot from that
project. History events similarly require the corresponding repository's
history and commit caches to contain the supplied results. Paths in repository
snapshots use the source's normalized repository-relative representation;
display conversion handles POSIX and Windows styles separately.

| External dependency | Required host behavior |
| --- | --- |
| Repository/Git store | Supply status, pending-operation, branch, remote, commit, history, access and stash snapshots; perform requested Git operations |
| Filesystem/project | Open/reload buffers, resolve worktree paths, read project rules, trash files and initialize repositories |
| Editor/MultiBuffer | Supply actual commit-buffer identity and text; perform language-aware rewrap with the captured options |
| GPUI/workspace | Render element trees, maintain focus and subscriptions, handle dialogs, open files/diffs/commits, deliver actions |
| Settings/database | Apply settings mutations, load saved panel state and write serialized drafts after the translated throttle completion |
| Language models | Supply provider/model/authentication snapshots, perform authentication, open completion streams and deliver chunks/errors |
| Collaboration | Supply room participants, users, collaborator committers and write permissions |
| Git hosting/remote output | Supply parsed remotes, exact provider-generated pull-request URLs, and formatted remote-output styles |
| Sibling branch-mode module | Supply `BranchBase`/branch-list snapshots and handle the explicit methods in `branch_support.v` |

`support.v` contains the external data contracts and the small status/path
predicates needed by this file. Their behavior was checked against the pinned
`git/src/status.rs` and `project/src/git_store/pending_op.rs`. A pending operation's
`finished` flag mirrors Rust's `Finished | Skipped`; the `skipped` flag preserves
the distinction used by the staged/staging predicates. Errored operations are
not used to predict checkbox state.

## Asynchronous continuations

The Rust runtime and `async move` closures become typed retained continuation
records. Their branching, error handling and sequencing remain executable V.

| Operation | Completion contract |
| --- | --- |
| Panel loading | `GitPanel.load` returns `PendingPanelLoad`; `complete_load` applies the saved state or logs a read/decoding error and uses defaults. A released workspace cannot be resumed. |
| Deferred entry refresh | Deliver `complete_visible_entries_update` with the timer request ID. Replaced timers are ignored. |
| Commit-buffer/template loading | Deliver `complete_commit_buffer` or `fail_commit_buffer`, and `complete_commit_template`. Generation and repository checks keep old responses from replacing a newer buffer. Templates wait for buffer attachment, and saved drafts restore once. |
| Serialization | Deliver `complete_serialization` after the requested delay. It resolves the current workspace key locally and emits the database write with the captured payload. |
| Local committer | Deliver `complete_local_committer` with its request ID and committer snapshot. |
| Stage/unstage | Deliver `complete_stage` with the result and optional fresh repository snapshot. Counts and error feedback are updated locally. |
| Discard/restore | Deliver `complete_discard_prompt`; checkout proceeds through `complete_checkout_buffers` and `complete_checkout_part`. Both HEAD/index jobs settle before the first error in source order is reported. Successful checkout emits `buffer.read_dirty_states`; deliver fresh states for every retained buffer through `complete_checkout_dirty_states`, which selects dirty buffers for reload. |
| Trash/ignore/stash | Deliver `complete_trash_files`, `complete_ignore`, or `complete_stash`; error presentation follows the source decisions. |
| Commit | Rewrap completes through `complete_commit_rewrap`. If necessary, staging completes through `complete_commit`, which then dispatches the commit. A commit completion clears the draft and skip-hooks state only on success. |
| Uncommit | The pushed-commit check and prior HEAD feed `complete_pushed_check`; confirmation goes to `complete_uncommit_prompt`; reset finishes through `complete_uncommit`. |
| Fetch/pull/push | Deliver the remote-list/picker completions, then `complete_remote_operation`, or cancel with `cancel_remote_operation`. The lock remains held while a picker or Git operation is pending and is released on success, error or cancellation. |
| Generated message | Deliver diff, recent-commit and authentication results, optional rules, stream startup, chunks and stream completion using the `complete_generation_*`/`receive_generation_chunk` methods. Cancellation removes parent and child continuations; late chunks are ignored. |
| History | Feed repository cache updates into `on_history_repository_event`; `fetch_commit_history_entries` derives the display state from the supplied cache. |
| Panel toggle | Deliver `complete_panel_focus_toggle` with the external focus result. Only the Toggle action closes the panel when focus toggling returns false. |

Commit rewrap captures the repository, staging inputs and co-authors before
waiting for the external editor. The snapshot prevents a later repository
switch from mixing another repository's files into the request. Checkout uses
separate HEAD/index requests and preserves join order even when results arrive
in the opposite order. Retain the opened buffer handles until the continuation
ends. The `dirty` values supplied when opening buffers are not used to decide
reloads: the source reads their live dirty state only after checkout settles.
Deliver the subsequent dirty-state snapshot and dispatch the emitted reloads
within the same UI update. Incomplete dirty-state responses stay pending;
duplicate responses cannot reload twice. Generation gathers the three recent commits in revision
order, independently of arrival order.

## Rendering and actions

`UiElement` is a declarative element tree. Its kind, text, icon, styles, children,
disabled/selected state, action and callback data retain the source's rendering
decisions. A host still has to draw it and supply platform theme, icon and date
formatting results. This is not a native GPUI renderer.

Route panel callbacks through `GitPanel.dispatch_ui_action`. Stash modal events
go through `StashMessageModal.confirm`/`cancel`. The UI event's `data` carries
captured arguments; forward it unchanged. File/directory staging callbacks
retain the rendered entry, stage intent and write/conflict flags. History clicks
retain commit and repository identities. Keyboard and commit-button actions are
distinct: clicking the button commits without requiring editor focus, while the
keyboard action uses the source focus predicate. Font actions preserve
`persist`, and discard actions preserve `skip_prompt`.

Rendering placeholders for sibling branch-mode functions are explicitly marked
as `external`; those functions live outside the requested Rust source file.
Uncommitted changes remain separate from the branch list, so staging, discarding
and committing keep targeting the correct source data.

## Verification scope

`scripts/check_translation.py` checks the complete function inventory and all
comment entries. The `*_test.v` files are new behavior regressions for the port,
not copies of Zed's inline tests. They cover ownership-sensitive repeated
operations and state transitions across the adapter boundary. The shared-library
build compiles public methods that the demonstration executable does not call.

Compilation and these tests do not establish full equivalence to Zed's GUI,
Git implementation or asynchronous runtime. Missing external modules remain the
explicit integration work described above.
