// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import os

fn (editor &Editor) state_request(kind string, payload map[string]string, mut cx EditorContext) u64 {
	return cx.request(EditorRequest{ editor_id: editor.id, project_id: editor.project_id or { 0 }, workspace_id: editor.workspace_id or { 0 }, kind: kind, payload: payload })
}

fn (editor &Editor) state_newest_selection() Selection {
	if editor.selections.len == 0 {
		anchor := editor.buffer.anchor_before(0)
		return Selection{ start: anchor, end: anchor }
	}
	mut newest := editor.selections[0]
	for selection in editor.selections {
		if selection.id >= newest.id { newest = selection }
	}
	return newest
}

fn (buffer &BufferSnapshot) state_buffer_id_at(offset int) ?u64 {
	if buffer.singleton { return buffer.id }
	for excerpt in buffer.excerpts {
		if offset >= excerpt.range.start && offset <= excerpt.range.end { return excerpt.buffer_id }
	}
	return none
}

fn (buffer &BufferSnapshot) state_underlying_anchor(anchor Anchor) ?Anchor {
	position := buffer.resolve_anchor(anchor)
	if buffer.singleton {
		return Anchor{ ...anchor, buffer_id: buffer.id, offset: position, version: buffer.version }
	}
	for excerpt in buffer.excerpts {
		if anchor.excerpt_id != 0 && anchor.excerpt_id != excerpt.id { continue }
		if position >= excerpt.range.start && position <= excerpt.range.end {
			return Anchor{ ...anchor, buffer_id: excerpt.buffer_id, excerpt_id: excerpt.id, offset: excerpt.buffer_range.start + position - excerpt.range.start }
		}
	}
	return none
}

fn (buffer &BufferSnapshot) state_map_anchor(anchor Anchor) ?Anchor {
	if buffer.singleton {
		if anchor.buffer_id != 0 && anchor.buffer_id != buffer.id { return none }
		return Anchor{ ...anchor, buffer_id: buffer.id, version: buffer.version, offset: buffer.clip_offset(anchor.offset, anchor.bias) }
	}
	for excerpt in buffer.excerpts {
		if excerpt.buffer_id == anchor.buffer_id && (anchor.excerpt_id == 0 || anchor.excerpt_id == excerpt.id) && anchor.offset >= excerpt.buffer_range.start && anchor.offset <= excerpt.buffer_range.end {
			return Anchor{ ...anchor, excerpt_id: excerpt.id, offset: excerpt.range.start + anchor.offset - excerpt.buffer_range.start, version: buffer.version }
		}
	}
	return none
}

fn (buffer &BufferSnapshot) state_map_range(range AnchorRange) ?AnchorRange {
	start := buffer.state_map_anchor(range.start) or { return none }
	end := buffer.state_map_anchor(range.end) or { return none }
	return AnchorRange{ start: start, end: end }
}

fn (buffer &BufferSnapshot) state_map_all_ranges(range AnchorRange) []AnchorRange {
	if buffer.singleton {
		if mapped := buffer.state_map_range(range) { return [mapped] }
		return []AnchorRange{}
	}
	mut ranges := []AnchorRange{}
	for excerpt in buffer.excerpts {
		if excerpt.buffer_id != range.start.buffer_id || excerpt.buffer_id != range.end.buffer_id {
			continue
		}
		start := int_max(range.start.offset, excerpt.buffer_range.start)
		end := int_min(range.end.offset, excerpt.buffer_range.end)
		if start > end { continue }
		ranges << AnchorRange{
			start: Anchor{ ...range.start, offset: excerpt.range.start + start - excerpt.buffer_range.start, excerpt_id: excerpt.id, version: buffer.version }
			end:   Anchor{ ...range.end, offset: excerpt.range.start + end - excerpt.buffer_range.start, excerpt_id: excerpt.id, version: buffer.version }
		}
	}
	return ranges
}

// editor.rs:2760
pub fn (editor &Editor) display_snapshot(mut cx EditorContext) DisplaySnapshot {
	return DisplaySnapshot{ ...editor.display, buffer: editor.buffer.snapshot() }
}

// editor.rs:2933-2976
pub fn (editor &Editor) last_bounds() ?StateRect { return editor.state.last_bounds }

pub fn (editor &Editor) last_right_margin() f64 { return editor.state.last_right_margin }

pub fn (editor &Editor) last_horizontal_scrollbar_visible() bool {
	return editor.state.last_horizontal_scrollbar_visible
}

pub fn (editor &Editor) working_directory(cx &EditorContext) ?string {
	if !editor.buffer.singleton { return none }
	if file := editor.buffer.file {
		if file.local && file.absolute_path != '' { return os.dir(file.absolute_path) }
	}
	if path := cx.state_host.file_paths[editor.buffer.id] { return os.dir(path) }
	return none
}

pub fn (editor &Editor) target_file_abs_path(cx &EditorContext) ?string {
	id := editor.active_buffer(cx) or { return none }
	if project_path := cx.state_host.project_paths[id] {
		if editor.project_id == none { return none }
		return cx.state_host.project_absolute_paths[project_path] or { return none }
	}
	if id == editor.buffer.id {
		if file := editor.buffer.file {
			if file.local { return file.absolute_path }
		}
	}
	if info := editor.buffer.buffers[id] {
		if file := info.file {
			if file.local { return file.absolute_path }
		}
	}
	return cx.state_host.file_paths[id] or { return none }
}

pub fn (editor &Editor) selection_menu_enabled(cx &EditorContext) bool {
	return editor.state.show_selection_menu or { cx.state_host.settings.selection_menu }
}

pub fn (mut editor Editor) toggle_selection_menu(mut cx EditorContext) {
	editor.state.show_selection_menu = !editor.selection_menu_enabled(cx)
	cx.notify(editor.id)
}

// editor.rs:3096-3142
pub fn (editor &Editor) leader_id() ?u64 { return editor.state.leader_id }

pub fn (editor &Editor) buffer_snapshot() BufferSnapshot { return editor.buffer.snapshot() }

pub fn (editor &Editor) project() ?u64 { return editor.project_id }

pub fn (editor &Editor) workspace() ?u64 { return editor.workspace_id }

pub fn (editor &Editor) detach_and_notify_err(task_id u64, error_text ?string, mut cx EditorContext) {
	if message := error_text {
		if workspace_id := editor.workspace_id {
			cx.request(EditorRequest{ editor_id: editor.id, workspace_id: workspace_id, task_id: task_id, kind: 'workspace.notify_error', text: message })
		} else {
			cx.errors << message
		}
	}
}

pub fn (editor &Editor) workspace_serialization_id(cx &EditorContext) ?u64 {
	if editor.workspace_id != none && editor.state.buffer_serialization != none {
		return cx.state_host.workspace_serialization_id
	}
	return none
}

pub fn (editor &Editor) title(cx &EditorContext) string {
	if title := editor.buffer.title_override { return title }
	if file := editor.buffer.file { return file.file_name }
	return cx.state_host.file_paths[editor.buffer.id] or { 'untitled' }
}

pub fn (editor &Editor) snapshot(window &EditorWindow, mut cx EditorContext) EditorSnapshot {
	mut author_length := ?int(none)
	if editor.state.show_git_blame_gutter && editor.state.blame_present {
		author_length = editor.state.blame_max_author_length
	}
	mut digits := 0
	if hold := editor.state.search_results_hold { digits = hold.line_number_digits }
	return EditorSnapshot{
		mode:                               editor.mode
		number_deleted_lines:               editor.state.number_deleted_lines
		gutter_hovered:                     editor.events.gutter_hovered
		semantic_tokens_enabled:            editor.events.semantic_token_rules.len > 0
		show_gutter:                        editor.state.show_gutter
		offset_content:                     editor.state.offset_content
		sticky_line_number_digits:          digits
		show_line_numbers:                  editor.state.show_line_numbers
		show_git_diff_gutter:               editor.state.show_git_diff_gutter
		show_code_actions:                  editor.state.show_code_actions
		show_runnables:                     editor.state.show_runnables
		show_bookmarks:                     editor.state.show_bookmarks
		show_breakpoints:                   editor.state.show_breakpoints
		git_blame_gutter_max_author_length: author_length
		display_snapshot:                   editor.display_snapshot(mut cx)
		placeholder_display_snapshot:       editor.state.placeholder_display
		is_focused:                         (window.focused_handle or { 0 }) == editor.focus_handle
		scroll_anchor:                      editor.scroll
		current_line_highlight:             editor.state.current_line_highlight or { cx.settings.current_line_highlight }
	}
}

// editor.rs:3188-3242
pub fn (editor &Editor) language_at(offset int, cx &EditorContext) ?string {
	id := editor.buffer.state_buffer_id_at(offset) or { return none }
	if id == editor.buffer.id && editor.buffer.language != '' { return editor.buffer.language }
	if info := editor.buffer.buffers[id] {
		if info.language != '' { return info.language }
	}
	return cx.state_host.language_names[id] or { return none }
}

pub fn (editor &Editor) file_at(offset int, cx &EditorContext) ?BufferFile {
	id := editor.buffer.state_buffer_id_at(offset) or { return none }
	if id == editor.buffer.id { return editor.buffer.file }
	if info := editor.buffer.buffers[id] { return info.file }
	return none
}

pub fn (editor &Editor) active_buffer(cx &EditorContext) ?u64 {
	anchor := editor.buffer.state_underlying_anchor(editor.state_newest_selection().head()) or { return none }
	return anchor.buffer_id
}

pub fn (editor &Editor) editor_mode() EditorMode { return editor.mode }

pub fn (mut editor Editor) set_mode(mode EditorMode) { editor.mode = mode }

pub fn (editor &Editor) collaboration_hub() ?u64 { return editor.state.collaboration_hub_id }

pub fn (mut editor Editor) set_collaboration_hub(hub u64) {
	editor.state.collaboration_hub_id = hub
}

pub fn (mut editor Editor) set_in_project_search(value bool) {
	editor.state.in_project_search = value
}

pub fn (mut editor Editor) set_search_results_status(status StateSearchStatus, mut cx EditorContext) {
	mut hold := editor.state.search_results_hold or { StateSearchHold{} }
	previous := hold.status
	hold.status = status
	editor.state.search_results_hold = hold
	became_current := previous.stale && !status.stale
	settled := previous.pending && !status.pending
	allow_shrink := !status.stale && (editor.buffer.text.len == 0 || status.query_confirmed && (became_current || settled))
	editor.fit_gutter_line_number_width(allow_shrink, mut cx)
	if previous != status { cx.notify(editor.id) }
}

pub fn (mut editor Editor) fit_gutter_line_number_width(allow_shrink bool, mut cx EditorContext) {
	mut hold := editor.state.search_results_hold or { return }
	mut digits := 0
	if editor.buffer.text.len != 0 {
		mut widest := int_max(cx.state_host.widest_line_number, 1)
		for {
			digits++
			widest /= 10
			if widest == 0 { break }
		}
	}
	if hold.line_number_digits < digits || allow_shrink && hold.line_number_digits != digits {
		hold.line_number_digits = digits
		editor.state.search_results_hold = hold
		cx.notify(editor.id)
	}
}

// editor.rs:3270
pub fn (mut editor Editor) frozen_scroll_range(is_rewrapping bool, current_range StateSize, current_editor_width f64, current_bounds StateSize) ?StateSettledScroll {
	mut hold := editor.state.search_results_hold or { return none }
	current := StateSettledScroll{ range: current_range, width: current_editor_width, bounds: current_bounds }
	if !hold.status.pending && !is_rewrapping {
		hold.settled = current
		editor.state.search_results_hold = hold
		return none
	}
	mut settled := hold.settled or { current }
	if settled.bounds != current_bounds { settled = current }
	hold.settled = settled
	editor.state.search_results_hold = hold
	return settled
}

// editor.rs:3294-3369
pub fn (mut editor Editor) set_custom_context_menu(callback_id u64) {
	editor.state.custom_context_menu_id = callback_id
}

pub fn (editor &Editor) semantics_provider() ?u64 { return editor.state.semantics_provider_id }

pub fn (mut editor Editor) set_semantics_provider(provider ?u64) {
	editor.state.semantics_provider_id = provider
}

pub fn (editor &Editor) placeholder_text() ?string { return editor.state.placeholder_text }

pub fn (mut editor Editor) set_placeholder_text(text ?string, mut window EditorWindow, mut cx EditorContext) {
	editor.state.placeholder_text = text
	if value := text {
		buffer := BufferSnapshot{ text: value }
		editor.state.placeholder_display = DisplaySnapshot{ buffer: buffer, placeholder_text: value }
		cx.request(EditorRequest{
			editor_id: editor.id
			kind:      'display.create_placeholder'
			text:      value
			payload:   {
				'font_family':              window.text_style.font_family
				'font_size':                window.text_style.font_size.str()
				'file_header_height':       '2'
				'excerpt_header_height':    '1'
				'diagnostics_max_severity': 'off'
			}
		})
	} else {
		editor.state.placeholder_display = none
	}
	cx.notify(editor.id)
}

pub fn (mut editor Editor) set_cursor_shape(shape CursorShape, mut cx EditorContext) {
	editor.state.cursor_shape = shape
	editor.show_cursor(mut cx)
	cx.notify(editor.id)
}

pub fn (mut editor Editor) show_cursor(mut cx EditorContext) {
	editor.state.cursor_visible = true
	editor.state_request('blink.show_cursor', {}, mut cx)
}

pub fn (editor &Editor) cursor_shape() CursorShape { return editor.state.cursor_shape }

pub fn (mut editor Editor) set_cursor_offset_on_selection(value bool) {
	editor.state.cursor_offset_on_selection = value
}

pub fn (editor &Editor) rename_target_anchor() Anchor {
	selection := editor.state_newest_selection()
	head := selection.head()
	if editor.state.cursor_offset_on_selection && !selection.reversed {
		range := selection.offsets(&editor.buffer)
		if range.start != range.end {
			point := editor.display.display_point_for_anchor(head)
			if point.column > 0 {
				previous := editor.display.to_point(DisplayPoint{ row: point.row, column: point.column - 1 }, .left)
				return editor.buffer.anchor_before(editor.buffer.point_to_offset(previous))
			}
		}
	}
	return head
}

// editor.rs:3398-3465
pub fn (mut editor Editor) set_current_line_highlight(value ?string) {
	editor.state.current_line_highlight = value
}

pub fn (mut editor Editor) set_collapse_matches(value bool) {
	editor.state.collapse_matches = value
}

pub fn (editor &Editor) range_for_match(range AnchorRange) AnchorRange {
	return if editor.state.collapse_matches {
		AnchorRange{ start: range.start, end: range.start }
	} else {
		range
	}
}

pub fn (editor &Editor) clip_at_line_ends() bool { return editor.state.clip_at_line_ends }

pub fn (mut editor Editor) set_clip_at_line_ends(value bool) {
	if value != editor.state.clip_at_line_ends { editor.state.clip_at_line_ends = value }
}

pub fn (editor &Editor) capability() StateCapability {
	return if editor.read_only || editor.buffer.read_only || editor.buffer.capability == 'read_only' {
		.read_only
	} else {
		.read_write
	}
}

pub fn (editor &Editor) is_read_only() bool { return editor.capability() == .read_only }

pub fn (mut editor Editor) set_read_only(value bool) { editor.read_only = value }

pub fn (mut editor Editor) set_use_selection_highlight(value bool) {
	editor.state.use_selection_highlight = value
}

pub fn (mut editor Editor) set_should_serialize(value bool, cx &EditorContext) {
	editor.state.buffer_serialization = if value {
		StateSerialization{ restore_unsaved_buffers: cx.state_host.settings.restore_unsaved_buffers }
	} else {
		none
	}
}

pub fn (editor &Editor) should_serialize_buffer() bool {
	return editor.state.buffer_serialization != none
}

pub fn (mut editor Editor) set_use_modal_editing(value bool) {
	editor.state.use_modal_editing = value
}

pub fn (editor &Editor) use_modal_editing() bool { return editor.state.use_modal_editing }

// editor.rs:3469-3539. MultiBuffer's autoindent is an external dependency;
// the adapter applies byte edits immediately and receives the indent policy.
pub fn (mut editor Editor) edit(edits []TextEdit, mut cx EditorContext) ! {
	if editor.is_read_only() { return }
	editor.state_apply_edits(edits, StateAutoindent{}, false, mut cx)!
}

pub fn (mut editor Editor) edit_with_autoindent(edits []TextEdit, mut cx EditorContext) ! {
	if editor.is_read_only() { return }
	editor.state_apply_edits(edits, StateAutoindent{ kind: .each_line }, false, mut cx)!
}

pub fn (mut editor Editor) edit_before_with_autoindent(edits []TextEdit, mut cx EditorContext) ! {
	if editor.is_read_only() { return }
	editor.state_apply_edits(edits, StateAutoindent{ kind: .each_line }, true, mut cx)!
}

pub fn (mut editor Editor) edit_with_block_indent(edits []TextEdit, original_indent_columns []?int, mut cx EditorContext) ! {
	if editor.is_read_only() { return }
	editor.state_apply_edits(edits, StateAutoindent{ kind: .block, original_indent_columns: original_indent_columns.clone() }, false, mut cx)!
}

fn (mut editor Editor) state_apply_edits(edits []TextEdit, indent StateAutoindent, before bool, mut cx EditorContext) ! {
	// source: CRLF is normalized before insertion lengths are measured.
	mut normalized := []TextEdit{cap: edits.len}
	for edit in edits {
		normalized << TextEdit{ range: edit.range, text: edit.text.replace('\r\n', '\n') }
	}
	mut columns := []string{}
	for column in indent.original_indent_columns {
		columns << if value := column { value.str() } else { 'none' }
	}
	mut ranges := []OffsetRange{}
	for edit in normalized { ranges << edit.range }
	cx.request(EditorRequest{
		editor_id:     editor.id
		buffer_id:     editor.buffer.id
		kind:          'multibuffer.edit'
		offset_ranges: ranges
		payload:       {
			'autoindent':              indent.kind.str()
			'before':                  before.str()
			'original_indent_columns': columns.join(',')
		}
	})
	editor.buffer.apply_edits(normalized)!
	editor.display.buffer = editor.buffer.snapshot()
}
