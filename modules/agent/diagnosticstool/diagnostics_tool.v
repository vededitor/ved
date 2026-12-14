// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/agent/src/tools/diagnostics_tool.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module diagnosticstool

import sync.arc
import modules.foundation.utilmarkdown

pub struct DiagnosticsToolInput implements IClone {
pub:
	path ?string
}

pub struct ProjectHandle { pub: id u64 }

pub struct DiagnosticsTool {
	project arc.Arc[ProjectHandle]
}

pub fn new(project ProjectHandle) DiagnosticsTool {
	return DiagnosticsTool{ project: arc.new(project) }
}

pub enum ToolKind { read }
pub const name = 'diagnostics'

pub fn kind() ToolKind { return .read }

pub struct ToolCallEventStream {
pub:
	cancelled chan bool
}

pub fn new_event_stream() ToolCallEventStream {
	return ToolCallEventStream{ cancelled: chan bool{cap: 1} }
}

pub fn (stream &ToolCallEventStream) cancel() {
	select {
		stream.cancelled <- true {}
		else {}
	}
}

pub struct TaskResult[T] {
pub:
	value T
	error_message string
}

// A channel is the UI2 executor/future bridge. Cancellation competes with the
// pending operation itself; it is not a check made only after work completes.
pub fn with_cancellation[T](future chan TaskResult[T], stream &ToolCallEventStream) !TaskResult[T] {
	select {
		result := <-future {
			return result
		}
		_ := <-stream.cancelled { return error('Diagnostics cancelled by user') }
	}
	return error('diagnostics task ended without a result')
}

pub fn (result TaskResult[T]) unwrap[T]() !T {
	if result.error_message != '' { return error(result.error_message.clone()) }
	return result.value
}

pub fn ready[T](value T) chan TaskResult[T] {
	task := chan TaskResult[T]{cap: 1}
	task <- TaskResult[T]{ value: value }
	return task
}

pub fn failed[T](message string) chan TaskResult[T] {
	task := chan TaskResult[T]{cap: 1}
	task <- TaskResult[T]{ error_message: message }
	return task
}

pub fn freshness_message(refreshed bool) string {
	return if refreshed { 'Diagnostics successfully refreshed.' } else { 'Failed to refresh diagnostics. Diagnostics may be stale.' }
}

pub struct BufferHandle implements IClone { pub: path string }
pub enum DiagnosticSeverity { error warning information hint }

pub struct Diagnostic implements IClone {
pub:
	severity DiagnosticSeverity
	start_row int
	message string
}

pub struct DiagnosticGroup implements IClone {
pub:
	entries []Diagnostic
	primary_index int
}

pub struct DiagnosticSummary implements IClone {
pub:
	absolute_path string
	error_count int
	warning_count int
	worktree_found bool = true
}

// Typed placeholders for Project, LspStore, BufferSnapshot and the UI2 async
// app executor. Implementations must return independently owned snapshots and
// resolve project-relative paths without borrowing temporary storage.
pub interface ProjectAdapter {
	find_project_path(project_id u64, path &string) ?string
	snapshot(project_id u64, buffer &BufferHandle) ![]DiagnosticGroup
	diagnostic_summaries(project_id u64) []DiagnosticSummary
mut:
	open_buffer(project_id u64, path &string) chan TaskResult[BufferHandle]
	pull_diagnostics_for_buffer(project_id u64, buffer &BufferHandle) chan TaskResult[bool]
	pull_workspace_diagnostics_once(project_id u64) chan TaskResult[bool]
	warn(message &string)
}

pub fn pull_diagnostics(project_id u64, path ?string, stream &ToolCallEventStream, mut project ProjectAdapter) !bool {
	if path_value := path {
		project_path := project.find_project_path(project_id, &path_value) or {
			return error('Could not find path ${path_value} in project')
		}
		opened := with_cancellation(project.open_buffer(project_id, &project_path), stream)!
		buffer := opened.unwrap()!
		pull := project.pull_diagnostics_for_buffer(project_id, &buffer)
		pulled := with_cancellation(pull, stream)!
		if pulled.error_message != '' {
			warning := 'Failed to pull diagnostics, using cached: ${pulled.error_message}'
			project.warn(&warning)
			return false
		}
		// Rust's buffer pull returns Result<()>: success is independent of the
		// bridge's unused boolean payload.
		return true
	}
	pulled := with_cancellation(project.pull_workspace_diagnostics_once(project_id), stream)!
	succeeded := pulled.unwrap()!
	if !succeeded {
		warning := 'Failed to pull workspace diagnostics, using cached'
		project.warn(&warning)
	}
	return succeeded
}

pub fn (_ &DiagnosticsTool) initial_title(input ?DiagnosticsToolInput) string {
	if parsed := input {
		if path := parsed.path {
			if path.len > 0 {
				markdown := utilmarkdown.new_inline_code(&path)
				return 'Check diagnostics for ${markdown.str()}'
			}
		}
	}
	return 'Check project diagnostics'
}

// The Arc retains project identity while futures run. UI2 supplies its live
// project adapter; owned inputs/snapshots cross the task boundary explicitly.
pub fn (tool &DiagnosticsTool) run(input DiagnosticsToolInput, stream &ToolCallEventStream, mut project ProjectAdapter) !string {
	retained := tool.project.clone()
	project_id := retained.get().id
	if path := input.path {
		if path.len > 0 {
			refreshed := pull_diagnostics(project_id, path.clone(), stream, mut project)!
			project_path := project.find_project_path(project_id, &path) or {
				return error('Could not find path ${path} in project')
			}
			opened := with_cancellation(project.open_buffer(project_id, &project_path), stream)!
			buffer := opened.unwrap()!
			groups := project.snapshot(project_id, &buffer)!
			mut lines := []string{}
			for group in groups {
				if group.primary_index < 0 || group.primary_index >= group.entries.len {
					return error('invalid diagnostic group primary index')
				}
				entry := &group.entries[group.primary_index]
				severity := match entry.severity {
					.error { 'error' }
					.warning { 'warning' }
					else { continue }
				}
				lines << '${severity} at line ${entry.start_row + 1}: ${entry.message}\n'
			}
			freshness := freshness_message(refreshed)
			if lines.len == 0 { return '${freshness}\n\nFile doesn\'t have errors or warnings!' }
			return '${freshness}\n\n${lines.join("")}'
		}
	}
	refreshed := pull_diagnostics(project_id, none, stream, mut project)!
	mut output := []string{}
	for summary in project.diagnostic_summaries(project_id) {
		if (summary.error_count > 0 || summary.warning_count > 0) && summary.worktree_found {
			output << '${summary.absolute_path}: ${summary.error_count} error(s), ${summary.warning_count} warning(s)\n'
		}
	}
	freshness := freshness_message(refreshed)
	if output.len == 0 { return '${freshness}\n\nNo errors or warnings found in the project.' }
	return '${freshness}\n\n${output.join("")}'
}

// ToolInput::recv is a distinct future: parsing/input-channel failures are
// propagated before the diagnostics tasks are started.
pub fn (tool &DiagnosticsTool) run_from_input(input chan TaskResult[DiagnosticsToolInput], stream &ToolCallEventStream, mut project ProjectAdapter) !string {
	received := <-input
	return tool.run(received.unwrap()!, stream, mut project)
}
