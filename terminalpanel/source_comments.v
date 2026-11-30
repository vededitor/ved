// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module terminalpanel

// terminal_panel.rs:L48:C001
// /// Toggles the terminal panel.

// terminal_panel.rs:L50:C002
// /// Toggles focus on the terminal panel.

// terminal_panel.rs:L163:C003
// // We want the focus to go back to terminal panel once task modal is dismissed,

// terminal_panel.rs:L164:C004
// // hence we focus that first. Otherwise, we'd end up without a focused element, as

// terminal_panel.rs:L165:C005
// // context menu will be gone the moment we spawn the modal.

// terminal_panel.rs:L359:C006
// // Since panels/docks are loaded outside from the workspace, we cleanup here, instead of through the workspace.

// terminal_panel.rs:L438:C007
// // The workspace only emits item events for its center panes, so

// terminal_panel.rs:L439:C008
// // forward them for the terminal panel's panes too, letting

// terminal_panel.rs:L440:C009
// // listeners like the tab switcher see terminals being closed.

// terminal_panel.rs:L750:C010
// /// Create a new Terminal in the current working directory or the user's home directory

// terminal_panel.rs:L880:C011
// // Don't steal focus from an open modal (e.g. the command palette):

// terminal_panel.rs:L881:C012
// // a background terminal can finish starting up after the user has

// terminal_panel.rs:L882:C013
// // moved on, and focusing it would dismiss whatever they opened.

// terminal_panel.rs:L1224:C014
// /// Returns all panes in the terminal panel.

// terminal_panel.rs:L1229:C015
// /// Returns all non-empty terminal selections from all terminal views in all panes.

// terminal_panel.rs:L1298:C016
// /// Prepares a `SpawnInTerminal` by computing the command, args, and command_label

// terminal_panel.rs:L1299:C017
// /// based on the shell configuration. This is a pure function that can be tested

// terminal_panel.rs:L1300:C018
// /// without spawning actual terminals.
