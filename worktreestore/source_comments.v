// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

// Rust data-model comments; shared fields use retained V owners and borrowed
// accessors carry explicit lifetimes.
// Source line 41: /// The current paths for a project's worktrees. Each folder path has a corresponding
// Source line 42: /// main worktree path at the same position. The two lists are always the
// Source line 43: /// same length and are modified together via `add_path` / `remove_main_path`.
// Source line 44: ///
// Source line 45: /// For non-linked worktrees, the main path and folder path are identical.
// Source line 46: /// For linked worktrees, the main path is the original repo and the folder
// Source line 47: /// path is the linked worktree location.
// Source line 258: /// Summarizes worktree ownership and current snapshot sizes.
// Source line 272: /// Identifies the worktree with the largest current snapshot.
