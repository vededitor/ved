// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed sidebar; see docs/sidebar_upstream.json.
module sidebar

// Exact source comments, including docs and production logic notes.
// Executable translations retain their logic in the mapped functions.

// sidebar.rs:L94:C001
// /// Creates a new thread in the currently selected or active project group.

// sidebar.rs:L96:C002
// /// Toggles between the thread list and the thread history.

// sidebar.rs:L104:C003
// /// Dumps multi-workspace state (projects, worktrees, active threads) into a new buffer.

// sidebar.rs:L127:C004
// /// Whether `width` came from the user dragging the divider.

// sidebar.rs:L128:C005
// ///

// sidebar.rs:L129:C006
// /// Legacy state recorded every width without this flag. A width other than

// sidebar.rs:L130:C007
// /// the old default of 300 pixels still identifies a manual resize. Only

// sidebar.rs:L131:C008
// /// that ambiguous default falls back to `agent.threads_sidebar.default_width`.

// sidebar.rs:L154:C009
// /// Stable remote identifier, used for matching when thread_id

// sidebar.rs:L155:C010
// /// differs (e.g. after cross-window activation creates a new

// sidebar.rs:L156:C011
// /// local ThreadId).

// sidebar.rs:L223:C012
// /// The paths this entry uses (may point to linked worktrees).

// sidebar.rs:L225:C013
// /// The project group this entry belongs to.

// sidebar.rs:L230:C014
// /// If the title begins with a decorative prefix (such as a leading emoji,

// sidebar.rs:L231:C015
// /// spinner glyph, or symbol the agent prefixed the title with), splits that

// sidebar.rs:L232:C016
// /// prefix off so a single representative glyph can be displayed in place of the

// sidebar.rs:L233:C017
// /// entry's icon.

// sidebar.rs:L260:C018
// /// Picks a single glyph to render as the icon from a detected title prefix.

// sidebar.rs:L261:C019
// ///

// sidebar.rs:L262:C020
// /// We only ever show one glyph, so this makes a best effort to choose a

// sidebar.rs:L263:C021
// /// meaningful one by glancing at the leading characters of the prefix:

// sidebar.rs:L264:C022
// /// runs of `.` are condensed into a single ellipsis, surrounding ASCII brackets

// sidebar.rs:L265:C023
// /// are stripped (so `[!]` yields `!`), and a leading run of the same character

// sidebar.rs:L266:C024
// /// is collapsed (so `>>>` yields `>`). The result is the first grapheme cluster

// sidebar.rs:L267:C025
// /// of whatever remains, keeping multi-codepoint emoji intact.

// sidebar.rs:L274:C026
// // Strip a single pair of surrounding ASCII brackets, e.g. `[!]` -> `!`.

// sidebar.rs:L287:C027
// // Condense a leading run of dots (`...`) into a single ellipsis.

// sidebar.rs:L292:C028
// // Take the first grapheme cluster so multi-codepoint emoji stay intact.

// sidebar.rs:L369:C029
// /// Updates this thread entry with active thread information.

// sidebar.rs:L370:C030
// ///

// sidebar.rs:L371:C031
// /// The existing [`ThreadEntry`] was likely deserialized from the database

// sidebar.rs:L372:C032
// /// but if we have a correspond thread already loaded we want to apply the

// sidebar.rs:L373:C033
// /// live information.

// sidebar.rs:L502:C034
// /// Identity-and-layout key for a [`ListEntry`] used to preserve measured list items

// sidebar.rs:L503:C035
// /// across rebuilds. Equal shapes must render to the same height; add any new

// sidebar.rs:L504:C036
// /// height-affecting state here.

// sidebar.rs:L509:C037
// // Toggles the "No threads yet" empty-state row when not collapsed.

// sidebar.rs:L511:C038
// // Determines whether the "No threads yet" row is rendered (only shown when

// sidebar.rs:L512:C039
// // `!is_collapsed && !has_threads`).

// sidebar.rs:L529:C040
// // TODO: The mapping from workspace root paths to git repositories needs a

// sidebar.rs:L530:C041
// // unified approach across the codebase: this function, `AgentPanel::classify_worktrees`,

// sidebar.rs:L531:C042
// // thread persistence (which PathList is saved to the database), and thread

// sidebar.rs:L532:C043
// // querying (which PathList is used to read threads back). All of these need

// sidebar.rs:L533:C044
// // to agree on how repos are resolved for a given workspace, especially in

// sidebar.rs:L534:C045
// // multi-root and nested-repo configurations.

// sidebar.rs:L649:C046
// // Before both stores load, every legacy header looks unused and would be replaced.

// sidebar.rs:L786:C047
// // Enter runs an entry's handler while the menu is being updated, so dismissing it directly would panic.

// sidebar.rs:L864:C048
// // Fall back to showing the worktree name when no branch is

// sidebar.rs:L865:C049
// // known; an empty chip would be worse than a mismatched icon.

// sidebar.rs:L875:C050
// /// Shows a [`RemoteConnectionModal`] on the given workspace and establishes

// sidebar.rs:L876:C051
// /// an SSH connection. Suitable for passing to

// sidebar.rs:L877:C052
// /// [`MultiWorkspace::find_or_create_workspace`] as the `connect_remote`

// sidebar.rs:L878:C053
// /// argument.

// sidebar.rs:L888:C054
// // Per-project-group cache of the remote default branch, used to populate the

// sidebar.rs:L889:C055
// // "Create New Worktree" submenu without doing git I/O while the menu is open.

// sidebar.rs:L895:C056
// // Mirrors the behavior of the worktree picker's "Create new worktree" entries.

// sidebar.rs:L917:C057
// /// The sidebar re-derives its entire entry list from scratch on every

// sidebar.rs:L918:C058
// /// change via `update_entries` → `rebuild_contents`. Avoid adding

// sidebar.rs:L919:C059
// /// incremental or inter-event coordination state — if something can

// sidebar.rs:L920:C060
// /// be computed from the current world state, compute it in the rebuild.

// sidebar.rs:L924:C061
// /// Whether `width` came from the user rather than from

// sidebar.rs:L925:C062
// /// `agent.threads_sidebar.default_width`. Only a user-chosen width is persisted, so

// sidebar.rs:L926:C063
// /// that changing the setting is not overridden by a width the user never

// sidebar.rs:L927:C064
// /// picked. Serialization runs on many triggers besides resizing.

// sidebar.rs:L934:C065
// /// The index of the list item that currently has the keyboard focus

// sidebar.rs:L935:C066
// ///

// sidebar.rs:L936:C067
// /// Note: This is NOT the same as the active item.

// sidebar.rs:L938:C068
// /// Tracks which sidebar entry is currently active (highlighted).

// sidebar.rs:L942:C069
// /// Threads in the database-backed regeneration path need their own loading

// sidebar.rs:L943:C070
// /// state because they do not have a live `agent::Thread` to report it.

// sidebar.rs:L945:C071
// /// Starting a rename must seed the current title into the title editor,

// sidebar.rs:L946:C072
// /// so this prevents that BufferEdited event from being interpreted as user input.

// sidebar.rs:L949:C073
// /// Updated only in response to explicit user actions (clicking a

// sidebar.rs:L950:C074
// /// thread, confirming in the thread switcher, etc.) — never from

// sidebar.rs:L951:C075
// /// background data changes. Used to sort the thread switcher popup.

// sidebar.rs:L957:C076
// /// Persists live thread statuses across rebuilds so that Running→Completed

// sidebar.rs:L958:C077
// /// transitions can be detected even when the group is collapsed (and

// sidebar.rs:L959:C078
// /// thread entries are not present in the list).

// sidebar.rs:L961:C079
// /// Remembers whether each draft last rendered as empty or with content so

// sidebar.rs:L962:C080
// /// that when a draft that was empty gains content again, we refresh

// sidebar.rs:L963:C081
// /// its interaction time.

// sidebar.rs:L974:C082
// /// For the thread import banners, if there is just one we show "Import

// sidebar.rs:L975:C083
// /// Threads" but if we are showing both the external agents and other

// sidebar.rs:L976:C084
// /// channels import banners then we change the text to disambiguate the

// sidebar.rs:L977:C085
// /// buttons. This field tracks whether we were using verbose labels so they

// sidebar.rs:L978:C086
// /// can stay stable after dismissing one of the banners.

// sidebar.rs:L980:C087
// /// Display names of other release channels that have threads available to

// sidebar.rs:L981:C088
// /// import.

// sidebar.rs:L1361:C089
// /// When switching workspaces, the active panel may still be showing

// sidebar.rs:L1362:C090
// /// a thread that was archived from a different workspace. In that

// sidebar.rs:L1363:C091
// /// case, create a fresh draft so the panel has valid content and

// sidebar.rs:L1364:C092
// /// `active_entry` can point at it.

// sidebar.rs:L1384:C093
// /// Syncs `active_entry` from the agent panel's current state.

// sidebar.rs:L1385:C094
// /// Called from `ActiveViewChanged` — the panel has settled into its

// sidebar.rs:L1386:C095
// /// new view, so we can safely read it without race conditions.

// sidebar.rs:L1387:C096
// ///

// sidebar.rs:L1388:C097
// /// Also resolves `pending_thread_activation` when the panel's

// sidebar.rs:L1389:C098
// /// active thread matches the pending activation.

// sidebar.rs:L1395:C099
// // Only sync when the event comes from the active workspace's panel.

// sidebar.rs:L1423:C100
// // Pending activation not yet resolved — keep current active_entry.

// sidebar.rs:L1476:C101
// /// Opens a new workspace for a group that has no open workspaces.

// sidebar.rs:L1556:C102
// /// Rebuilds the sidebar contents from current workspace and thread state.

// sidebar.rs:L1557:C103
// ///

// sidebar.rs:L1558:C104
// /// Iterates [`MultiWorkspace::project_group_keys`] to determine project

// sidebar.rs:L1559:C105
// /// groups, then populates thread entries from the metadata store and

// sidebar.rs:L1560:C106
// /// merges live thread info from active agent panels.

// sidebar.rs:L1561:C107
// ///

// sidebar.rs:L1562:C108
// /// Aim for a single forward pass over workspaces and threads plus an

// sidebar.rs:L1563:C109
// /// O(T log T) sort. Avoid adding extra scans over the data.

// sidebar.rs:L1564:C110
// ///

// sidebar.rs:L1565:C111
// /// Properties:

// sidebar.rs:L1566:C112
// ///

// sidebar.rs:L1567:C113
// /// - Should always show every workspace in the multiworkspace

// sidebar.rs:L1568:C114
// ///     - If you have no threads, and two workspaces for the worktree and the main workspace, make sure at least one is shown

// sidebar.rs:L1569:C115
// /// - Should always show every thread, associated with each workspace in the multiworkspace

// sidebar.rs:L1570:C116
// /// - After every build_contents, our "active" state should exactly match the current workspace's, current agent panel's current thread.

// sidebar.rs:L1779:C117
// // Collect live thread infos from all workspaces in this group.

// sidebar.rs:L1797:C118
// // Start drafts as `WithContent`; the post-processing

// sidebar.rs:L1798:C119
// // pass below downgrades them to `Empty` if no draft

// sidebar.rs:L1799:C120
// // label can be derived.

// sidebar.rs:L1817:C121
// // Main code path: one query per group via main_worktree_paths.

// sidebar.rs:L1818:C122
// // The main_worktree_paths column is set on all new threads and

// sidebar.rs:L1819:C123
// // points to the group's canonical paths regardless of which

// sidebar.rs:L1820:C124
// // linked worktree the thread was opened in.

// sidebar.rs:L1833:C125
// // Legacy threads did not have `main_worktree_paths` populated, so they

// sidebar.rs:L1834:C126
// // must be queried by their `folder_paths`.

// sidebar.rs:L1836:C127
// // Load any legacy threads for the main worktrees of this project group.

// sidebar.rs:L1849:C128
// // Also surface any thread whose `folder_paths` equals

// sidebar.rs:L1850:C129
// // one of this group's open workspaces' root paths.

// sidebar.rs:L1851:C130
// // The three lookups above can all miss when the

// sidebar.rs:L1852:C131
// // thread's stored `main_worktree_paths` disagree with

// sidebar.rs:L1853:C132
// // the group key (for example, a stale row whose main

// sidebar.rs:L1854:C133
// // paths equal its folder paths for a linked-worktree

// sidebar.rs:L1855:C134
// // workspace). The thread will be rewritten into the

// sidebar.rs:L1856:C135
// // correct shape the next time `handle_conversation_event`

// sidebar.rs:L1857:C136
// // fires, but until then the sidebar should still show

// sidebar.rs:L1858:C137
// // it under the group whose workspace it actually

// sidebar.rs:L1859:C138
// // belongs to.

// sidebar.rs:L1880:C139
// // Load any legacy threads for any single linked worktree of this project group.

// sidebar.rs:L1916:C140
// // Keep empty drafts only while their thread is active; preserve

// sidebar.rs:L1917:C141
// // drafts with content because they hold user-typed state.

// sidebar.rs:L1933:C142
// // Build a lookup from live_infos and compute running/waiting

// sidebar.rs:L1934:C143
// // counts in a single pass.

// sidebar.rs:L1947:C144
// // Merge live info into threads and update notification state

// sidebar.rs:L1948:C145
// // in a single pass.

// sidebar.rs:L1995:C146
// // Resolve the thread_id for this session so we can

// sidebar.rs:L1996:C147
// // track its status and detect transitions even while

// sidebar.rs:L1997:C148
// // the group is collapsed.

// sidebar.rs:L2105:C149
// // Check for notifications: threads that completed while not active.

// sidebar.rs:L2137:C150
// // When collapsed, threads aren't loaded into `threads`, so we

// sidebar.rs:L2138:C151
// // query the store for thread IDs to check notifications and

// sidebar.rs:L2139:C152
// // to prevent the retain below from purging them.

// sidebar.rs:L2221:C153
// /// Rebuilds the sidebar's visible entries from already-cached state.

// sidebar.rs:L2241:C154
// // Preserve measurements for unchanged entries so sticky headers do not flicker.

// sidebar.rs:L2255:C155
// /// Splices only the changed entry range, leaving unchanged item measurements intact.

// sidebar.rs:L2305:C156
// /// Detects drafts that just went from empty back to having content and

// sidebar.rs:L2306:C157
// /// refreshes their interaction time to now, so a re-filled draft sorts to

// sidebar.rs:L2307:C158
// /// the top of the list instead of falling back to its original creation time.

// sidebar.rs:L2343:C159
// /// Re-establishes subscriptions to each visible draft's message editor

// sidebar.rs:L2344:C160
// /// so we rebuild entries (and their displayed titles) as the user types.

// sidebar.rs:L2369:C161
// // Also subscribe to the ConversationView itself so that editor

// sidebar.rs:L2370:C162
// // replacements during lifecycle transitions (Loading →

// sidebar.rs:L2371:C163
// // Connected) re-wire the editor observation above.

// sidebar.rs:L2406:C164
// // is_selected means the keyboard selector is here.

// sidebar.rs:L2445:C165
// // has_active_draft,

// sidebar.rs:L2531:C166
// // The fade gradient renders as a visible patch on transparent windows,

// sidebar.rs:L2532:C167
// // so truncate the label instead.

// sidebar.rs:L2895:C168
// // Only offer worktree creation when the base project can

// sidebar.rs:L2896:C169
// // actually create one; otherwise the submenu would expand to

// sidebar.rs:L2897:C170
// // nothing. Mirrors the picker's `creation_blocked_reason`.

// sidebar.rs:L2986:C171
// // Warms `worktree_default_branches` for every open workspace, so the submenu can read the result synchronously when it opens.

// sidebar.rs:L2987:C172
// // The cache is keyed by Git identity, not by project group: the Delta checkouts of one group are separate clones with their own refs.

// sidebar.rs:L3027:C173
// // Presence of the key means the group is already pending or resolved. The

// sidebar.rs:L3028:C174
// // no-repository case is deliberately not inserted so it retries on a

// sidebar.rs:L3029:C175
// // later rebuild once the repository has finished loading.

// sidebar.rs:L3117:C176
// // Compute reorder state at menu-open time so it reflects the

// sidebar.rs:L3118:C177
// // most recent group ordering.

// sidebar.rs:L4179:C178
// // Set active_entry eagerly so the sidebar highlight updates

// sidebar.rs:L4180:C179
// // immediately, rather than waiting for a deferred AgentPanel

// sidebar.rs:L4181:C180
// // event which can race with ActiveWorkspaceChanged clearing it.

// sidebar.rs:L4297:C181
// // Mark the pending thread activation so rebuild_contents

// sidebar.rs:L4298:C182
// // preserves the Thread active_entry during loading and

// sidebar.rs:L4299:C183
// // reconciliation cannot synthesize an empty fallback draft.

// sidebar.rs:L4323:C184
// // Dismiss the modal as soon as the open attempt completes so

// sidebar.rs:L4324:C185
// // failures or cancellations do not leave a stale connection modal behind.

// sidebar.rs:L4615:C186
// // Find the group header for the current selection.

// sidebar.rs:L4687:C187
// /// Find the entry to select after the entry at `current_position` is

// sidebar.rs:L4688:C188
// /// removed: the nearest activatable entry in the same project section,

// sidebar.rs:L4689:C189
// /// below first, then above. Only when that section has no other

// sidebar.rs:L4690:C190
// /// activatable entry, the nearest one in the whole list.

// sidebar.rs:L5207:C191
// /// Closed linked-worktree entries need an open workspace so archive root

// sidebar.rs:L5208:C192
// /// planning can inspect repositories before deleting the worktree.

// sidebar.rs:L5354:C193
// // If the terminal's workspace has already been removed, don't

// sidebar.rs:L5355:C194
// // synthesize a fallback draft in the detached AgentPanel.

// sidebar.rs:L5384:C195
// // Closing from the sidebar must not steal focus, since the row's

// sidebar.rs:L5385:C196
// // workspace may not be the active workspace.

// sidebar.rs:L5657:C197
// // Compute which linked worktree roots should be archived from disk if

// sidebar.rs:L5658:C198
// // this thread is archived. This must happen before we remove any

// sidebar.rs:L5659:C199
// // workspace from the MultiWorkspace, because `build_root_plan` needs

// sidebar.rs:L5660:C200
// // the currently open workspaces in order to find the affected projects

// sidebar.rs:L5661:C201
// // and repository handles for each linked worktree.

// sidebar.rs:L5685:C202
// // Check if archiving this thread would leave its worktree workspace

// sidebar.rs:L5686:C203
// // with no threads, requiring workspace removal.

// sidebar.rs:L5700:C204
// // Also find workspaces for root plans that aren't covered by

// sidebar.rs:L5701:C205
// // workspace_to_remove. For workspaces that exclusively contain

// sidebar.rs:L5702:C206
// // worktrees being archived, remove the whole workspace. For

// sidebar.rs:L5703:C207
// // "mixed" workspaces (containing both archived and non-archived

// sidebar.rs:L5704:C208
// // worktrees), close only the editor items referencing the

// sidebar.rs:L5705:C209
// // archived worktrees so their Entity<Worktree> handles are

// sidebar.rs:L5706:C210
// // dropped without destroying the user's workspace layout.

// sidebar.rs:L5752:C211
// /// Archive a thread and activate the nearest neighbor or a draft.

// sidebar.rs:L5753:C212
// ///

// sidebar.rs:L5754:C213
// /// IMPORTANT: when activating a neighbor or creating a fallback draft,

// sidebar.rs:L5755:C214
// /// this method also activates the target workspace in the MultiWorkspace.

// sidebar.rs:L5756:C215
// /// This is critical because `rebuild_contents` derives the active

// sidebar.rs:L5757:C216
// /// workspace from `mw.workspace()`. If the linked worktree workspace is

// sidebar.rs:L5758:C217
// /// still active after archiving its last thread, `rebuild_contents` sees

// sidebar.rs:L5759:C218
// /// the threadless linked worktree as active and emits a spurious

// sidebar.rs:L5760:C219
// /// "+ New Thread" entry with the worktree chip — keeping the worktree

// sidebar.rs:L5761:C220
// /// alive and preventing disk cleanup.

// sidebar.rs:L5762:C221
// ///

// sidebar.rs:L5763:C222
// /// When `in_flight_archive` is present, it is the background task that

// sidebar.rs:L5764:C223
// /// persists the linked worktree's git state and deletes it from disk.

// sidebar.rs:L5765:C224
// /// We attach it to the metadata store at the same time we mark the thread

// sidebar.rs:L5766:C225
// /// archived so failures can automatically unarchive the thread and user-

// sidebar.rs:L5767:C226
// /// initiated unarchive can cancel the task.

// sidebar.rs:L5795:C227
// // The user is looking at a different thread/draft. Clear the

// sidebar.rs:L5796:C228
// // archived thread from its workspace's panel so that switching

// sidebar.rs:L5797:C229
// // to that workspace later doesn't show a stale thread.

// sidebar.rs:L5826:C230
// // No neighbor or its workspace isn't open — just clear the

// sidebar.rs:L5827:C231
// // panel so the group is left empty.

// sidebar.rs:L6079:C232
// /// The sort order used by the ctrl-tab switcher

// sidebar.rs:L6099:C233
// // .reverse() = most recent first

// sidebar.rs:L6332:C234
// // Snapshot the active entry (thread or terminal) so dismissal can

// sidebar.rs:L6333:C235
// // restore it.

// sidebar.rs:L6433:C236
// // Replay the initial preview that was emitted during construction

// sidebar.rs:L6434:C237
// // before subscriptions were wired up.

// sidebar.rs:L7202:C238
// // Fallback to a neighbor thread when the discarded

// sidebar.rs:L7203:C239
// // draft was the active entry.

// sidebar.rs:L7358:C240
// /// Return the active workspace when it belongs to the group

// sidebar.rs:L7359:C241
// /// Otherwise, return the workspace for project path.

// sidebar.rs:L7372:C242
// /// Activates or opens a workspace for the group, preferring its last active one.

// sidebar.rs:L7445:C243
// // Uncollapse the target group so that threads become visible.

// sidebar.rs:L7628:C244
// // Without projects there's no bottom border to match the title bar's.

// sidebar.rs:L7692:C245
// // Without projects, nothing flex-grows to push right-side window controls

// sidebar.rs:L7693:C246
// // to the edge.

// sidebar.rs:L8156:C247
// // `None` is the reset gesture, which hands the width back to the setting.

// sidebar.rs:L8217:C248
// // Legacy widths other than the old 300-pixel default imply a manual resize

// sidebar.rs:L8291:C249
// // With client-side decorations the sidebar owns the window

// sidebar.rs:L8292:C250
// // corners on its side, so round them like the title bar and

// sidebar.rs:L8293:C251
// // status bar do. The sidebar is stretched 1px outwards over

// sidebar.rs:L8294:C252
// // the window border on untiled edges (with compensating

// sidebar.rs:L8295:C253
// // padding) so its rounded background lines up exactly with

// sidebar.rs:L8296:C254
// // the window shape, avoiding a transparent gap in the

// sidebar.rs:L8297:C255
// // rounded corners.

// sidebar.rs:L8488:C256
// // project_group_key_for_workspace internally reads the workspace,

// sidebar.rs:L8489:C257
// // so we can only call it for workspaces other than this_entity

// sidebar.rs:L8490:C258
// // (which is already being updated).

// sidebar.rs:L8518:C259
// // The action handler is already inside an update on `this_entity`,

// sidebar.rs:L8519:C260
// // so we must avoid a nested read/update on that same entity.
