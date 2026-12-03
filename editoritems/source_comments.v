// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original comments retained for source auditing.
module editoritems

// items.rs:L394:C001
// // Open all of the buffers of which excerpts were added to the editor.

// items.rs:L415:C002
// // Update the editor's excerpts.

// items.rs:L439:C003
// // Deserialize the editor state.

// items.rs:L452:C004
// // Wait until the buffer has received all of the operations referenced by

// items.rs:L453:C005
// // the editor's new state.

// items.rs:L468:C006
// // Update the editor's state.

// items.rs:L580:C007
// // Without this wait, resolving these anchors later can race ahead of the

// items.rs:L581:C008
// // leader's pending buffer ops and trip `panic_bad_anchor` on a stale

// items.rs:L582:C009
// // snapshot.

// items.rs:L737:C010
// // Use the same logic as the displayed title for consistency

// items.rs:L807:C011
// // Whether the file was saved in the past but is now deleted.

// items.rs:L957:C012
// // Add meta data tracking # of auto saves

// items.rs:L975:C013
// // Skip untitled buffers: a multi-buffer (e.g. project search results) can

// items.rs:L976:C014
// // excerpt a buffer with no file on disk, which can only be persisted via

// items.rs:L977:C015
// // `save_as`. Trying to save it here errors and aborts the whole save.

// items.rs:L1091:C016
// // In a non-singleton case, the breadcrumbs are actually shown on sticky file headers of the multibuffer.

// items.rs:L1137:C017
// // Load persisted folds if this editor doesn't already have folds.

// items.rs:L1138:C018
// // This handles manually-opened files (not workspace restoration).

// items.rs:L1328:C019
// // We don't fail here, because we'd rather not set the language if the name changed

// items.rs:L1329:C020
// // than fail to restore the buffer.

// items.rs:L1338:C021
// // First create the empty buffer

// items.rs:L1344:C022
// // Then set the text so that the dirty bit is set correctly

// items.rs:L1404:C023
// // File is not in any worktree (e.g., opened as a standalone file).

// items.rs:L1405:C024
// // Open the buffer directly via the project rather than through

// items.rs:L1406:C025
// // workspace.open_abs_path(), which has the side effect of adding

// items.rs:L1407:C026
// // the item to a pane. The caller (deserialize_to) will add the

// items.rs:L1408:C027
// // returned item to the correct pane.

// items.rs:L1474:C028
// // Always serialize dirty buffers, including for worktree-less windows.

// items.rs:L1475:C029
// // This enables hot-exit functionality for empty windows and single files.

// items.rs:L1636:C030
// /// Panes keep increasing `detail` until tabs for files with the same name look different.

// items.rs:L1686:C031
// // Replace-all commonly expands several hits against the same line.

// items.rs:L1952:C032
// // A regex might have replacement variables so we cannot apply

// items.rs:L1953:C033
// // the same replacement to all matches

// items.rs:L1975:C034
// /// Takes the current cursor position and finds the next match in the

// items.rs:L1976:C035
// /// provided `direction`, the provide `count` number of times, wrapping

// items.rs:L1977:C036
// /// around if necessary.

// items.rs:L2010:C037
// // We'll use `count - 1` because the first jump to the next or previous

// items.rs:L2011:C038
// // match already happens in the scenario above, when we find the next or

// items.rs:L2012:C039
// // previous match starting from the cursor position.

// items.rs:L2021:C040
// // We need a `matches.len() - 1` here in case `next_idx` has now been

// items.rs:L2022:C041
// // set to `0`, otherwise we'd end up returning `matches.len()`, which

// items.rs:L2023:C042
// // would be out of bounds.

// items.rs:L2191:C043
// /// Opens a path-like target (e.g. `items.rs:100:5`) in the workspace, moving the cursor

// items.rs:L2192:C044
// /// to the one-based row/column if present. Returns whether the target was opened.

// items.rs:L2326:C045
// // Ensure we always render at least the filename.

// items.rs:L2339:C046
// // The full_path method allocates, so avoid calling it if height is zero.

// items.rs:L2357:C047
// /// Restores serialized buffer contents by overwriting the buffer with saved text.

// items.rs:L2358:C048
// /// This is somewhat wasteful since we load the whole buffer from disk then overwrite it,

// items.rs:L2359:C049
// /// but keeps implementation simple as we don't need to persist all metadata from loading

// items.rs:L2360:C050
// /// (git diff base, etc.).

// items.rs:L2367:C051
// // If we did restore an mtime, store it on the buffer so that

// items.rs:L2368:C052
// // the next edit will mark the buffer as dirty/conflicted.

// items.rs:L2434:C053
// /// Decides what to format based on the `format_on_save` settings of the saved buffers.

// items.rs:L2435:C054
// ///

// items.rs:L2436:C055
// /// In the modifications modes, only lines with unstaged changes are formatted.

// items.rs:L2437:C056
// /// When no git diff is available for a buffer, `modifications` skips formatting while `modifications_if_available`

// items.rs:L2438:C057
// /// falls back to formatting entire buffers.

// items.rs:L2439:C058
// /// When a diff is available but empty, nothing is formatted in either mode.

// items.rs:L2502:C059
// /// Computes the buffer ranges that have unstaged changes, expanded to full lines and

// items.rs:L2503:C060
// /// with adjacent hunks merged, for use with format-on-save. An empty result means the

// items.rs:L2504:C061
// /// buffer has no formatable modifications.

// items.rs:L2513:C062
// // Deletion-only hunks produce no buffer content to format.
