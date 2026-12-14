// SPDX-License-Identifier: GPL-3.0-or-later
module entryviewstate

pub struct MessageCallback implements Owned {
	target      WeakHandle
	entry_index u64
}

pub fn (callback &MessageCallback) invoke(editor Handle, event &MessageEvent, mut runtime Runtime) {
	mut owner := editor
	defer { owner.drop() }
	mut target := callback.target.upgrade() or { return }
	defer { target.drop() }
	runtime.emit(&target, EntryViewEvent{
		entry_index:     callback.entry_index
		kind:            .message_editor_event
		message_editors: [owner.clone()]
		message_events:  [event.clone()]
	})
}

pub struct DiffCallback implements Owned {
	target      WeakHandle
	entry_index u64
	diff        Handle
	multibuffer Handle
}

pub fn (callback &DiffCallback) invoke(event &EditorEvent, mut runtime Runtime) {
	mut target := callback.target.upgrade() or { return }
	defer { target.drop() }
	if event.kind != .open_excerpts_requested || event.selections_by_buffer.len == 0 { return }
	selection := &event.selections_by_buffer[0]
	mut buffer := runtime.multibuffer_buffer(&callback.multibuffer, selection.buffer_id) or { return }
	defer { buffer.drop() }
	if selection.ranges.len == 0 { return }
	position := runtime.offset_to_point(&buffer, selection.ranges[0].start)
	path := runtime.diff_file_path(&callback.diff) or { return }
	runtime.emit(&target, EntryViewEvent{
		entry_index: callback.entry_index
		kind:        .open_diff_location
		path:        path
		position:    position
		split:       event.split
	})
}

pub const terminal_content_top_padding = f32(0.5)

pub fn create_terminal(workspace WeakHandle, project WeakHandle, terminal Handle, mut runtime Runtime) Handle {
	mut owner := terminal
	defer { owner.drop() }
	read_only := !runtime.terminal_is_process_backed(&owner)
	inner := runtime.terminal_inner(&owner)
	return runtime.new_terminal_view(inner, workspace, project, TerminalOptions{
		read_only:                read_only
		background_corners:       true
		bottom_left_rems:         0.375
		bottom_right_rems:        0.375
		content_top_padding_rems: terminal_content_top_padding
		embedded_max_lines:       u64(1000)
	})
}

pub fn create_multibuffer_diff_editor(multibuffer Handle, mut runtime Runtime) Handle {
	style := diff_editor_text_style_refinement(mut runtime)
	return runtime.new_diff_editor(multibuffer, DiffEditorOptions{
		full_mode:                          true
		size_by_content:                    true
		diagnostics_severity_off:           true
		minimap_disabled:                   true
		soft_wrap_none:                     true
		forbid_vertical_scroll:             true
		read_only:                          true
		delegate_open_excerpts:             true
		expand_all_diff_hunks:              true
		hidden_unstaged_diff_hunk_renderer: true
		text_style:                         style
	})
}

pub fn diff_editor_text_style_refinement(mut runtime Runtime) TextStyleRefinement {
	return TextStyleRefinement{ has_font_size: true, font_size_px: runtime.small_text_rems() * runtime.agent_ui_font_size_px() }
}
