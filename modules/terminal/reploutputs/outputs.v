// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/repl/src/outputs.rs.
module reploutputs

import modules.terminal.repltable
import sync.arc

/// When deciding what to render from a collection of mediatypes, we need to rank them in order of importance
pub fn rank_mime_type(kind MediaKind) int {
	return match kind {
		.data_table { 7 }
		.html { 6 }
		.json { 5 }
		.png { 4 }
		.jpeg { 3 }
		.markdown { 2 }
		.plain { 1 }
		// All other media types are not supported in Zed at this time
		.unsupported { 0 }
	}
}

pub struct Output {
pub:
	kind    ContentKind
	handle  ?arc.Arc[NativeEntity]
	display ?string
	ename   string
	evalue  string
	message string
}

pub enum NotebookKind {
	stream
	display_data
	error_output
}

pub struct NotebookOutput {
pub:
	kind      NotebookKind
	name      string
	text      string
	data      Media
	metadata  map[string]string
	ename     string
	evalue    string
	traceback []string
}

pub fn (output &Output) to_nbformat(mut host Host) ?NotebookOutput {
	match output.kind {
		.stream {
			handle := output.handle or { return none }
			return NotebookOutput{ kind: .stream, name: 'stdout'.to_owned(), text: host.full_text(handle.get().id) }
		}
		.plain {
			handle := output.handle or { return none }
			return NotebookOutput{ kind: .display_data, data: Media{ items: [MediaItem{ kind: .plain, value: host.full_text(handle.get().id) }] } }
		}
		.error_output {
			handle := output.handle or { return none }
			text := host.full_text(handle.get().id)
			return NotebookOutput{ kind: .error_output, ename: output.ename.clone(), evalue: output.evalue.clone(), traceback: rust_lines(&text) }
		}
		else { return none }
	}
}

fn rust_lines(text &string) []string {
	mut rows := []string{}
	mut start := 0
	for index in 0 .. text.len {
		if (*text)[index] != `\n` { continue }
		mut end := index
		if end > start && (*text)[end - 1] == `\r` { end-- }
		rows << (*text)[start..end]
		start = index + 1
	}
	if start < text.len { rows << (*text)[start..] }
	return rows
}

pub enum ControlKind {
	copy_output
	open_output
	copy_full_error
	open_full_error
}

pub struct OutputControl {
pub:
	kind         ControlKind
	element_id   string
	tooltip      string
	transparent  bool
	padding_left int = 1
	handle       arc.Arc[NativeEntity]
	workspace    arc.Weak[NativeEntity]
	ename        string
	evalue       string
	// Copy Full Error captures text at render time, just like CopyButton::new.
	clipboard_text string
}

pub fn (control &OutputControl) activate(mut host Host) {
	id := control.handle.get().id
	match control.kind {
		.copy_output {
			if item := host.clipboard_content(id) { host.write_to_clipboard(item) }
		}
		.open_output {
			if buffer := host.buffer_content(id) {
				multibuffer := host.new_multibuffer(buffer)
				title := 'REPL Output'
				host.set_multibuffer_title(multibuffer.get().id, &title)
				editor := host.new_editor(multibuffer)
				if mut workspace := control.workspace.upgrade() {
					defer { workspace.drop() }
					host.add_item_to_active_pane(workspace.get().id, editor, true)
				}
			}
		}
		.copy_full_error {
			host.write_to_clipboard(ClipboardItem{ text: control.clipboard_text.clone() })
		}
		.open_full_error {
			if mut workspace := control.workspace.upgrade() {
				defer { workspace.drop() }
				trace := host.full_text(id)
				text := '${control.ename}: ${control.evalue}\n${trace}'
				buffer := host.new_local_buffer(text, true, true)
				multibuffer := host.new_multibuffer(buffer)
				title := 'Full Error'
				host.set_multibuffer_title(multibuffer.get().id, &title)
				editor := host.new_editor(multibuffer)
				host.add_item_to_active_pane(workspace.get().id, editor, true)
			}
		}
	}
}

pub fn render_output_controls(handle arc.Arc[NativeEntity], workspace arc.Weak[NativeEntity], mut host Host) []OutputControl {
	id := handle.get().id
	if !host.has_clipboard_content(id) && !host.has_buffer_content(id) { return []OutputControl{} }
	mut controls := []OutputControl{}
	if host.has_clipboard_content(id) {
		controls << OutputControl{ kind: .copy_output, element_id: 'copy-output-${id}', tooltip: 'Copy Output'.to_owned(), handle: handle.clone(), workspace: workspace.clone() }
	}
	if host.has_buffer_content(id) {
		controls << OutputControl{ kind: .open_output, element_id: 'open-in-buffer'.to_owned(), tooltip: 'Open in Buffer'.to_owned(), transparent: true, handle: handle.clone(), workspace: workspace.clone() }
	}
	return controls
}

pub struct OutputVisual {
pub:
	kind   ContentKind
	handle ?arc.Arc[NativeEntity]
	text   string
}

pub fn (output &Output) content(mut host Host) ?OutputVisual {
	if output.kind == .clear_wait { return none }
	if output.kind == .message {
		return OutputVisual{ kind: .message, text: output.message.clone() }
	}
	if output.handle == none { return none }
	if output.kind == .error_output {
		element := host.render_error(&output.ename, &output.evalue, output.handle.get().id) or { return none }
		return OutputVisual{ kind: .error_output, handle: element }
	}
	return OutputVisual{ kind: output.kind, handle: output.handle.clone() }
}

pub struct RenderedOutput {
pub:
	id                      string = 'output-content'
	full_width              bool   = true
	items_start             bool   = true
	horizontal_scroll       bool
	overflow_hidden         bool
	content_flex_one        bool
	content_full_width      bool
	content_overflow_hidden bool
	max_width               ?f32
	content                 ?OutputVisual
	controls                []OutputControl
}

pub fn (output &Output) render(workspace arc.Weak[NativeEntity], mut host Host) RenderedOutput {
	settings := host.settings()
	max_width := host.max_width_for_columns(settings.max_columns)
	content := output.content(mut host)
	table := output.kind == .table
	mut controls := []OutputControl{}
	if output.kind == .error_output {
		if output.handle != none {
			trace := host.full_text(output.handle.get().id)
			full_error := '${output.ename}: ${output.evalue}\n${trace}'
			controls << OutputControl{ kind: .copy_full_error, element_id: 'copy-full-error'.to_owned(), tooltip: 'Copy Full Error'.to_owned(), handle: output.handle.clone(), workspace: workspace.clone(), clipboard_text: full_error }
			controls << OutputControl{ kind: .open_full_error, element_id: 'open-full-error-in-buffer-traceback'.to_owned(), tooltip: 'Open Full Error in Buffer'.to_owned(), transparent: true, handle: output.handle.clone(), workspace: workspace.clone(), ename: output.ename.clone(), evalue: output.evalue.clone() }
		}
	} else if output.kind != .message && output.kind != .clear_wait {
		if output.handle != none {
			controls = render_output_controls(output.handle.clone(), workspace.clone(), mut host)
		}
	}
	return RenderedOutput{ horizontal_scroll: table, overflow_hidden: !table, content_flex_one: !table, content_full_width: !table, content_overflow_hidden: !table, max_width: max_width, content: content, controls: controls }
}

pub fn (output &Output) display_id() ?string {
	match output.kind {
		.plain, .image, .table, .markdown, .json {
			if id := output.display { return id.clone() }
			return none
		}
		else { return none }
	}
}

pub fn new_output(data &Media, display_id ?string, mut host Host) Output {
	mut richest := -1
	mut rank := -1
	for index in 0 .. data.items.len {
		score := rank_mime_type(data.items[index].kind)
		// Iterator::max_by_key chooses the last value on ties.
		if score >= rank {
			rank = score
			richest = index
		}
	}
	if richest < 0 { return Output{ kind: .message, message: 'Unsupported media type'.to_owned() } }
	media := &data.items[richest]
	match media.kind {
		.json {
			handle := host.new_json(&media.value) or { return Output{ kind: .message, message: 'Failed to parse JSON'.to_owned() } }
			return Output{ kind: .json, handle: handle, display: display_id }
		}
		.plain {
			return Output{ kind: .plain, handle: host.new_terminal(&media.value), display: display_id }
		}
		.markdown {
			return Output{ kind: .markdown, handle: host.new_markdown(&media.value), display: display_id }
		}
		.png, .jpeg {
			handle := host.new_image(&media.value) or { return Output{ kind: .message, message: 'Failed to load image: ${err}' } }
			return Output{ kind: .image, handle: handle, display: display_id }
		}
		.data_table {
			view := repltable.new(&media.value, mut host) or {
				return Output{ kind: .message, message: 'Failed to parse table'.to_owned() }
			}
			return Output{ kind: .table, handle: host.new_table(view), display: display_id }
		}
		.html { return html_output(&media.value, display_id, mut host) }
		// Any other media types are not supported
		else { return Output{ kind: .message, message: 'Unsupported media type'.to_owned() } }
	}
}

// Keep the borrowed converted text in a single lexical cleanup scope.
fn html_output(html &string, display_id ?string, mut host Host) Output {
	text := host.html_to_markdown(html) or { return Output{ kind: .plain, handle: host.new_terminal(html), display: display_id } }
	handle := host.new_markdown(&text)
	return Output{ kind: .markdown, handle: handle, display: display_id }
}

pub fn (output &Output) clone_handle() ?arc.Arc[NativeEntity] {
	if output.handle != none { return output.handle.clone() }
	return none
}
