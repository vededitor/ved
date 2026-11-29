# Workspace translation and host integration

This module translates the production prefix of `crates/workspace/src/workspace.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source inventory maps every production body and interface declaration; the inline test module and five test-support helpers are excluded. Compilation uses the real V ownership checker.

## Owned state and identities

`Workspace` owns its pane, dock, project, navigation, follower, serialization, and UI state. External entity identity is carried by `u64` handles. Read-only methods borrow snapshots; mutable methods take `mut`; independent retained snapshots are cloned. `WorkspaceContext.workspaces` and `.windows` retain entities during pending asynchronous work. The integration host must refresh external snapshots before delivering events and retain the updated values after each invocation.

Source-local functions are executable V implementations. The remaining boundaries are other Zed modules: GPUI, item implementations, project/file operations, call/client transport, database/session storage, settings, notifications, and platform windows. A host request records an operation; completion data supplies its result. The module does not perform a real filesystem write, network connection, or GUI operation merely because a request was queued.

## Main continuation paths

| Operation | Host input and continuation |
| --- | --- |
| Initial local, saved, or remote workspace opening | Supply filesystem/project/database snapshots, then call `complete_workspace_open`. The existing workspace is retained while deserialization or item loads remain pending. |
| Metadata needed to choose a workspace | Deliver filesystem results through `complete_open_paths_metadata`; unknown results remain pending before the fallback window or sidebar is selected. Use `resume_open_paths_metadata` after a later workspace or item load completes. |
| Creating and opening a local file | Supply each matching request result through `complete_create_and_open_local_file`. Creation, saving, path conversion, and canonicalization retain separate stages; `resume_create_and_open_local_file` resumes after workspace/item loads. Existing regular files bypass writes. |
| Per-file loading and worktree creation | Deliver the item/worktree completion to the translated path-operation methods. `resume_open_items` revisits pending positions while preserving already completed results. |
| Restoring pane groups | Populate `PersistenceState.restored_panes` with the external pane-deserializer result. Workspace restoration merges files opened during loading, restores active state, performs registry cleanup, and schedules serialization. |
| Save and close | Deliver prompt, item-save, serialization, and close confirmations to the methods in `items_lifecycle.v` and `items.v`. Pending saves remain distinct from cancellation. |
| Quit or restart | Deliver database write results with `complete_persistence_task`, then `resume_quit_preparation`. Prepared windows are removed only after their required writes settle. |
| Follow request | Deliver `FollowResponse` through `complete_follow`. A cancelled follower is checked before installing the response. |
| Constructing a remote view | Supply the registered item implementation or call `complete_follow_view`. Deduplication, leader assignment and activation stay in the workspace port. |
| Updating a remote view | Complete the external update through `complete_follow_update` before draining the next queued leader update. |
| Following the agent | Refresh `Project.agent_location`, invoke `handle_agent_location_changed`, and supply an externally built view through `complete_agent_view` when needed. |
| Cloning an item into another pane | Deliver the external clone through `complete_clone_active_item`; a destination that disappeared is ignored. |
| Trust prompt | Complete the database check through `complete_worktree_trust_prompt`. Generation checks prevent a dropped/replaced request from reopening the modal. |
| Inherited restrictions | Deliver the task ID and source decision through `complete_inherited_restrictions`; captured target paths survive worktree switches, and database failure retains the undecided behavior. |
| Deferred picker reveal | Invoke `complete_picker_defer` after the previous modal has dismissed. |
| Deferred active-workspace callback | Invoke `complete_deferred_workspace_callback` with the task ID; it resolves the window's current workspace when the deferred callback executes. |

Completion entry points are part of the translation's host contract. They must receive actual external results. Snapshot maps represent supplied host state, not discovered machine state.

## Window and UI behavior

Window title and edited-indicator writes are gated by the active workspace identity. Activation explicitly refreshes the shared window even when the activating workspace's local caches have not changed. Title formatting retains conditional placeholders, separators, fallback, branch/remote lookups, and sharing markers.

`Workspace.render` produces an owned `Element` tree. It represents the four bottom-dock arrangements, centered padding, retained closed docks, zoom overlays, notification views, title toolbar, status bar, and toast layer. Event entry points preserve titlebar arrow handling, notification invalidation, bounds changes, drag resizing, and serialization scheduling. Region navigation separates landmark wrappers from interactive content so screen-reader behavior remains conditional.

Client decoration functions compute corner radii, tiling exclusions, insets, border/shadow properties, resize regions, cursor selection, and resize requests. The host is responsible for drawing those results and delivering mouse/layout events.

## Coverage and limits

`workspace_translation_map.json` records 393 production bodies, 30 interface contracts, and five excluded test helpers. `workspace_comment_preservation.json` locates all 544 production-prefix comment entries in V sources. Comment ledgers retain source wording and locations; nearby comments explain the V-specific state and ownership changes.

The build and source inventory checks verify that the selected production surface is represented and compiles with ownership enabled. They do not establish behavioral equivalence to Zed's complete GUI, database, collaboration service, or scheduler. No upstream tests were translated or run.
