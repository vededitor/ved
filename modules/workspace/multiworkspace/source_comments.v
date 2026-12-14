// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger for the pinned multi_workspace.rs.
// The corresponding local policies are implemented in the neighboring V files.
module multiworkspace

// Rust source line 38
// Toggles the workspace switcher sidebar.

// Rust source line 40
// Closes the workspace sidebar.

// Rust source line 42
// Moves focus to or from the workspace sidebar without closing it.

// Rust source line 44
// Activates the next project in the sidebar.

// Rust source line 46
// Activates the previous project in the sidebar.

// Rust source line 48
// Moves the active project up in the sidebar.

// Rust source line 50
// Moves the active project down in the sidebar.

// Rust source line 52
// Activates the next thread in sidebar order.

// Rust source line 54
// Activates the previous thread in sidebar order.

// Rust source line 56
// Creates a new thread in the current workspace.

// Rust source line 58
// Moves the active project to a new window.

// Rust source line 130
// Whether the sidebar still lists, under the old group, saved threads or terminals that do not move with the re-keyed workspace.

// Rust source line 139
// Makes focus reset back to the search editor upon toggling the sidebar from outside

// Rust source line 141
// Opens or cycles the thread switcher popup.

// Rust source line 150
// Activates the next or previous project.

// Rust source line 153
// Activates the next or previous thread in sidebar order.

// Rust source line 156
// Return an opaque JSON blob of sidebar-specific state to persist.

// Rust source line 161
// Restore sidebar state from a previously-serialized blob.

// Rust source line 320
// One row per workspace held by this window. The displayed workspace is

// Rust source line 321
// always one of these rows. `pinned` records whether the workspace survives

// Rust source line 322
// being navigated away from; `activated_at` records when it was last

// Rust source line 323
// displayed.

// Rust source line 334
// Source of truth for which workspace is presented in this window, shared

// Rust source line 335
// with each member `Workspace` so they can tell whether they own the

// Rust source line 336
// platform window's title and edited indicator. This only exists to prevent

// Rust source line 337
// Workspaces from having to read their parent MultiWorkspace to check

// Rust source line 338
// chrome ownership, as that might cause a double lease. Kept in sync with

// Rust source line 339
// `active_workspace`.

// Rust source line 437
// Shows the which-key popup for the pending key sequence. It is drawn above the modal layer

// Rust source line 438
// instead of in it, so the chord can still complete in an open modal.

// Rust source line 440
// Which-key clears the popup on every keystroke that leaves no pending input, and

// Rust source line 441
// observers of this entity, like the agent panel's terminal notification, react to notify.

// Rust source line 539
// Restores the sidebar to open state from persisted session data without

// Rust source line 540
// firing a telemetry event, since this is not a user-initiated action.

// Rust source line 678
// The Project already emitted WorktreePathsChanged which the

// Rust source line 679
// sidebar handles for thread migration.

// Rust source line 707
// The displayed workspace is the most recently activated row.

// Rust source line 717
// Ensures a project group exists for `key`, creating one if needed.

// Rust source line 736
// Transitions a project group from `old_key` to `new_key`.

// Rust source line 737
//

// Rust source line 738
// On collision (both keys have groups), the active workspace's

// Rust source line 739
// Re-keys a project group from `old_key` to `new_key`, handling

// Rust source line 740
// collisions. When two groups collide, the active workspace's

// Rust source line 741
// group always wins. Otherwise the old key's state is preserved

// Rust source line 742
// — it represents the group the user or system just acted on.

// Rust source line 743
// The losing group is removed, and the winner is re-keyed in

// Rust source line 744
// place to preserve sidebar order.

// Rust source line 768
// If another retained workspace still has the old key (e.g. a

// Rust source line 769
// linked worktree workspace), re-create the old group so it

// Rust source line 770
// remains reachable in the sidebar.

// Rust source line 815
// Ensures `workspace` has a row in `held`, registering it on first

// Rust source line 816
// insert, and returns the row's index.

// Rust source line 835
// Pins the row so the workspace survives navigating away, recording

// Rust source line 836
// `group` as the project group it was pinned under. No-op if already

// Rust source line 837
// pinned.

// Rust source line 1052
// The active workspace can remain unpinned while the sidebar is

// Rust source line 1053
// closed. Pin it first: this puts it in the removal set below, and

// Rust source line 1054
// stops `activate` from pinning it while switching to the

// Rust source line 1055
// replacement, which would recreate the project group row this

// Rust source line 1056
// function just deleted.

// Rust source line 1084
// Returns the nearest retained workspace outside the project group at

// Rust source line 1085
// `group_index`.

// Rust source line 1086
//

// Rust source line 1087
// Searches project groups by increasing distance, preferring the following

// Rust source line 1088
// group over the preceding group at equal distances. Within each group,

// Rust source line 1089
// prefers its last active workspace before falling back to any retained

// Rust source line 1090
// workspace. Workspaces in `excluded_workspaces` are ignored by both

// Rust source line 1091
// lookups.

// Rust source line 1092
//

// Rust source line 1093
// The `group_index` must identify a project group that is still present in

// Rust source line 1094
// [`Self::project_groups`].

// Rust source line 1095
// The keys of the other project groups, nearest first, preferring the

// Rust source line 1096
// following group over the preceding group at equal distances. Without an

// Rust source line 1097
// index, every group key in display order.

// Rust source line 1127
// Goes through sqlite: serialize -> close -> open new window

// Rust source line 1128
// This avoids issues with pending tasks having the wrong window

// Rust source line 1172
// Finds an existing workspace whose root paths and host exactly match.

// Rust source line 1188
// Finds an existing workspace whose paths match, or creates a new one.

// Rust source line 1189
//

// Rust source line 1190
// For local projects (`host` is `None`), this delegates to

// Rust source line 1191
// [`Self::find_or_create_local_workspace`]. For remote projects, it

// Rust source line 1192
// tries an exact path match and, if no existing workspace is found,

// Rust source line 1193
// calls `connect_remote` to establish a connection and creates a new

// Rust source line 1194
// remote workspace.

// Rust source line 1195
//

// Rust source line 1196
// The `connect_remote` closure is responsible for any user-facing

// Rust source line 1197
// connection UI (e.g. password prompts). It receives the connection

// Rust source line 1198
// options and should return a [`Task`] that resolves to the

// Rust source line 1199
// [`RemoteClient`] session, or `None` if the connection was

// Rust source line 1200
// cancelled.

// Rust source line 1268
// `resolve_abs_path` returns `None` for both "definitely

// Rust source line 1269
// absent" and transport errors (it swallows the error via

// Rust source line 1270
// `log_err`). This is a weaker guarantee than the local

// Rust source line 1271
// `Ok(None)` check, but it matches how the rest of the

// Rust source line 1272
// codebase consumes this API.

// Rust source line 1307
// Finds an existing workspace in this multi-workspace whose paths match,

// Rust source line 1308
// or creates a new one (deserializing its saved state from the database).

// Rust source line 1309
// Never searches other windows or matches workspaces with a superset of

// Rust source line 1310
// the requested paths.

// Rust source line 1349
// Only fall back when every path is definitely absent; real

// Rust source line 1350
// filesystem errors should not be treated as "missing".

// Rust source line 1354
// Ok(None) means the path is definitely absent

// Rust source line 1410
// Adds a workspace to this window as persistent without changing which

// Rust source line 1411
// workspace is active. Unlike `activate()`, this always inserts into the

// Rust source line 1412
// persistent list regardless of sidebar state — it's used for system-

// Rust source line 1413
// initiated additions like deserialization and worktree discovery.

// Rust source line 1428
// Ensures the workspace is in the multiworkspace and makes it the active one.

// Rust source line 1457
// Publish the new active workspace before anyone reads the shared cell

// Rust source line 1458
// to decide who owns the window chrome.

// Rust source line 1473
// The platform window is shared across all workspaces in this window.

// Rust source line 1474
// The previously-active workspace left the title and edited indicator

// Rust source line 1475
// reflecting its own state, so re-apply them from the newly-active

// Rust source line 1476
// workspace (which is now the chrome owner per `owns_window_chrome`).

// Rust source line 1487
// Promotes the currently active workspace to persistent if it is

// Rust source line 1488
// transient, so it is retained across workspace switches even when

// Rust source line 1489
// the sidebar is closed. No-op if the workspace is already persistent.

// Rust source line 1501
// Collapses to a single workspace, discarding all groups.

// Rust source line 1502
// Used when multi-workspace is disabled by settings.

// Rust source line 1522
// Detaches a workspace: clears session state, DB binding, cached

// Rust source line 1523
// group key, and emits `WorkspaceRemoved`. The DB row is preserved

// Rust source line 1524
// so the workspace still appears in the recent-projects list.

// Rust source line 1594
// Used by the quit handler to ensure pending DB writes

// Rust source line 1595
// complete before the process exits.

// Rust source line 1651
// used in a test

// Rust source line 1810
// Assigns random database IDs to all retained workspaces, flushes

// Rust source line 1811
// workspace serialization (SQLite) and multi-workspace state (KVP),

// Rust source line 1812
// and writes session bindings so the serialized data can be read

// Rust source line 1813
// back by `last_session_workspace_locations` +

// Rust source line 1814
// `read_serialized_multi_workspaces`.

// Rust source line 1849
// The best replacement candidate within one project group: its most

// Rust source line 1850
// recently displayed member, else its first pinned member, skipping

// Rust source line 1851
// `excluding` and disconnected projects.

// Rust source line 1874
// Removes one or more workspaces from this multi-workspace.

// Rust source line 1875
//

// Rust source line 1876
// Every workspace is first asked for consent (save prompts); no state

// Rust source line 1877
// changes until all consent. The rows are then deleted and, when the

// Rust source line 1878
// displayed workspace was among them, a replacement is chosen from what

// Rust source line 1879
// remains: another workspace in the same project, then a workspace in the

// Rust source line 1880
// nearest neighboring project, then an empty workspace. When the intent is

// Rust source line 1881
// `KeepProject` and the project has no other workspace, its root worktrees

// Rust source line 1882
// are reopened afterwards; the same applies to the adjacent local project

// Rust source line 1883
// when nothing at all remains.

// Rust source line 1884
//

// Rust source line 1885
// Returns `true` if any workspaces were actually removed.

// Rust source line 1902
// Record the neighborhood of the project as the user sees it now:

// Rust source line 1903
// callers like `remove_project_group` delete the project row itself

// Rust source line 1904
// before the removal task runs.

// Rust source line 1922
// Consent phase: run the standard close lifecycle for every

// Rust source line 1923
// workspace being removed. Prompts only; no state changes.

// Rust source line 1936
// Edit phase: one synchronous update. Delete the rows, then pick

// Rust source line 1937
// the replacement from the rows that actually remain.

// Rust source line 1942
// wait for should_continue to be true before removing project groups

// Rust source line 2022
// Prompting switched the display away from where the user

// Rust source line 2023
// was; go back.

// Rust source line 2385
// Above the sidebar overlay, since a chord can be pending inside it too.
