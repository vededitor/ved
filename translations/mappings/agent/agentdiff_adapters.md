# Agent diff panes and review coordination

This GPL-3.0-or-later module translates all **73 production functions and 13 comments** from `crates/agent_ui/src/agent_diff.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, rank 133. The cfg-gated `reviewed_thread` helper and inline Rust test module are excluded. The [translation map](agentdiff_translation_map.json) records the original owner and line for every body, including Item methods, toolbar methods and addon suffixes.

## Implemented policy

Pane deployment reuses the pane for the same thread within a workspace. New panes own their thread and editor, install the diff renderer/addon and subscriptions, and populate excerpts. Updates sort changed file paths, skip untitled buffers, update each path using its worktree-aware `PathKey`, position the first selection, fold newly added deleted files, remove obsolete excerpts and transfer focus between the empty pane and its editor. Empty rendering alone paints the editor background; hunk shadows are limited to opaque windows.

Keep and reject first query the native editor's actual intersecting hunks. Cursor advancement retains the source's inclusive-boundary lookup and second-following-hunk rule, followed by its first-earlier-hunk fallback. Keep forwards each existing buffer range; reject groups ranges by buffer, starts the external rejection tasks, combines undo records and defers the undo toast while retaining its workspace/thread owners. Hunk buttons preserve the created-file rejection restriction, point selections, previous/next navigation and expansion ordering.

The global review coordinator stores workspace/thread registrations and singleton-editor release subscriptions. Replacing the active thread preserves editor registrations. Settings changes clear review renderers across all workspaces when single-file review is disabled. Otherwise updates add diffs, install renderers/addons once, jump to the first hunk when review begins and remove only obsolete editors belonging to the affected workspace. Entry changes trigger updates only when their source entry contains diffs; stop/error variants and ignored event variants follow the Rust match.

Review actions propagate when there is no applicable active reviewing editor or live thread. Keep/reject derive the post-review state from the original snapshot, as the source does. On completion the next-file search first consumes the current buffer in the changed-buffer iterator and then examines exactly the next entry; it neither wraps to the first file nor skips a duplicate current buffer. The external open-path task remains pending until its adapter completes.

Toolbar placement, spinner/empty/editor/pane branches, focus-before-deferred-dispatch ordering, hunk navigation and the optional review-all-files action are local. The intentionally empty `pane_focus_update` remains empty. Item delegation, tab labels/tooltips, scalar-character truncation at 20 Unicode characters, searchable editor ownership, splitting and source-unreachable `save_as` are explicit. `act_as_type` retains the real pane owner for the self case; other native entity projections must carry owning native handles.

## Ownership

Editors, buffers, threads, panes, workspaces and the global coordinator are real `sync.arc.Arc` owners. Cross-workspace and observer relationships use `Weak`; no raw pointer is used as an entity owner. Mutable payloads live in `Shared[T]`: an Arc-backed cell with a concrete owned native mutex. Readers receive owned deep snapshots, and replacement takes ownership of the new payload. The narrowly scoped unsafe mutation is protected by a live Arc and the mutex; no reference into a mutable payload escapes its lock.

The concrete `SharedMutex` destructor releases the native mutex, and the `Shared` destructor calls its Arc's `.drop()` directly. Registry snapshots explicitly clone nested Arc/Weak handles and subscription owners. Native subscriptions and jobs are unique `Lease` payloads held by Arc owners where snapshots need to retain them; their destructor invokes the supplied release callback and frees the token. Default adapters cannot fabricate a successful lease.

Optional weak references, owned path/title fields and native task/entity results use empty-or-singleton owned arrays where the current compiler's bare optional aggregate projection does not preserve payload ownership. Adapters supply at most one value in these fields. The public Item path getter still returns an owned optional project path. Returned render descriptions, path keys, project paths, titles, navigation payloads, undo records and event results own their storage. Task polling borrows queue entries by index so reading an Arc payload does not create an unreleased loop-local owner. `service_name['a]` borrows the real backend Arc payload for the pane's lifetime. Fixtures check an actual API move, a local-owner escape and native positive use.

## Explicit external boundaries

`Backend` represents the still-missing GPUI/editor, multi-buffer, ActionLog, settings, workspace and executor services. Its callbacks cover native operation dispatch/results, subscription creation, exact anchor-aware hunk queries, excerpt merging/context expansion, rejection tasks and task polling. All disconnected callbacks return an unavailable error. Source methods without an error return record adapter failures in `Runtime.errors`; they do not report a successful remote save or task completion.

The V entity payloads are owning projections of those services. Connected adapters must keep their live editor/ActionLog snapshots synchronized when native operations change hunks or buffers. `ExcerptResult` is the complete resulting excerpt/hunk snapshot, and the update request includes the preceding excerpt projection. Production hunk intersection and excerpt merging are not replaced with the simplified fixture algorithms. `PathKey` retains its optional sort prefix plus relative path, and `ProjectPath` retains its worktree identity.

`Runtime` supplies current settings/theme values and the caller's event-loop state. Deferred actions and executor jobs retain their owners; `run_deferred`, `run_deferred_registration` and `poll_tasks` expose the source continuation boundaries explicitly. A pending task stays in the queue. The native bridge connects widget/layout realization, FocusHandle/action dispatch, full event/AnyEntity conversions, navigation/history, save/reload and project-item interfaces; those services are not claimed to be a complete editor implementation.

## Verification

The module gate includes every declaration under `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`, followed by ASan/UBSan behavior runs and both negative and native positive ownership controls. Focused groups exercise hunk/cursor boundaries, grouped undo and asynchronous jobs, excerpt sorting/folding/focus, pane reuse, multi-workspace review state, thread replacement and editor release, post-review navigation, toolbar/hunk actions, forwarded item methods and real Arc/lease/shared-payload destruction. Test-only `fixture.h` supplies independent counters; it is not part of the production adapters.

```sh
python3 scripts/audit_top200_batch_115_149.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module agentdiff
python3 scripts/validate_top200_batch_115_149.py --module agentdiff --sanitizers
```

The validation record stores the actual compiler revision and module fingerprint. These gates cover the translated file and explicit adapter contracts, not the complete upstream GPUI application.
