// SPDX-License-Identifier: GPL-3.0-or-later
module dbprojects

// Rust source line 8
/// Returns the count of all projects, excluding ones marked as admin.

// Rust source line 29
/// Shares a project with the given room.

// Rust source line 131
/// Unshares the given project.

// Rust source line 156
/// Updates the worktrees associated with the given project.

// Rust source line 246
// Ensure the update comes from the host.

// Rust source line 259
// Update metadata.

// Rust source line 504
// scan_id: ActiveValue::Set(update.scan_id as i64),

// Rust source line 516
/// Updates the diagnostic summary for the given connection.

// Rust source line 527
// Ensure the update comes from the host.

// Rust source line 536
// Update summary.

// Rust source line 567
/// Starts the language server for the given connection.

// Rust source line 577
// Ensure the update comes from the host.

// Rust source line 586
// Add the newly-started language server.

// Rust source line 617
/// Updates the worktree settings for the given connection.

// Rust source line 632
// Ensure the update comes from the host.

// Rust source line 691
/// Adds the given connection to the specified project

// Rust source line 692
/// in the current room.

// Rust source line 783
// Populate worktree entries.

// Rust source line 809
// This is only used in the summarization backlog, so if it's None,

// Rust source line 810
// that just means we won't be able to detect when to resummarize

// Rust source line 811
// based on total number of backlogged bytes - instead, we'd go

// Rust source line 812
// on number of files only. That shouldn't be a huge deal in practice.

// Rust source line 821
// Populate repository entries.

// Rust source line 920
// Populate worktree diagnostic summaries.

// Rust source line 941
// Populate worktree settings files

// Rust source line 960
// Populate language servers.

// Rust source line 1007
/// Removes the given connection from the specified project.

// Rust source line 1110
/// Returns the current project if the given user is authorized to access it with the specified capability.

// Rust source line 1152
/// Returns the host connection for a read-only request to join a shared project.

// Rust source line 1168
/// Returns the host connection for a request to join a shared project.

// Rust source line 1191
// Authorize

// Rust source line 1219
/// Returns the connection IDs in the given project.

// Rust source line 1220
///

// Rust source line 1221
/// The provided `connection_id` must also be a collaborator in the project,

// Rust source line 1222
/// otherwise an error will be returned.

// Rust source line 1298
/// Returns the [`RoomId`] for the given project.

// Rust source line 1342
/// Adds the given follower connection as a follower of the given leader connection.

// Rust source line 1373
/// Removes the given follower connection as a follower of the given leader connection.

