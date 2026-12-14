// SPDX-License-Identifier: GPL-3.0-or-later
module predictionloadproject

// Complete production comment ledger for the pinned source.
// Also try cursor path with first component stripped - old examples may have
// paths like "zed/crates/foo.rs" instead of "crates/foo.rs".
// We try open_buffers first because the file might be new and not saved to disk
// Since the worktree scanner is disabled, manually refresh entries for the cursor path.
// Clean up any stale git lock files from previous crashed runs.
// Safe-ish since we have our own lock.
// WARNING: Can corrupt worktrees if multiple processes of the CLI are running.
// Resolve the example to a revision, fetching it if needed.
// Clean up any stale worktree registrations from previous crashed runs.
// Create the worktree for this example if needed.
// Check if worktree exists and is valid (not just a directory from a crashed run).
// Clean up invalid worktree directory and registration if they exist.
// old examples had full paths in the uncommitted diff.
