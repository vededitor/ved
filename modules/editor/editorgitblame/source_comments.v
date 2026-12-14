// SPDX-License-Identifier: GPL-3.0-or-later
module editorgitblame

// Exact source production comments; inline tests are excluded.
// Rust line 76
/// Determines where the blame data comes from and whether it is kept up to date.
// Rust line 78
/// Blame of the working copy of every buffer in the multibuffer, computed
// Rust line 79
/// through the project's git state and regenerated on edits, saves, and
// Rust line 80
/// repository changes. The repository is resolved per buffer through the
// Rust line 81
/// project.
// Rust line 83
/// Precomputed per-buffer blames at a fixed revision, created via
// Rust line 84
/// [`GitBlame::new_static`]. They are never regenerated. The annotated
// Rust line 85
/// buffers are synthetic read-only buffers that do not belong to the
// Rust line 86
/// project, so the repository cannot be resolved through them and is
// Rust line 87
/// stored explicitly; all buffers must belong to the same repository.
// Rust line 90
/// The revision being viewed; gutter entries introduced by this commit
// Rust line 91
/// are highlighted.
// Rust line 771
// If we weren't triggered by a user, we just log errors in the background, instead of sending
// Rust line 772
// notifications.
// Rust line 782
// todo(lw): hot foreground spawn
