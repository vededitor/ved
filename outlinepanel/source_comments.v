// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

// Exact production comments from the pinned source, indexed by physical line.
// Source-local implementation comments also appear alongside the V logic.

// outline_panel.rs:L68:C001
// /// Collapses all entries in the outline tree.

// outline_panel.rs:L70:C002
// /// Collapses the currently selected entry.

// outline_panel.rs:L72:C003
// /// Expands all entries in the outline tree.

// outline_panel.rs:L74:C004
// /// Expands the currently selected entry.

// outline_panel.rs:L76:C005
// /// Folds the selected directory.

// outline_panel.rs:L78:C006
// /// Opens the selected entry in the editor.

// outline_panel.rs:L80:C007
// /// Reveals the selected item in the system file manager.

// outline_panel.rs:L82:C008
// /// Scroll half a page upwards

// outline_panel.rs:L84:C009
// /// Scroll half a page downwards

// outline_panel.rs:L86:C010
// /// Scroll until the cursor displays at the center

// outline_panel.rs:L88:C011
// /// Scroll until the cursor displays at the top

// outline_panel.rs:L90:C012
// /// Scroll until the cursor displays at the bottom

// outline_panel.rs:L92:C013
// /// Selects the parent of the current entry.

// outline_panel.rs:L94:C014
// /// Toggles the pin status of the active editor.

// outline_panel.rs:L96:C015
// /// Toggles showing symbols, excerpts and search matches for multi-buffer views.

// outline_panel.rs:L98:C016
// /// Unfolds the selected directory.

// outline_panel.rs:L100:C017
// /// Toggles the outline panel.

// outline_panel.rs:L102:C018
// /// Toggles focus on the outline panel.

// outline_panel.rs:L287:C019
// //

// outline_panel.rs:L668:C020
// // TODO: collapse the inner enums into panel entry

// outline_panel.rs:L1016:C021
// // Defer to avoid updating the panel while the workspace is still being updated.

// outline_panel.rs:L3072:C022
// // Stop propagation to prevent the catch-all context menu for the project

// outline_panel.rs:L3073:C023
// // panel from being deployed.

// outline_panel.rs:L3455:C024
// // We'll apply the expansion depth after outlines are loaded

// outline_panel.rs:L3712:C025
// // An outline item's range can extend to the same row the next

// outline_panel.rs:L3713:C026
// // item starts on, so when the cursor is at the start of that

// outline_panel.rs:L3714:C027
// // row, prefer the item that starts there over any item whose

// outline_panel.rs:L3715:C028
// // range merely overlaps that row.

// outline_panel.rs:L3972:C029
// // Hide-symbols mode never renders outline rows, so fetching outlines would be wasted

// outline_panel.rs:L3973:C030
// // work; `update_fs_entries`'s completion only refreshes cached entries once this is

// outline_panel.rs:L3974:C031
// // empty, so the gate has to live here rather than in `fetch_outdated_outlines` alone.
