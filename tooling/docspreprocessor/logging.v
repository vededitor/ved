// SPDX-License-Identifier: GPL-3.0-or-later
module docspreprocessor

import strconv
import modules.foundation.utilpaths

pub enum LogSetup {
	initialize
	stderr_output
}

pub enum LogLevel {
	info
	warning
	debug
	trace
}

// A logger borrows each complete event for the duration of the callback. Native
// zlog adapters may apply their own level filters or clone events for storage.
pub struct LogEvent implements IClone {
pub:
	level   LogLevel
	scope   string
	message string
}

// The fallback writes directly to stderr and has no global state to initialize.
// A host replacing it receives both source setup operations, in source order.
fn default_log_setup(_ LogSetup) {}

fn stderr_log(event &LogEvent) {
	eprintln('[${event.level}] ${event.scope}: ${event.message}')
}

fn render_log(host &Host, level LogLevel, message string) {
	// This scope carries the context supplied by zlog::scoped!("render").
	event := LogEvent{ level: level, scope: 'render', message: message }
	host.log(&event)
}

fn log_path(path &string) string {
	return utilpaths.debug_os_string(path, native_path_style(), utilpaths.UnicodeHooks{
		is_printable: strconv.is_print
	})
}
