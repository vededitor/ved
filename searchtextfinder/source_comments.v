// SPDX-License-Identifier: GPL-3.0-or-later
module searchtextfinder

// Original production comments retained alongside the translated logic.
// Rust line 40
/// Persists the query and active filters of the just-closed Text Finder in the per-project
// Rust line 41
/// database, keyed by workspace so the search is restored only for the project it was run in
// Rust line 42
/// (mirrors JetBrains' per-project find history). The row is removed automatically when its
// Rust line 43
/// workspace is deleted, via the `ON DELETE CASCADE` foreign key. Workspaces without a database
// Rust line 44
/// id (not yet persisted) don't participate.
// Rust line 81
/// A query to pre-populate the Text Finder with, plus the search filters to restore alongside
// Rust line 82
/// it. `options` carries the workspace's last-used filters when there are any persisted; it is
// Rust line 83
/// `None` only the first time the finder is used in a workspace, leaving the filters at their
// Rust line 84
/// setting-derived defaults.
// Rust line 169
/// Transition this text finder into a project search tab, carrying over the
// Rust line 170
/// current results (and any in-progress search stream) instead of re-running
// Rust line 171
/// the search. Inverse of [`Self::open_from_project_search`].
// Rust line 203
// focus item
// Rust line 317
/// Guess the query the user probably wants for pre-populating the search input.
// Rust line 332
/// The query to seed from the focused or active item, if any.
// Rust line 333
///
// Rust line 334
/// The focused pane's item is consulted before the active center pane's, so invoking the
// Rust line 335
/// finder from a dock (e.g. with a selection in the terminal) seeds from that item even when
// Rust line 336
/// an editor with its own selection is active in the center — the selection the user made
// Rust line 337
/// last is the one next to the focus. When the focused item has nothing to offer (say, a
// Rust line 338
/// focused terminal without a selection), the center item is tried so an editor selection
// Rust line 339
/// still seeds.
// Rust line 359
/// The query to seed from one item, if any.
// Rust line 360
///
// Rust line 361
/// Only an explicit selection seeds from the item; the bare word under the cursor is
// Rust line 362
/// ignored. Confirming a match jumps to (and places the cursor on) it, so seeding from the
// Rust line 363
/// cursor on reopen would clobber the search you were in the middle of, whereas a deliberate
// Rust line 364
/// selection (e.g. a double-click) is a clear signal to search for that text.
// Rust line 445
// Restore filters before seeding the query so the initial search runs with them.
