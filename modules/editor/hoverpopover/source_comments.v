// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comments from the pinned rank-49 production scope.
// Adapted explanations also accompany executable V logic.
module hoverpopover

// hover_popover.rs:L46:C001
// /// Bindable action which uses the most recent selection head to trigger a hover

// hover_popover.rs:L52:C002
// /// The internal hover action dispatches between `show_hover` or `hide_hover`

// hover_popover.rs:L53:C003
// /// depending on whether a point to hover over is provided.

// hover_popover.rs:L89:C004
// // If we are moving away and a timer is already running, just let it count down.

// hover_popover.rs:L94:C005
// // If we are moving closer, or if no timer is running at all, start/restart the timer.

// hover_popover.rs:L225:C006
// /// Hides the type information popup.

// hover_popover.rs:L226:C007
// /// Triggered by the `Hover` action when the cursor is not over a symbol or when the

// hover_popover.rs:L227:C008
// /// selections changed.

// hover_popover.rs:L233:C009
// /// Queries the LSP and shows type info and documentation

// hover_popover.rs:L234:C010
// /// about the symbol the mouse is currently hovering over.

// hover_popover.rs:L235:C011
// /// Triggered by the `Hover` action when the cursor may be over a symbol.

// hover_popover.rs:L271:C012
// // Hover triggered from same location as last time. Don't show again.

// hover_popover.rs:L285:C013
// // If we need to delay, delay a set amount initially before making the lsp request

// hover_popover.rs:L296:C014
// // Construct delay task to wait for later

// hover_popover.rs:L322:C015
// // Find the entry with the most specific range

// hover_popover.rs:L548:C016
// // Create symbol range of anchors for highlighting and filtering of future requests.

// hover_popover.rs:L620:C017
// // Highlight the selected symbol using a background highlight

// hover_popover.rs:L624:C018
// // todo update theme

// hover_popover.rs:L689:C019
// /// The range to use for a hover result whose language server reported no usable range.

// hover_popover.rs:L759:C020
// // LSP returns a hover result for the end index of ranges that should be hovered, so we need to

// hover_popover.rs:L760:C021
// // use an inclusive range here to check if we should dismiss the popover

// hover_popover.rs:L780:C022
// // Here we do basically the same as in `same_info_hover`, see comment there for an explanation

// hover_popover.rs:L1175:C023
// // Ruby LSP uses URLs with #L1,1-4,4

// hover_popover.rs:L1176:C024
// // we'll just take the first number and assume it's a line number

// hover_popover.rs:L1333:C025
// // If there is a diagnostic, position the popovers based on that.

// hover_popover.rs:L1334:C026
// // Otherwise use the start of the hover range

// hover_popover.rs:L1356:C027
// // Clamp the point within the visible rows in case the popup source spans multiple lines

// hover_popover.rs:L1589:C028
// // Prevent a mouse down/move on the popover from being propagated to the editor,

// hover_popover.rs:L1590:C029
// // because that would dismiss the popover.

// hover_popover.rs:L1733:C030
// // Don't draw the background color if the theme

// hover_popover.rs:L1734:C031
// // allows transparent surfaces.

// hover_popover.rs:L1738:C032
// // Prevent a mouse move on the popover from being propagated to the editor,

// hover_popover.rs:L1739:C033
// // because that would dismiss the popover.

// hover_popover.rs:L1752:C034
// // Prevent a mouse down on the popover from being propagated to the editor,

// hover_popover.rs:L1753:C035
// // because that would move the cursor.
