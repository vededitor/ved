// SPDX-License-Identifier: GPL-3.0-or-later
// Source comments retained from crates/workspace/src/notifications.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. The implementation is split by concern.
module workspacenotifications

// Source line 49.
// Returns a unique [`NotificationId`] for the given type.

// Source line 54.
// Returns a [`NotificationId`] for the given type that is also identified

// Source line 55.
// by the provided ID.

// Source line 60.
// Builds a `NotificationId` out of the given string.

// Source line 124.
// Shows a notification in this workspace's window. Caller must handle dismiss.

// Source line 125.
//

// Source line 126.
// This exists so that the `build_notification` closures stored for app notifications can

// Source line 127.
// return `AnyView`. Subscribing to events from an `AnyView` is not supported, so instead that

// Source line 128.
// responsibility is pushed to the caller where the `V` type is known.

// Source line 199.
// Hide all notifications matching the given ID

// Source line 210.
// Allow absence of the global so that tests don't need to initialize it.

// Source line 762.
// Show `icon` at the start (left) of the primary action button label.

// Source line 768.
// Show `icon` at the end (right) of the primary action button label.

// Source line 803.
// Show `icon` at the start (left) of the secondary action button label.

// Source line 809.
// Show `icon` at the end (right) of the secondary action button label.

// Source line 828.
// Adds an entry to a dropdown attached to the secondary action button,

// Source line 829.
// turning it into a split button. Like the buttons themselves, choosing

// Source line 830.
// an entry dismisses the notification.

// Source line 899.
// Determines whether the given notification ID should be suppressible

// Source line 900.
// Suppressed notifications will not be shown anymor

// Source line 930.
// The text copied to the clipboard; for error notifications, the full message.

// Source line 1172.
// Wrap the icon to vertically align with the first line of the primary

// Source line 1173.
// message (mirrors `ui::Callout`'s alignment pattern). The body, secondary

// Source line 1174.
// text and suffix all share a single column to the right of the icon so

// Source line 1175.
// they line up under one another even when an icon is present.

// Source line 1293.
// Mirrors the shape of notifications such as the keymap parse error: a long,

// Source line 1294.
// multi-line message followed by a primary action button. Useful for catching

// Source line 1295.
// regressions where the action row overlaps or is clipped by the content above.

// Source line 1340.
// --- Workspace errors ---

// Source line 1341.
// These showcase common shapes of [`WorkspaceError`]. They are intentionally

// Source line 1342.
// [`ErrorSeverity::Critical`] so they never auto-dismiss in the preview, which

// Source line 1343.
// would otherwise make them disappear mid-inspection.

// Source line 1375.
// Mirrors the shape of [`super::super::PortalError`]: a critical error with a

// Source line 1376.
// documentation link as its primary action.

// Source line 1396.
// Has both a primary action (link) and a secondary action (dismiss), so the

// Source line 1397.
// preview exercises the full button row.

// Source line 1507.
// Stores app notifications so that they can be shown in new workspaces.

// Source line 1531.
// Shows a notification in all workspaces. New workspaces will also receive the notification - this

// Source line 1532.
// is particularly to handle notifications that occur on initialization before any workspaces

// Source line 1533.
// exist. If the notification is dismissed within any workspace, it will be removed from all.

// Source line 1539.
// Defer notification creation so that windows on the stack can be returned to GPUI

// Source line 1541.
// Handle dismiss events by removing the notification from all workspaces.

// Source line 1565.
// Store the notification so that new workspaces also receive it.

// Source line 1584.
// Doesn't matter if the windows are dropped

// Source line 1592.
// Defer notification dismissal so that windows on the stack can be returned to GPUI

// Source line 1624.
// Notifies the active workspace if there is one, otherwise notifies all workspaces.
