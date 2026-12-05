// SPDX-License-Identifier: GPL-3.0-or-later
module editormouse

// Verbatim production source comments; Rust locations are audit references.

// Rust line 48
// Update diff review drag state if we're dragging

// Rust line 115
// Handle diff review indicator when gutter is hovered in diff mode with AI enabled

// Rust line 170
// Don't show breakpoint indicator when diff review indicator is active on this row

// Rust line 187
// Breakpoints and bookmarks are keyed by absolute file path, so the

// Rust line 188
// gutter button would be a no-op for buffers without a worktree file

// Rust line 189
// (e.g. untitled buffers). Hide it there.

// Rust line 242
// Don't trigger hover popover if mouse is hovering over context menu

// Rust line 418
// Clear the pending mouse down during the capture phase,

// Rust line 419
// so that it happens even if another event handler stops

// Rust line 420
// propagation.

// Rust line 433
// Fire click handlers during the bubble phase.

// Rust line 495
// Set a minimum scroll_sensitivity of 0.01 to make sure the user doesn't

// Rust line 496
// accidentally turn off their scrolling.

// Rust line 500
// Use a minimum fast_scroll_sensitivity for same reason above

// Rust line 529
//Trackpad

// Rust line 537
//Not trackpad

// Rust line 606
// Simulate triple-click when clicking the gutter to select lines

// Rust line 680
// do nothing special on double click, all selection logic is below

// Rust line 684
// if double click is made with alt, pretend it's a regular double click without opening and alt,

// Rust line 685
// and run the selection logic.

// Rust line 702
// if double click is made without alt, open the corresponding excerp

// Rust line 807
// Don't show the gutter_context_menu in collab notes

// Rust line 870
// Handle diff review drag completion

// Rust line 893
// ready to drag state only occurs on click count 1

// Rust line 1066
// We need horizontal width of text
