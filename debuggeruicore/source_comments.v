// SPDX-License-Identifier: GPL-3.0-or-later
module debuggeruicore

// Exact comment inventory from the pinned Rust production source.
// Let's see the diff-test in action.
/// Starts a new debugging session.
/// Continues all threads until the next breakpoint.
/// Continues the selected thread until the next breakpoint.
/// Detaches the debugger from the running process.
/// Pauses the currently running program.
/// Restarts the current debugging session.
/// Reruns the current debugging session with the same configuration.
/// Steps into the next function call.
/// Steps over the current line.
/// Steps out of the current function.
/// Steps back to the previous statement.
/// Stops the debugging session.
/// Toggles whether to ignore all breakpoints.
/// Clears all breakpoints in the project.
/// Focuses on the debugger console panel.
/// Focuses on the variables panel.
/// Focuses on the breakpoint list panel.
/// Focuses on the call stack frames panel.
/// Focuses on the loaded modules panel.
/// Focuses on the loaded sources panel.
/// Focuses on the terminal panel.
/// Toggles the thread picker dropdown.
/// Toggles the session picker dropdown.
/// Reruns the last debugging session.
/// Toggles expansion of the selected item in the debugger UI.
/// Toggle the user frame filter in the stack frame list
/// When toggled on, only frames from the user's code are shown
/// When toggled off, all frames are shown
/// Set a data breakpoint on the selected variable or memory region.
/// The type of data breakpoint
/// Read & Write
/// Read
/// Write
/// Copies debug adapter launch arguments to clipboard.
