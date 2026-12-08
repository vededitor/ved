// SPDX-License-Identifier: GPL-3.0-or-later
module tabularparser

// Placeholder for the workspace log backend. All source warning/debug calls
// stay at their original control-flow points; a native host supplies the sink.
pub fn host_log_warning(message &string) { _ = message }

pub fn host_log_debug(message &string) { _ = message }
