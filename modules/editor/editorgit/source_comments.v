// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original indexed comments retained verbatim.
module editorgit

// git.rs:L140:C001
// /// Represents a diff review button indicator that shows up when hovering over lines in the gutter

// git.rs:L141:C002
// /// in diff view mode.

// git.rs:L144:C003
// /// The starting anchor of the selection (or the only row if not dragging).

// git.rs:L146:C004
// /// The ending anchor of the selection. Equal to start_anchor for single-line selection.

// git.rs:L148:C005
// /// There's a small debounce between hovering over the line and showing the indicator.

// git.rs:L149:C006
// /// We don't want to show the indicator when moving the mouse from editor to e.g. project panel.

// git.rs:L159:C007
// /// Identifies a specific hunk in the diff buffer.

// git.rs:L160:C008
// /// Used as a key to group comments by their location.

// git.rs:L163:C009
// /// The file path (relative to worktree) this hunk belongs to.

// git.rs:L165:C010
// /// An anchor at the start of the hunk. This tracks position as the buffer changes.

// git.rs:L169:C011
// /// A review comment stored locally before being sent to the Agent panel.

// git.rs:L172:C012
// /// Unique identifier for this comment (for edit/delete operations).

// git.rs:L174:C013
// /// The comment text entered by the user.

// git.rs:L176:C014
// /// Anchors for the code range being reviewed.

// git.rs:L178:C015
// /// Whether this comment is currently being edited inline.

// git.rs:L182:C016
// /// Represents an active diff review overlay that appears when clicking the "Add Review" button.

// git.rs:L185:C017
// /// The block ID for the overlay.

// git.rs:L187:C018
// /// The editor entity for the review input.

// git.rs:L189:C019
// /// The hunk key this overlay belongs to.

// git.rs:L191:C020
// /// Whether the comments section is expanded.

// git.rs:L193:C021
// /// Editors for comments currently being edited inline.

// git.rs:L194:C022
// /// Key: comment ID, Value: Editor entity for inline editing.

// git.rs:L196:C023
// /// Subscriptions for inline edit editors' action handlers.

// git.rs:L197:C024
// /// Key: comment ID, Value: Subscription keeping the Newline action handler alive.

// git.rs:L199:C025
// /// The current user's avatar URI for display in comment rows.

// git.rs:L201:C026
// /// Subscription to keep the action handler alive.

// git.rs:L449:C027
// /// Hides the inline blame popover element, in case it's already visible, or

// git.rs:L450:C028
// /// interrupts the task meant to show it, in case the task is running.

// git.rs:L451:C029
// ///

// git.rs:L452:C030
// /// When `ignore_timeout` is set to `true`, the popover is hidden

// git.rs:L453:C031
// /// immediately, otherwise it'll be hidden after a short delay.

// git.rs:L454:C032
// ///

// git.rs:L455:C033
// /// Returns `true` if the popover was visible and was hidden, `false`

// git.rs:L456:C034
// /// otherwise.

// git.rs:L567:C035
// // Convert display rows to multibuffer points

// git.rs:L576:C036
// // Create anchor range for the selected lines (start of first line to end of last line)

// git.rs:L584:C037
// // Compute the hunk key for this display row

// git.rs:L595:C038
// // Check if we already have an overlay for this hunk

// git.rs:L599:C039
// // Just focus the existing overlay's prompt editor

// git.rs:L605:C040
// // Dismiss overlays that have no comments for their hunks

// git.rs:L608:C041
// // Get the current user's avatar URI from the project's user_store

// git.rs:L617:C042
// // Create anchor at the end of the last row so the block appears immediately below it

// git.rs:L618:C043
// // Use multibuffer coordinates for anchor creation

// git.rs:L622:C044
// // Use the hunk key we already computed

// git.rs:L625:C045
// // Create the prompt editor for the review input

// git.rs:L632:C046
// // Register the Newline action on the prompt editor to submit the review

// git.rs:L647:C047
// // Calculate initial height based on existing comments for this hunk

// git.rs:L650:C048
// // Create the overlay block

// git.rs:L687:C049
// // Focus the prompt editor

// git.rs:L694:C050
// /// Stores the diff review comment locally.

// git.rs:L695:C051
// /// Comments are stored per-hunk and can later be batch-submitted to the Agent panel.

// git.rs:L697:C052
// // Find the overlay that currently has focus

// git.rs:L717:C053
// // Clear the prompt editor but keep the overlay open

// git.rs:L724:C054
// // Refresh the overlay to update the block height for the new comment

// git.rs:L730:C055
// /// Returns the prompt editor for the diff review overlay, if one is active.

// git.rs:L731:C056
// /// This is primarily used for testing.

// git.rs:L738:C057
// /// Sets whether the comments section is expanded in the diff review overlay.

// git.rs:L739:C058
// /// This is primarily used for testing.

// git.rs:L747:C059
// /// Returns the total count of stored review comments across all hunks.

// git.rs:L755:C060
// /// Adds a new review comment to a specific hunk.

// git.rs:L771:C061
// // Find existing entry for this hunk or add a new one

// git.rs:L882:C062
// /// Restores the diff hunks in the editor's selections and moves the cursor

// git.rs:L883:C063
// /// to the next diff hunk. Wraps around to the beginning of the buffer if

// git.rs:L884:C064
// /// not all diff hunks are expanded.

// git.rs:L1109:C065
// /// Dismisses all diff review overlays.

// git.rs:L1122:C066
// /// Action handler for SubmitDiffReviewComment.

// git.rs:L1132:C067
// /// Returns comments for a specific hunk, ordered by creation time.

// git.rs:L1148:C068
// /// Returns the count of comments for a specific hunk.

// git.rs:L1164:C069
// /// Removes a review comment by ID from any hunk.

// git.rs:L1179:C070
// /// Updates a review comment's text by ID.

// git.rs:L1200:C071
// /// Sets a comment's editing state.

// git.rs:L1216:C072
// /// Removes review comments whose anchors are no longer valid or whose

// git.rs:L1217:C073
// /// associated diff hunks no longer exist.

// git.rs:L1218:C074
// ///

// git.rs:L1219:C075
// /// This should be called when the buffer changes to prevent orphaned comments

// git.rs:L1220:C076
// /// from accumulating.

// git.rs:L1225:C077
// // Remove comments with invalid hunk anchors

// git.rs:L1229:C078
// // Also clean up individual comments with invalid anchor ranges

// git.rs:L1236:C079
// // Remove empty hunk entries

// git.rs:L1249:C080
// /// Toggles the expanded state of the comments section in the overlay.

// git.rs:L1256:C081
// // Find the overlay that currently has focus, or use the first one

// git.rs:L1266:C082
// // If no focused overlay found, toggle the first one

// git.rs:L1280:C083
// /// Handles the EditReviewComment action - sets a comment into editing mode.

// git.rs:L1289:C084
// // Set the comment to editing mode

// git.rs:L1292:C085
// // Find the overlay that contains this comment and create an inline editor if needed

// git.rs:L1293:C086
// // First, find which hunk this comment belongs to

// git.rs:L1315:C087
// // Find the comment text

// git.rs:L1324:C088
// // Create inline editor

// git.rs:L1329:C089
// // Select all text for easy replacement

// git.rs:L1334:C090
// // Register the Newline action to confirm the edit

// git.rs:L1348:C091
// // Store the subscription to keep the action handler alive

// git.rs:L1353:C092
// // Focus the inline editor

// git.rs:L1365:C093
// /// Confirms an inline edit of a review comment.

// git.rs:L1372:C094
// // Get the new text from the inline editor

// git.rs:L1373:C095
// // Find the overlay containing this comment's inline editor

// git.rs:L1403:C096
// // Remove the inline editor and its subscription

// git.rs:L1415:C097
// // Clear editing state

// git.rs:L1419:C098
// /// Cancels an inline edit of a review comment.

// git.rs:L1426:C099
// // Find which hunk this comment belongs to

// git.rs:L1438:C100
// // Remove the inline editor and its subscription

// git.rs:L1451:C101
// // Clear editing state

// git.rs:L1455:C102
// /// Action handler for ConfirmEditReviewComment.

// git.rs:L1465:C103
// /// Action handler for CancelEditReviewComment.

// git.rs:L1475:C104
// /// Handles the DeleteReviewComment action - removes a comment.

// git.rs:L1482:C105
// // Get the hunk key before removing the comment

// git.rs:L1483:C106
// // Find the hunk key from the comment itself

// git.rs:L1496:C107
// // Also get it from the overlay for refresh purposes

// git.rs:L1504:C108
// // Refresh the overlay height after removing a comment

// git.rs:L2061:C109
// /// Calculates the appropriate block height for the diff review overlay.

// git.rs:L2062:C110
// /// Height is in lines: 2 for input row, 1 for header when comments exist,

// git.rs:L2063:C111
// /// and 2 lines per comment when expanded.

// git.rs:L2071:C112
// // Input row with avatar and buttons

// git.rs:L2076:C113
// // Header (1 line) + 2 lines per comment

// git.rs:L2079:C114
// // Just header when collapsed

// git.rs:L2397:C115
// /// Dismisses overlays that have no comments stored for their hunks.

// git.rs:L2398:C116
// /// Keeps overlays that have at least one comment.

// git.rs:L2402:C117
// // First, compute which overlays have comments (to avoid borrow issues with retain)

// git.rs:L2409:C118
// // Now collect block IDs to remove and retain overlays

// git.rs:L2426:C119
// /// Refreshes the diff review overlay block to update its height and render function.

// git.rs:L2427:C120
// /// Uses resize_blocks and replace_blocks to avoid visual flicker from remove+insert.

// git.rs:L2434:C121
// // Extract all needed data from overlay first to avoid borrow conflicts

// git.rs:L2452:C122
// // Calculate new height

// git.rs:L2455:C123
// // Update the block height using resize_blocks (avoids flicker)

// git.rs:L2460:C124
// // Update the render function using replace_blocks (avoids flicker)

// git.rs:L2478:C125
// /// Compares two DiffHunkKeys for equality by resolving their anchors.

// git.rs:L2506:C126
// // Don't show label for single line in single excerpt

// git.rs:L2532:C127
// // Get line ranges per excerpt to detect discontinuities

// git.rs:L2571:C128
// // Line range indicator (only shown for multi-line selections or multiple excerpts)

// git.rs:L2585:C129
// // Top row: editable input with user's avatar

// git.rs:L2651:C130
// // Expandable comments section (only shown when there are comments)

// git.rs:L2680:C131
// // Header with expand/collapse toggle

// git.rs:L2717:C132
// // Comments list (when expanded)

// git.rs:L2770:C133
// // Inline edit mode: show an editable text field

// git.rs:L2782:C134
// // Display mode: show the comment text

// git.rs:L2791:C135
// // Editing mode: show close and confirm buttons

// git.rs:L2830:C136
// // Display mode: no action buttons for now (edit/delete not yet implemented)

// git.rs:L2883:C137
// /// Returns the line range for the first diff review overlay, if one is active.

// git.rs:L2884:C138
// /// Returns (start_row, end_row) as physical line numbers in the underlying file.

// git.rs:L2901:C139
// /// Takes all stored comments from all hunks, clearing the storage.

// git.rs:L2902:C140
// /// Returns a Vec of (hunk_key, comments) pairs.

// git.rs:L2907:C141
// // Dismiss all overlays when taking comments (e.g., when sending to agent)

// git.rs:L2910:C142
// // Reset the ID counter since all comments have been taken

// git.rs:L2988:C143
// // Include deleted hunks that are adjacent to the query range, because

// git.rs:L2989:C144
// // otherwise they would be missed.

// git.rs:L3156:C145
// // .disabled(!has_multiple_hunks)

// git.rs:L3186:C146
// // .disabled(!has_multiple_hunks)
