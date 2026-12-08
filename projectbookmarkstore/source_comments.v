// SPDX-License-Identifier: GPL-3.0-or-later
module projectbookmarkstore

// Original production comments retained alongside translated behavior.
// Rust line 290
/// Toggle a bookmark at the given anchor in the buffer.
// Rust line 291
/// If a bookmark already exists on the same row, it will be removed.
// Rust line 292
/// Otherwise, a new bookmark will be added with the given label.
// Rust line 315
// Overlapping worktrees can open the same path in different buffers.
// Rust line 401
/// Returns the bookmarks for a given buffer within an optional range.
// Rust line 402
/// Only returns bookmarks that have been resolved to anchors (loaded).
// Rust line 403
/// Unloaded bookmarks for the given buffer will be resolved first.
// Rust line 619
/// Opens buffers for all unloaded bookmark entries and resolves them to anchors. This is used to show all bookmarks in a large multi-buffer.
