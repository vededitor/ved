// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Complete production-comment ledger for the persistence/open/restore ranges.
// Original terminology is retained to make the Rust/V source correspondence auditable.

// workspace.rs:7748
// When window is deactivated, flush any deferred saves since focus has left the window

// workspace.rs:7864
/// Bypass the serialization throttles and write workspace and item state

// workspace.rs:7865
/// to the DB immediately. Returns a task the caller can await to ensure the

// workspace.rs:7866
/// writes complete before the process exits.

// workspace.rs:8110
// Save dock state for empty non-local workspaces

// workspace.rs:8166
// We use into_iter() here so that the references to the items are moved into

// workspace.rs:8167
// the tasks and not kept alive while we're sleeping.

// workspace.rs:8211
// Traverse the splits tree and add to things

// workspace.rs:8248
// Remove old panes from workspace panes list

// workspace.rs:8279
// Swap workspace center group

// workspace.rs:8375
// Clean up all the items that have _not_ been loaded. Our ItemIds aren't stable. That means

// workspace.rs:8376
// after loading the items, we might have different items and in order to avoid

// workspace.rs:8377
// the database filling up, we delete items that haven't been loaded now.

// workspace.rs:8378
//

// workspace.rs:8379
// The items that have been loaded, have been saved after they've been added to the workspace.

// workspace.rs:8400
// Serialize ourself to make sure our timestamps and any pane / item changes are replicated

// workspace.rs:8403
// Ensure that we mark the window as edited if we did load dirty items

// workspace.rs:8428
// A coarse "there is a live debug session" flag (running, stepping,

// workspace.rs:8429
// or stopped at a breakpoint) used to gate debugger controls like

// workspace.rs:8430
// step/pause/stop. Distinct from `debugger_running`, which is only

// workspace.rs:8431
// true while the program is actually executing.

// workspace.rs:8461
/// Multiworkspace uses this to add workspace action handling to itself

// workspace.rs:10910
// Resolve linked worktree paths to their main repo paths so

// workspace.rs:10911
// stale keys from previous sessions get normalized and deduped.

// workspace.rs:11002
/// Opens the channel notes for the current call.

// workspace.rs:11003
///

// workspace.rs:11004
/// Use `collab_panel::OpenSelectedChannelNotes` to open the channel notes for the selected

// workspace.rs:11005
/// channel in the collab panel.

// workspace.rs:11006
///

// workspace.rs:11007
/// If you want to open a specific channel, use `zed::OpenZedUrl` with a channel notes URL -

// workspace.rs:11008
/// can be copied via "Copy link to section" in the context menu of the channel notes

// workspace.rs:11009
/// buffer. These URLs look like `https://zed.dev/channel/channel-name-CHANNEL_ID/notes`.

// workspace.rs:11011
/// Mutes your microphone.

// workspace.rs:11013
/// Deafens yourself (mute both microphone and speakers).

// workspace.rs:11015
/// Leaves the current call.

// workspace.rs:11017
/// Shares the current project with collaborators.

// workspace.rs:11019
/// Shares your screen with collaborators.

// workspace.rs:11021
/// Copies the current room name and session id for debugging purposes.

// workspace.rs:11026
/// Opens the channel notes for a specific channel by its ID.

// workspace.rs:11037
/// Opens the Zed log file.

// workspace.rs:11039
/// Reveals the Zed log file in the system file manager.

// workspace.rs:11104
// this loop will terminate within client::CONNECTION_TIMEOUT seconds.

// workspace.rs:11143
// If you are the first to join a channel, see if you should share your project.

// workspace.rs:11193
// Pinned tabs are the leading tabs of a pane, so the pinned count has to

// workspace.rs:11194
// shrink along with every pinned item that is dropped here. Otherwise a

// workspace.rs:11195
// tab that was not pinned would take the dropped item's slot and come

// workspace.rs:11196
// back pinned on the next restore.

// workspace.rs:11244
// join channel succeeded, and opened a window

// workspace.rs:11249
// find an existing workspace to focus and show call controls

// workspace.rs:11252
// no open workspaces, make one to show the error in (blergh)

// workspace.rs:11325
// return ok, we showed the error to the user.

// workspace.rs:11334
// find an existing workspace to focus and show call controls

// workspace.rs:11389
// The WSL username is not consistently populated in the workspace location, so ignore it for now.

// workspace.rs:11421
// SSH arguments can override the host and user.

// workspace.rs:11422
// Normalize the args to make None == Some(vec![]) for comparison.

// workspace.rs:11504
/// `ssh://` URL paths arrive unconverted, because each remote has its own path style. Every

// workspace.rs:11505
/// candidate converts its own copy, so the caller's paths reach a fresh connection unchanged.

// workspace.rs:11625
/// Controls whether to reuse an existing workspace whose worktrees contain the

// workspace.rs:11626
/// given paths, and how broadly to match.

// workspace.rs:11629
/// Always open a new workspace. No matching against existing worktrees.

// workspace.rs:11631
/// Match paths against existing worktree roots and files within them.

// workspace.rs:11634
/// Match files and directories inside existing worktrees, excluding the

// workspace.rs:11635
/// worktree roots themselves.

// workspace.rs:11637
/// Match paths against existing worktrees including subdirectories, and

// workspace.rs:11638
/// fall back to a workspace on the requested host if none match, preferring

// workspace.rs:11639
/// the focused window and its active workspace.

// workspace.rs:11648
/// Whether to add unmatched directories to the existing window's sidebar

// workspace.rs:11649
/// rather than opening a new window. Defaults to true, matching the default

// workspace.rs:11650
/// `cli_default_open_behavior` setting.

// workspace.rs:11684
/// The result of opening a workspace via [`open_paths`], [`Workspace::new_local`],

// workspace.rs:11685
/// or [`Workspace::open_workspace_for_paths`].

// workspace.rs:11692
/// Opens a workspace by its database ID, used for restoring empty workspaces with unsaved content.

// workspace.rs:11789
// Restore items from the serialized workspace

// workspace.rs:11829
// Fallback: if no workspace contains the paths and all paths are files,

// workspace.rs:11830
// prefer an existing local workspace window (active window first).

// workspace.rs:11847
// Fallback for directories: when no flag is specified and no existing

// workspace.rs:11848
// workspace matched, check the user's setting to decide whether to add

// workspace.rs:11849
// the directory as a new workspace in the active window's MultiWorkspace

// workspace.rs:11850
// or open a new window.

// workspace.rs:11851
// Skip when requesting_window is already set: the caller (e.g.

// workspace.rs:11852
// open_workspace_for_paths reusing an empty window) already chose the

// workspace.rs:11853
// target window, so we must not open the sidebar as a side-effect.

// workspace.rs:11881
// Opening the sidebar is also what pins the

// workspace.rs:11882
// workspace we are about to navigate away from,

// workspace.rs:11883
// so pin it here to keep it in this window.

// workspace.rs:12368
// We set the active workspace above, so this is the correct workspace.

// workspace.rs:12374
// If we couldn't follow the given user, follow the host instead.

// workspace.rs:12402
// If multiple windows have unsaved changes, and need a save prompt,

// workspace.rs:12403
// prompt in the active window before switching to a different window.

// workspace.rs:12442
// If the user cancels any save prompt, then keep the app open.

// workspace.rs:12475
// Flush all pending workspace serialization before quitting so that

// workspace.rs:12476
// session_id/window_id are up-to-date in the database.

// workspace.rs:12519
// Re-activate the workspace the user actually had focused so it is the

// workspace.rs:12520
// one serialized (and restored on next launch) as active, rather than

// workspace.rs:12521
// whichever happened to be last.
