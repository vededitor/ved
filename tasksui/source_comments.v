// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments from the pinned Rust source.
module tasksui

// Rust source line 21
/// Inserts `new_task` (pretty-printed JSON object text) at the end of the top-level JSON

// Rust source line 22
/// array in the editor's buffer, creating the array if the buffer has none, and moves the

// Rust source line 23
/// cursor to the inserted task. The edit is left unsaved so callers decide whether to persist it.

// Rust source line 33
// TODO: use "." anchor to only match last object

// Rust source line 395
// Files from single-file worktrees provide no worktree context, but their editors

// Rust source line 396
// must still provide file variables such as `ZED_FILE`.

// Rust source line 485
/// Items outside of visible directory worktrees (e.g. the global `tasks.json` opened via

// Rust source line 486
/// `zed: open tasks`) keep their file variables, but use the visible project's root and cwd.

// Rust source line 487
/// Everything else is dropped, as it is derived from their own worktree: relative paths, its git

// Rust source line 488
/// repository and language-specific variables built from them (e.g. Python test targets) would

// Rust source line 489
/// point into an unrelated directory when run from the project's cwd, and its environment would

// Rust source line 490
/// override the one the terminal loads for that cwd.

