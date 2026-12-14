// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comment ledger. Source lines refer to crates/collab/src/db/queries/notifications.rs.
module dbnotifications

// Source line 7
/// Initializes the different kinds of notifications by upserting records for them.

// Source line 46
/// Returns the notifications for the given recipient.

// Source line 80
/// Creates a notification. If `avoid_duplicates` is set to true, then avoid

// Source line 81
/// creating a new notification if the given recipient already has an

// Source line 82
/// unread notification with the given kind and entity id.

// Source line 125
/// Remove an unread notification with the given recipient, kind and

// Source line 126
/// entity id.

// Source line 142
/// Populate the response for the notification with the given kind and

// Source line 143
/// entity id.

// Source line 155
/// Marks the given notification as read.

// Source line 166
/// Marks the notification with the given ID as read.

// Source line 221
/// Find an unread notification by its recipient, kind and entity id.
