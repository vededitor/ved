// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module terminalview

// Indexed source comments. Typed adapter and ownership explanations accompany the V bodies.

// terminal_view.rs:L80:C001
// /// Sends the specified text directly to the terminal.

// terminal_view.rs:L85:C002
// /// Sends a keystroke sequence to the terminal.

// terminal_view.rs:L93:C003
// /// Reruns the last executed task in the terminal.

// terminal_view.rs:L98:C004
// /// Renames the terminal tab.

// terminal_view.rs:L125:C005
// ///A terminal view, maintains the PTY's file handles and communicates with the terminal

// terminal_view.rs:L131:C006
// //Currently using iTerm bell, show bell emoji in tab until input is received

// terminal_view.rs:L137:C007
// /// Corner radii for the terminal's background, for when it's embedded in a

// terminal_view.rs:L138:C008
// /// container with rounded corners.

// terminal_view.rs:L139:C009
// ///

// terminal_view.rs:L140:C010
// /// GPUI can't clip children to rounded corners, so without this the square

// terminal_view.rs:L141:C011
// /// background paints over the container's corners. Only the background is

// terminal_view.rs:L142:C012
// /// rounded, terminal content isn't clipped.

// terminal_view.rs:L146:C013
// // Explicit override for whether workspace-specific context menu actions are shown.

// terminal_view.rs:L147:C014
// // When `None`, visibility is derived from `mode` (hidden for embedded terminals).

// terminal_view.rs:L209:C015
// ///Create a new Terminal in the current working directory or the user's home directory

// terminal_view.rs:L308:C016
// /// Enable 'embedded' mode where the terminal displays the full content with an optional limit of lines.

// terminal_view.rs:L320:C017
// /// Rounds the background without clipping terminal content to the corners.

// terminal_view.rs:L354:C018
// /// Fixes the view's input policy at construction, without restricting producer output

// terminal_view.rs:L355:C019
// /// or local navigation.

// terminal_view.rs:L369:C020
// /// Explicitly override whether workspace-specific context menu actions (e.g. creating or

// terminal_view.rs:L370:C021
// /// closing terminal tabs, inline assist) are shown.

// terminal_view.rs:L371:C022
// ///

// terminal_view.rs:L372:C023
// /// This lets hosts that aren't workspace panes (such as the agent panel) hide these

// terminal_view.rs:L373:C024
// /// actions without `terminal_view` needing to know about those hosts. When never called,

// terminal_view.rs:L374:C025
// /// visibility is derived from the terminal's `mode`.

// terminal_view.rs:L387:C026
// /// Returns the current `ContentMode` depending on the set `TerminalMode` and the current number of lines

// terminal_view.rs:L388:C027
// ///

// terminal_view.rs:L389:C028
// /// Note: Even in embedded mode, the terminal will fallback to scrollable when its content exceeds `MAX_EMBEDDED_LINES`

// terminal_view.rs:L419:C029
// /// Sets the marked (pre-edit) text from the IME.

// terminal_view.rs:L431:C030
// /// Gets the current marked range (UTF-16).

// terminal_view.rs:L438:C031
// /// Clears the marked (pre-edit) text state.

// terminal_view.rs:L446:C032
// /// Commits (sends) the given text to the PTY. Called by InputHandler::replace_text_in_range.

// terminal_view.rs:L506:C033
// // Only set custom_title if the text differs from the terminal's dynamic title.

// terminal_view.rs:L507:C034
// // This prevents subtle layout changes when clicking away without making changes.

// terminal_view.rs:L541:C035
// // Defer to let focus settle (avoids canceling during double-click).

// terminal_view.rs:L909:C036
// // Hide cursor when in embedded mode and not focused (read-only output like Agent panel)

// terminal_view.rs:L916:C037
// // For Standalone mode: always show cursor when not focused or in special modes

// terminal_view.rs:L928:C038
// // When focused, check blinking settings and blink manager state

// terminal_view.rs:L963:C039
// ///Attempt to paste the clipboard into the terminal

// terminal_view.rs:L969:C040
// /// Specific handler for the [`editor::actions::Copy`] action in order for

// terminal_view.rs:L970:C041
// /// the `Edit > Copy` menu item to not be disabled, as the app expects a

// terminal_view.rs:L971:C042
// /// handler for this action in order to enable/disable the menu item.

// terminal_view.rs:L981:C043
// ///Attempt to paste the clipboard into the terminal

// terminal_view.rs:L1006:C044
// /// Specific handler for the [`editor::actions::Paste`] action in order for

// terminal_view.rs:L1007:C045
// /// the `Edit > Paste` menu item to not be disabled, as the app expects a

// terminal_view.rs:L1008:C046
// /// handler for this action in order to enable/disable the menu item.

// terminal_view.rs:L1018:C047
// ///Attempt to paste the clipboard text into the terminal

// terminal_view.rs:L1033:C048
// /// Emits a raw Ctrl+V so TUI agents can read the OS clipboard directly

// terminal_view.rs:L1034:C049
// /// and attach images using their native workflows.

// terminal_view.rs:L1114:C050
// //LNM is apparently the name for this. https://vt100.net/docs/vt510-rm/LNM.html

// terminal_view.rs:L1252:C051
// // If in terminal-controlled mode and focused, update blink manager

// terminal_view.rs:L1365:C052
// /// Attempts to process a keystroke in the terminal. Returns true if handled.

// terminal_view.rs:L1366:C053
// ///

// terminal_view.rs:L1367:C054
// /// In vi mode, explicitly triggers a re-render because vi navigation (like j/k)

// terminal_view.rs:L1368:C055
// /// updates the cursor locally without sending data to the shell, so there's no

// terminal_view.rs:L1369:C056
// /// shell output to automatically trigger a re-render.

// terminal_view.rs:L1440:C057
// // TODO: this should be moved out of render

// terminal_view.rs:L1515:C058
// // TODO: Oddly this wrapper div is needed for TerminalElement to not steal events from the context menu

// terminal_view.rs:L1784:C059
// // Defer the split and move to avoid a re-entrancy panic: the pane

// terminal_view.rs:L1785:C060
// // may be the one currently being updated, and moving the item

// terminal_view.rs:L1786:C061
// // updates it.

// terminal_view.rs:L2108:C062
// /// Clear stored matches

// terminal_view.rs:L2113:C063
// /// Store matches returned from find_matches somewhere for rendering

// terminal_view.rs:L2126:C064
// /// Returns the selection content to pre-load into this search

// terminal_view.rs:L2141:C065
// /// Focus match at given index into the Vec of matches

// terminal_view.rs:L2155:C066
// /// Add selections for all matches given.

// terminal_view.rs:L2168:C067
// /// Get all of the matches for this query, should be done on the background

// terminal_view.rs:L2183:C068
// /// Reports back to the search toolbar what the active match should be (the selection)

// terminal_view.rs:L2192:C069
// // Selection head might have a value if there's a selection that isn't

// terminal_view.rs:L2193:C070
// // associated with a match. Therefore, if there are no matches, we should

// terminal_view.rs:L2194:C071
// // report None, no matter the state of the terminal

// terminal_view.rs:L2198:C072
// // If selection head is contained in a match. Return that match

// terminal_view.rs:L2201:C073
// // If no selection before selection head, return the first match

// terminal_view.rs:L2216:C074
// // If no selection after selection head, return the last match

// terminal_view.rs:L2231:C075
// // Matches found but no active selection, return the first last one (closest to cursor)

// terminal_view.rs:L2246:C076
// // Replacement is not supported in terminal view, so this is a no-op.

// terminal_view.rs:L2250:C077
// /// Gets the working directory for the given workspace, respecting the user's settings.

// terminal_view.rs:L2251:C078
// /// Falls back to home directory when no project directory is available.

// terminal_view.rs:L2252:C079
// ///

// terminal_view.rs:L2253:C080
// /// For remote projects, local-only resolution (home dir fallback, shell expansion,

// terminal_view.rs:L2254:C081
// /// local `is_dir` checks) is skipped -- returning `None` lets the remote shell

// terminal_view.rs:L2255:C082
// /// open in the remote user's home directory by default.

// terminal_view.rs:L2291:C083
// ///Gets the first project's home directory, or the home directory

// terminal_view.rs:L2298:C084
// // If worktree is a file, return its parent directory
