// SPDX-License-Identifier: GPL-3.0-or-later
module collabcontacts

// Original production comment ledger, in pinned-source order.

// Rust source line 6
/// Retrieves the contacts for the user with the given ID.

// Rust source line 92
/// Returns whether the given user is a busy (on a call).

// Rust source line 104
/// Returns whether the user with `user_id_1` has the user with `user_id_2` as a contact.

// Rust source line 105
///

// Rust source line 106
/// In order for this to return `true`, `user_id_2` must have an accepted invite from `user_id_1`.

// Rust source line 129
/// Invite the user with `receiver_id` to be a contact of the user with `sender_id`.

// Rust source line 191
/// Returns a bool indicating whether the removed contact had originally accepted or not

// Rust source line 192
///

// Rust source line 193
/// Deletes the contact identified by the requester and responder ids, and then returns

// Rust source line 194
/// whether the deleted contact had originally accepted or was a pending contact request.

// Rust source line 195
///

// Rust source line 196
/// # Arguments

// Rust source line 197
///

// Rust source line 198
/// * `requester_id` - The user that initiates this request

// Rust source line 199
/// * `responder_id` - The user that will be removed

// Rust source line 242
/// Dismisses a contact notification for the given user.

// Rust source line 284
/// Accept or decline a contact request
