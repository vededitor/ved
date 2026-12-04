// SPDX-License-Identifier: GPL-3.0-or-later
module debuggerrunning

// Rust source line 288.
/// This is used to serialize debugger pane layouts

// Rust source line 289.
/// A SharedString gets converted to a enum and back during serialization/deserialization.

// Rust source line 345.
// Source pane may be the one currently updated, so defer the move.

// Rust source line 739.
// todo(debugger) move this to util and make it so you pass a closure to it that converts a string

// Rust source line 755.
// Some built-in zed tasks wrap their arguments in quotes as they might contain spaces.

// Rust source line 817.
// Some built-in zed tasks wrap their arguments in quotes as they might contain spaces.

// Rust source line 1340.
// Handle special case for NodeJS debug adapter

// Rust source line 1341.
// If the Node binary path is provided (possibly with arguments like --experimental-network-inspection),

// Rust source line 1342.
// we set the command to None

// Rust source line 1343.
// This prevents the NodeJS REPL from appearing, which is not the desired behavior

// Rust source line 1344.
// The expected usage is for users to provide their own Node command, e.g., `node test.js`

// Rust source line 1345.
// This allows the NodeJS debug client to attach correctly
