// SPDX-License-Identifier: GPL-3.0-or-later
module dbrooms

// Rust line 6
/// Clears all room participants in rooms attached to a stale server.
// Rust line 26
// Delete participants who failed to reconnect and cancel their calls.
// Rust line 58
// Delete the room if it becomes empty.
// Rust line 78
/// Returns the incoming calls for user with the given ID.
// Rust line 103
/// Creates a new room.
// Rust line 394
/// Returns the channel ID for the given room, if it has one.
// Rust line 419
// If someone has been invited into the room, accept the invite instead of inserting
// Rust line 646
// File entries
// Rust line 682
// This is only used in the summarization backlog, so if it's None,
// Rust line 683
// that just means we won't be able to detect when to resummarize
// Rust line 684
// based on total number of backlogged bytes - instead, we'd go
// Rust line 685
// on number of files only. That shouldn't be a huge deal in practice.
// Rust line 927
// Leave room.
// Rust line 933
// Cancel pending calls initiated by the leaving user.
// Rust line 957
// Detect left projects.
// Rust line 1010
// Leave projects.
// Rust line 1033
// Unshare projects.
// Rust line 1075
/// Updates the location of a participant in the given room.
// Rust line 1132
/// Sets the role of a participant in the given room.
