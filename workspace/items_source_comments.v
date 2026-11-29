// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Complete production-comment ledger for workspace.rs lines 3004–6681.
// Comments adjacent to translated logic are repeated here with source positions
// so every original comment remains independently auditable.

// Rust source line 3338
// Retrieve the weak item handle from the history.

// Rust source line 3341
// If the item is still present in this pane, then activate it.

// Rust source line 3361
// If the item is no longer present in this pane, then retrieve its

// Rust source line 3362
// path info in order to reopen it.

// Rust source line 3376
// If the item was no longer present, then load it again from its previous path, first try the local path

// Rust source line 3410
// Fall back to opening by abs path, in case an external file was opened and closed,

// Rust source line 3411
// and its worktree is now dropped

// Rust source line 3550
// TODO: If `on_prompt_for_open_path` is set, we should always use it

// Rust source line 3551
// rather than gating on `use_system_path_prompts`. This would let tests

// Rust source line 3552
// inject a mock without also having to disable the setting.

// Rust source line 3669
/// Call the given callback with a workspace whose project is local or remote via WSL (allowing host access).

// Rust source line 3670
///

// Rust source line 3671
/// If the given workspace has a local project, then it will be passed

// Rust source line 3672
/// to the callback. Otherwise, a new empty window will be created.

// Rust source line 3709
/// Call the given callback with a workspace whose project is local or remote via WSL (allowing host access).

// Rust source line 3710
///

// Rust source line 3711
/// If the given workspace has a local project, then it will be passed

// Rust source line 3712
/// to the callback. Otherwise, a new empty window will be created.

// Rust source line 3780
// This can only get called when the window's project connection has been lost

// Rust source line 3781
// so we don't need to prompt the user for anything and instead just close the window

// Rust source line 3909
// Hot-exit silently writes dirty buffers to the DB; only allow it

// Rust source line 3910
// if the workspace will be reachable again, either via session

// Rust source line 3911
// restore or by reopening its folder paths. Otherwise prompt, so

// Rust source line 3912
// we don't orphan the buffers.

// Rust source line 3936
// If we're not quitting, but closing, we remove the workspace from

// Rust source line 3937
// the current session.

// Rust source line 3999
// limit to 100 keystrokes to avoid infinite recursion.

// Rust source line 4015
// dispatch_keystroke may cause the focus to change.

// Rust source line 4016
// draw's side effect is to schedule the FocusChanged events in the current flush effect cycle

// Rust source line 4017
// And we need that to happen before the next keystroke to keep vim mode happy...

// Rust source line 4018
// (Note that the tests always do this implicitly, so you must manually test with something like:

// Rust source line 4019
//   "bindings": { "g z": ["workspace::SendKeystrokes", ": j <enter> u"]}

// Rust source line 4020
// )

// Rust source line 4146
// replace_current_window: bool,

// Rust source line 4210
// Sort the paths to ensure we add worktrees for parents before their children.

// Rust source line 4270
// Opening a directory should not race to update the active entry.

// Rust source line 4271
// We'll select/reveal a deterministic final entry after all paths finish opening.

// Rust source line 4295
// Determine the winner using the fake/abstract FS metadata, not `Path::is_dir`.

// Rust source line 4311
// Compute the winner entry id on the foreground thread and emit once, after all

// Rust source line 4312
// paths finish opening. This avoids races between concurrently-opening paths

// Rust source line 4313
// (directories in particular) and makes the resulting project panel selection

// Rust source line 4314
// deterministic.

// Rust source line 4418
// TODO: use `abs_path` or `root_dir`

// Rust source line 4516
// Prefer an exact downcast so that we return the active item itself when

// Rust source line 4517
// its concrete type matches, preserving entity identity for callers that

// Rust source line 4518
// compare `entity_id`s. Fall back to `act_as` so that wrapper items (e.g.

// Rust source line 4519
// diff views) resolve to the inner view they expose.

// Rust source line 4606
/// Closes the active item, along with every other item for the same file,

// Rust source line 4607
/// across all panes.

// Rust source line 4608
///

// Rust source line 4609
/// Items are matched across panes by `single_file_project_path`, so only

// Rust source line 4610
/// items that stand for a single file are closed together.

// Rust source line 4611
/// Any other item, such as a multibuffer, whose project path is just the

// Rust source line 4612
/// file under its cursor, is closed on its own in the active pane.

// Rust source line 4643
/// Closes all items with the given project path across all panes.

// Rust source line 4839
/// Saves the positions of currently open docks.

// Rust source line 4840
///

// Rust source line 4841
/// Updates `last_open_dock_positions` with positions of all currently open

// Rust source line 4842
/// docks, to later be restored by the 'Toggle All Docks' action.

// Rust source line 4850
/// Toggles all docks between open and closed states.

// Rust source line 4851
///

// Rust source line 4852
/// If any docks are open, closes all and remembers their positions. If all

// Rust source line 4853
/// docks are closed, restores the last remembered dock configuration.

// Rust source line 4869
/// Reopens docks from the most recently remembered configuration.

// Rust source line 4870
///

// Rust source line 4871
/// Opens all docks whose positions are stored in `last_open_dock_positions`

// Rust source line 4872
/// and clears the stored positions.

// Rust source line 4886
/// Transfer focus to the panel of the given type.

// Rust source line 4896
/// Focus the panel of the given type if it isn't already focused. If it is

// Rust source line 4897
/// already focused, then transfer focus back to the workspace center.

// Rust source line 4898
/// When the `close_panel_on_toggle` setting is enabled, also closes the

// Rust source line 4899
/// panel when transferring focus back to the center.

// Rust source line 4958
/// Focus or unfocus the given panel type, depending on the given callback.

// Rust source line 5004
/// Open the panel of the given type

// Rust source line 5016
/// Open the panel of the given type, dismissing any zoomed items that

// Rust source line 5017
/// would obscure it (e.g. a zoomed terminal).

// Rust source line 5043
// If a dock panel is zoomed, focus it instead of the center pane.

// Rust source line 5044
// Otherwise, focusing the center pane triggers dismiss_zoomed_items_to_reveal

// Rust source line 5045
// which closes the zoomed dock.

// Rust source line 5070
// If a center pane is zoomed, unzoom it.

// Rust source line 5077
// If another dock is zoomed, hide it.

// Rust source line 5249
/// Passing `None` for `pane` uses the default destination and honors

// Rust source line 5250
/// `reveal_if_open`. Passing a pane explicitly limits reuse and opening to

// Rust source line 5251
/// that pane.

// Rust source line 5359
/// Opens a URL or file path, intelligently routing to the appropriate handler:

// Rust source line 5360
///

// Rust source line 5361
/// - `http://` and `https://` URLs are opened in the system's default browser

// Rust source line 5362
/// - `file://` URIs are opened as files in the editor

// Rust source line 5363
/// - Paths without a URL scheme are treated as file paths:

// Rust source line 5364
///   - Absolute paths are opened directly

// Rust source line 5365
///   - Relative paths are first resolved against `base_path` (if provided),

// Rust source line 5366
///     then against visible project worktrees

// Rust source line 5367
/// - Other URI schemes (e.g., `mailto:`, `vscode:`) are passed to the system handler

// Rust source line 5368
///

// Rust source line 5369
/// # Arguments

// Rust source line 5370
/// * `url_or_path` - The URL or file path to open

// Rust source line 5371
/// * `base_path` - Optional base directory for resolving relative paths (e.g., the

// Rust source line 5372
///   directory containing a markdown file). If not provided, relative paths are

// Rust source line 5373
///   resolved against project worktrees.

// Rust source line 5374
///

// Rust source line 5375
/// This method provides a unified way to handle links that may be either URLs

// Rust source line 5376
/// or file paths, such as those found in markdown documents, terminal output,

// Rust source line 5377
/// or LSP responses.

// Rust source line 5414
// Not a valid URL - treat as a file path

// Rust source line 5419
// If it's an absolute path, open it directly

// Rust source line 5426
// Try to resolve relative path against base_path first

// Rust source line 5442
// Try to resolve against project worktrees

// Rust source line 5462
// Couldn't resolve as a file path - try opening as URL anyway

// Rust source line 5463
// (the OS might be able to handle it)

// Rust source line 5652
/// Passing `None` for `pane` uses the active pane as the default destination

// Rust source line 5653
/// and honors `reveal_if_open`. Passing a pane explicitly limits reuse and

// Rust source line 5654
/// opening to that pane.

// Rust source line 5699
// switching to a different item, so unpreview old active item

// Rust source line 6043
// We're in the center, so we first try to go to a different pane,

// Rust source line 6044
// otherwise try to go to a dock.

// Rust source line 6140
// Defer this to avoid a panic when the dock's active panel is already on the stack.

// Rust source line 6277
// This is explicitly hoisted out of the following check for pane identity as

// Rust source line 6278
// terminal panel panes are not registered as a center panes.

// Rust source line 6290
// If this pane is in a dock, preserve that dock when dismissing zoomed items.

// Rust source line 6291
// This prevents the dock from closing when focus events fire during window activation.

// Rust source line 6292
// We also preserve any dock whose active panel itself has focus — this covers

// Rust source line 6293
// panels like AgentPanel that don't implement `pane()` but can still be zoomed.

// Rust source line 6351
// Skip if focus returned to this item

// Rust source line 6640
// A zoomed panel renders outside its dock.
