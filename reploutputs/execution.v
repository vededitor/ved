// SPDX-License-Identifier: GPL-3.0-or-later
module reploutputs

import sync.arc

pub struct PendingInput {
pub:
	prompt         string
	password       bool
	editor         arc.Arc[NativeEntity]
	parent_message JupyterMessage
}

/// An ExecutionView shows the outputs of an execution.
/// It can hold zero or more outputs, which the user
/// sees as "the output" for a single execution.
pub struct ExecutionView {
	workspace arc.Weak[NativeEntity]
pub mut:
	outputs       []Output
	status        ExecutionStatus
	pending_input ?PendingInput
}

pub fn new_execution(status ExecutionStatus, workspace arc.Weak[NativeEntity]) ExecutionView {
	return ExecutionView{ status: status, workspace: workspace }
}

pub fn (mut view ExecutionView) submit_input(mut host Host) {
	if pending := view.pending_input {
		value := host.editor_text(pending.editor.get().id)
		display_text := if pending.password {
			'${pending.prompt}${'*'.repeat(value.len)}'
		} else {
			'${pending.prompt}${value}'
		}
		view.outputs << Output{ kind: .message, message: display_text }
		event := InputReplyEvent{ value: value, parent_message: pending.parent_message.clone() }
		// Take before emitting: an event callback may submit another input request.
		view.pending_input = none
		host.emit_input_reply(event)
		host.notify()
	}
}

/// Handle an InputRequest message, storing the full message for replying
pub fn (mut view ExecutionView) handle_input_request(message &JupyterMessage, mut host Host) {
	if message.content.kind != .input_request { return }
	placeholder := 'Type here and press Enter'
	editor := host.new_single_line_editor(&placeholder, message.content.password)
	view.pending_input = PendingInput{ prompt: message.content.prompt.clone(), password: message.content.password, editor: editor, parent_message: message.clone() }
	host.notify()
}

/// Accept a Jupyter message belonging to this execution
pub fn (mut view ExecutionView) push_message(message &MessageContent, mut host Host) {
	mut output := Output{ kind: .clear_wait }
	match message.kind {
		.execute_result, .display_data {
			output = new_output(&message.data, message_display_id(message), mut host)
		}
		.stream_content {
			// Previous stream data will combine together, handling colors, carriage returns, etc
			output = view.apply_terminal_text(&message.text, mut host) or { return }
		}
		.error_output {
			trace := message.traceback.join('\n')
			output = Output{ kind: .error_output, ename: message.ename.clone(), evalue: message.evalue.clone(), handle: host.new_terminal(&trace) }
		}
		.execute_reply {
			for index in 0 .. message.pages.len {
				view.outputs << new_output(&message.pages[index], none, mut host)
			}
			host.notify()
			return
		}
		.clear_output {
			if !message.wait {
				view.outputs.clear()
				host.notify()
				return
			}
			// Create a marker to clear the output after we get in a new output
			output = Output{ kind: .clear_wait }
		}
		.input_request {
			// InputRequest is handled by handle_input_request which needs the full message
			return
		}
		.status {
			view.status = ExecutionStatus{
				kind: match message.state {
					.busy { .executing }
					.idle { .finished }
					.unknown, .other { .unknown }
					.starting { .connecting_to_kernel }
					.restarting, .auto_restarting { .restarting }
					.terminating { .shutting_down }
					.dead { .shutdown }
				}
			}
			if message.state == .idle {
				view.pending_input = none
				if view.outputs.len == 0 {
					host.emit_finished_empty()
				} else if host.settings().inline_output {
					if small := view.get_small_inline_output(mut host) {
						host.emit_finished_small(small)
					}
				}
			}
			host.notify()
			return
		}
		.other { return }
	}
	// Check for a clear output marker as the previous output, so we can clear it out
	if view.outputs.len > 0 && view.outputs[view.outputs.len - 1].kind == .clear_wait {
		view.outputs.clear()
	}
	view.outputs << output
	host.notify()
}

fn message_display_id(message &MessageContent) ?string {
	if value := message.display_id { return value.clone() }
	return none
}

pub fn (mut view ExecutionView) update_display_data(data &Media, display_id &string, mut host Host) {
	mut any := false
	for index in 0 .. view.outputs.len {
		if other := view.outputs[index].display_id() {
			if other == *display_id {
				view.outputs[index] = new_output(data, display_id.clone(), mut host)
				any = true
			}
		}
	}
	if any { host.notify() }
}

/// Check if the output is a single small plain text that can be shown inline.
/// Returns the text if it's suitable for inline display (single line, short enough).
pub fn (view &ExecutionView) get_small_inline_output(mut host Host) ?string {
	// Only consider single outputs
	if view.outputs.len != 1 { return none }
	// Only Plain outputs can be inlined
	if view.outputs[0].kind != .plain { return none }
	handle := view.outputs[0].handle or { return none }
	text := host.full_text(handle.get().id)
	trimmed := rust_trim(&text)
	max_length := host.settings().inline_output_max_length
	// Must be a single line and within the configured max length
	if trimmed.contains('\n') || trimmed.len > max_length { return none }
	return trimmed.clone()
}

pub fn (mut view ExecutionView) apply_terminal_text(text &string, mut host Host) ?Output {
	if view.outputs.len > 0 && view.outputs[view.outputs.len - 1].kind == .stream {
		if mut handle := view.outputs[view.outputs.len - 1].clone_handle() {
			defer { handle.drop() }
			// Don't need to add a new output, we already have a terminal output
			// and can just update the most recent terminal output
			host.append_terminal(handle.get().id, text)
			host.notify_terminal(handle.get().id)
			return none
		}
	}
	return Output{ kind: .stream, handle: host.new_terminal(text) }
}

pub struct StatusVisual {
pub:
	text             string
	icon             string
	muted            bool
	error_color      bool
	small_icon       bool
	rotation_seconds int
	gap              int
}

pub struct PendingVisual {
pub:
	prompt                string
	editor                arc.Arc[NativeEntity]
	confirm_submits_input bool = true
	full_width            bool = true
	label_muted           bool = true
	vertical_gap          int  = 1
	padding_x             int  = 2
	padding_y             int  = 1
	border                int  = 1
	theme_border          bool = true
	rounded_md            bool = true
}

pub struct RenderedExecution {
pub:
	outputs               []RenderedOutput
	pending               ?PendingVisual
	status                ?StatusVisual
	full_width            bool
	empty_vertical_layout bool
	justify_center        bool
	min_height            ?f32
}

pub fn (view &ExecutionView) render(mut host Host) RenderedExecution {
	status := match view.status.kind {
		.connecting_to_kernel {
			StatusVisual{ text: 'Connecting to kernel...'.to_owned(), muted: true }
		}
		.executing {
			StatusVisual{ text: 'Executing...'.to_owned(), icon: 'ArrowCircle'.to_owned(), muted: true, small_icon: true, rotation_seconds: 3, gap: 2 }
		}
		.finished { StatusVisual{ icon: 'Check'.to_owned(), small_icon: true } }
		.unknown { StatusVisual{ text: 'Unknown status'.to_owned(), muted: true } }
		.shutting_down { StatusVisual{ text: 'Kernel shutting down...'.to_owned(), muted: true } }
		.restarting { StatusVisual{ text: 'Kernel restarting...'.to_owned(), muted: true } }
		.shutdown { StatusVisual{ text: 'Kernel shutdown'.to_owned(), muted: true } }
		.queued { StatusVisual{ text: 'Queued...'.to_owned(), muted: true } }
		.kernel_errored {
			StatusVisual{ text: 'Kernel error: ${view.status.message}', error_color: true }
		}
	}
	mut pending := ?PendingVisual(none)
	if input := view.pending_input {
		label := if input.prompt.len == 0 { 'Input:'.to_owned() } else { input.prompt.clone() }
		pending = PendingVisual{ prompt: label, editor: input.editor.clone() }
	}
	if view.outputs.len == 0 && pending == none {
		return RenderedExecution{ status: status, empty_vertical_layout: true, justify_center: true, min_height: host.line_height() }
	}
	mut outputs := []RenderedOutput{}
	for index in 0 .. view.outputs.len {
		outputs << view.outputs[index].render(view.workspace.clone(), mut host)
	}
	if view.status.kind == .executing || view.status.kind == .queued {
		return RenderedExecution{ outputs: outputs, pending: pending, status: status, full_width: true }
	}
	return RenderedExecution{ outputs: outputs, pending: pending, full_width: true }
}

// Rust char::is_whitespace uses Unicode White_Space, not ASCII-only trim.
fn rust_whitespace(value rune) bool {
	return (value >= 0x09 && value <= 0x0d) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

fn rust_trim(text &string) string {
	characters := text.runes()
	mut first := 0
	mut last := characters.len
	for first < last && rust_whitespace(characters[first]) { first++ }
	for last > first && rust_whitespace(characters[last - 1]) { last-- }
	return characters[first..last].string()
}
