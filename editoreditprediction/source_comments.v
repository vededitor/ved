// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module editoreditprediction

// edit_prediction.rs:L24:C001
// // TODO could be a language::Anchor?

// edit_prediction.rs:L26:C002
// /// Predicted cursor position as (anchor, offset_from_anchor).

// edit_prediction.rs:L27:C003
// /// The anchor is in multibuffer coordinates; after applying edits,

// edit_prediction.rs:L28:C004
// /// resolve the anchor and add the offset to get the final cursor position.

// edit_prediction.rs:L34:C005
// /// Move to a specific location in the active editor

// edit_prediction.rs:L39:C006
// /// Move to a specific location in a different editor (not the active one)

// edit_prediction.rs:L68:C007
// /// Modifier is not pressed

// edit_prediction.rs:L70:C008
// /// Modifier pressed

// edit_prediction.rs:L400:C009
// // Highlight and request scroll

// edit_prediction.rs:L449:C010
// // Compute fallback cursor position BEFORE applying the edit,

// edit_prediction.rs:L450:C011
// // so the anchor tracks through the edit correctly

// edit_prediction.rs:L467:C012
// // Resolve cursor position after the edit is applied

// edit_prediction.rs:L469:C013
// // The anchor tracks through the edit, then we add the offset

// edit_prediction.rs:L609:C014
// /// Returns true when we're displaying the edit prediction popover below the cursor

// edit_prediction.rs:L610:C015
// /// like we are not previewing and the LSP autocomplete menu is visible

// edit_prediction.rs:L611:C016
// /// or we are in `when_holding_modifier` mode.

// edit_prediction.rs:L829:C017
// // Check project-level disable_ai setting for the current buffer

// edit_prediction.rs:L1267:C018
// // TODO [zeta2] custom icon for external jump?

// edit_prediction.rs:L1999:C019
// // Fallback for providers without edit_preview

// edit_prediction.rs:L2030:C020
// // Workaround: For some reason, there's a gap if we don't do this

// edit_prediction.rs:L2112:C021
// // Place the edit popover adjacent to the edit if there is a location

// edit_prediction.rs:L2113:C022
// // available that is onscreen and does not obscure the cursor. Otherwise,

// edit_prediction.rs:L2114:C023
// // place it adjacent to the cursor.

// edit_prediction.rs:L2146:C024
// // Do not return an element, since it will already be drawn due to defer_draw.

// edit_prediction.rs:L2560:C025
// // Fallback for providers that don't provide edit_preview (like Copilot)

// edit_prediction.rs:L2561:C026
// // Just show the raw edit text with basic styling
