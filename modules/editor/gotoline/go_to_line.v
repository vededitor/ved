// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/go_to_line/src/go_to_line.rs.
module gotoline

import sync.arc

pub const file_row_column_delimiter = u8(`:`)

pub struct GoToLine implements Drop {
	current_line u32
mut:
	line_editor          arc.Arc[NativeHandle]
	active_editor        arc.Arc[NativeHandle]
	active_buffer        arc.Arc[NativeHandle]
	current_text         arc.Arc[string]
	subscriptions        []arc.Arc[NativeHandle]
	prev_scroll_position ?ScrollPosition
	dropped              bool
}

fn (mut modal GoToLine) drop() {
	if modal.dropped { return }
	modal.dropped = true
	modal.line_editor.drop()
	modal.active_editor.drop()
	modal.active_buffer.drop()
	modal.current_text.drop()
	for modal.subscriptions.len > 0 {
		subscription := modal.subscriptions.pop()
		drop_owned(subscription)
	}
	unsafe { modal.subscriptions.free() }
}

pub fn init(mut host Host) {
	host.observe_editors(EditorObserver{})
}

pub fn (_ &EditorObserver) on_new(editor &arc.Arc[NativeHandle], mut host Host) {
	register_editor(editor, mut host)
}

pub fn register_editor(editor &arc.Arc[NativeHandle], mut host Host) {
	host.register_toggle(editor.get().id, RegisteredToggle{ editor: editor.downgrade() })
}

pub fn (action &RegisteredToggle) invoke(mut host Host) {
	mut editor := action.editor.upgrade() or { return }
	mut workspace := host.workspace_for_editor(editor.get().id) or {
		editor.drop()
		return
	}
	defer { workspace.drop() }
	buffer := host.active_buffer(editor.get().id) or {
		editor.drop()
		return
	}
	host.toggle_modal(workspace.get().id, ModalRequest{ active_editor: editor, active_buffer: buffer })
}

pub fn new_modal(active_editor arc.Arc[NativeHandle], active_buffer arc.Arc[NativeHandle], mut host Host) GoToLine {
	caret := host.user_caret_at_selection_end(active_editor.get().id)
	buffer_snapshot := host.buffer_snapshot(active_buffer.get().id)
	multibuffer := host.editor_snapshot(active_editor.get().id)
	mut last_line := u32(0)
	for excerpt in host.excerpts_for_buffer(multibuffer.get().id, buffer_snapshot.buffer_id) {
		row := host.text_point(buffer_snapshot.lease.get().id, excerpt.context_end).row
		if row > last_line { last_line = row }
	}
	position := host.scroll_position(active_editor.get().id)
	line := caret.line
	column := caret.character
	line_editor := host.create_single_line_editor()
	host.register_tab(line_editor.get().id, TabAction{ editor: line_editor.downgrade() })
	host.set_placeholder(line_editor.get().id, '${line}:${column}')
	changed := host.subscribe_line_editor(line_editor.get().id, LineEditorListener{})
	current := 'Current Line: ${line} of ${last_line + 1} (column ${column})'
	released := host.subscribe_release(ReleaseListener{})
	return GoToLine{
		line_editor:          line_editor
		active_editor:        active_editor
		active_buffer:        active_buffer
		current_text:         arc.new(current)
		current_line:         line
		prev_scroll_position: position
		subscriptions:        [changed, released]
	}
}

pub fn (action &TabAction) invoke(mut host Host) {
	mut editor := action.editor.upgrade() or { return }
	defer { editor.drop() }
	mut placeholder := host.placeholder_text(editor.get().id)
	if placeholder != none {
		defer { placeholder.drop() }
		text := host.editor_text(editor.get().id)
		if text.len == 0 {
			host.set_text(editor.get().id, placeholder.clone())
		}
	}
}

pub fn (mut modal GoToLine) on_before_dismiss() bool {
	modal.prev_scroll_position = none
	return true
}

pub fn (modal &GoToLine) focus_handle(mut host Host) arc.Arc[NativeHandle] {
	return host.editor_focus(modal.line_editor.get().id)
}

pub fn (_ &ReleaseListener) invoke(mut modal GoToLine, mut host Host) {
	modal.release(mut host)
}

pub fn (mut modal GoToLine) release(mut host Host) {
	position := modal.prev_scroll_position
	modal.prev_scroll_position = none
	editor := modal.active_editor.get().id
	host.clear_row_highlights(editor)
	if position != none { host.set_scroll_position(editor, position) }
	host.notify_editor(editor)
}

pub fn (_ &LineEditorListener) invoke(mut modal GoToLine, event EditorEvent, mut host Host) {
	modal.on_line_editor_event(event, mut host)
}

pub fn (mut modal GoToLine) on_line_editor_event(event EditorEvent, mut host Host) {
	match event {
		.blurred {
			if host.window_active() {
				modal.prev_scroll_position = none
				host.emit_dismiss()
			}
		}
		.buffer_edited { modal.highlight_current_line(mut host) }
		.other {}
	}
}

pub fn (modal &GoToLine) highlight_current_line(mut host Host) {
	editor := modal.active_editor.get().id
	host.clear_row_highlights(editor)
	snapshot := host.editor_snapshot(editor)
	if start := modal.anchor_from_query(mut host) {
		point := host.text_point(snapshot.get().id, start)
		start_point := Point{ row: point.row, column: 0 }
		// Force non-empty range to ensure the line is highlighted.
		mut end_point := host.clip_point_left(snapshot.get().id, Point{ row: start_point.row, column: 1 })
		if start_point == end_point {
			end_point = host.clip_point_left(snapshot.get().id, Point{ row: start_point.row + 1, column: 0 })
		}
		end := host.anchor_after(snapshot.get().id, end_point)
		host.highlight_rows(editor, AnchorRange{ start: start, end: end }, host.highlighted_line_color(), RowHighlightOptions{ autoscroll: true })
		host.request_center_autoscroll(editor)
	}
	host.notify_modal()
}

fn saturated_target(line u32, offset int) u32 {
	if offset >= 0 {
		sum := u64(line) + u64(offset)
		return if sum > u64(0xffffffff) { u32(0xffffffff) } else { u32(sum) }
	}
	distance := u32(-i64(offset))
	return if distance > line { u32(0) } else { line - distance }
}

pub fn (modal &GoToLine) anchor_from_query(mut host Host) ?Anchor {
	query := if offset := modal.relative_line_from_query(mut host) {
		LineAndCharacter{ line: saturated_target(modal.current_line, offset) }
	} else {
		modal.line_and_char_from_query(mut host) or { return none }
	}
	mut row := if query.line > 0 { query.line - 1 } else { u32(0) }
	column := query.character or { u32(0) }
	character := if column > 0 { column - 1 } else { u32(0) }
	snapshot := host.buffer_snapshot(modal.active_buffer.get().id)
	if row > snapshot.max_point.row { row = snapshot.max_point.row }
	target := host.point_from_external_input(snapshot.lease.get().id, row, character)
	return host.buffer_point_to_anchor(modal.active_editor.get().id, modal.active_buffer.get().id, target)
}

// Rust str::trim uses the Unicode White_Space property, not only ASCII spaces.
fn rust_trim(input &string) string {
	return input.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

fn parse_u32(input &string) ?u32 {
	text := *input
	if input.len == 0 { return none }
	mut index := if text[0] == `+` { 1 } else { 0 }
	if index == input.len { return none }
	mut value := u64(0)
	for index < input.len {
		ch := text[index]
		if ch < `0` || ch > `9` { return none }
		value = value * 10 + u64(ch - `0`)
		if value > u64(0xffffffff) { return none }
		index++
	}
	return u32(value)
}

pub fn parse_line_column(input &string) ?u32 {
	column := rust_trim(input)
	return parse_u32(&column)
}

pub fn column_only_from_text(input &string) ?u32 {
	if !input.contains(':') { return none }
	trimmed := rust_trim(input)
	if !trimmed.starts_with(':') { return none }
	column_text := trimmed[1..]
	column := parse_line_column(&column_text) or { return none }
	if column == 0 { return none }
	return column
}

pub fn relative_line_from_text(input &string) ?int {
	offset := relative_line_offset_from_text(input) or { return none }
	// Preserve the translated modal's 32-bit conversion.
	return signed_i32(u32(offset))
}

// Keep the typed direction for the full range of accepted magnitudes.
pub fn relative_line_offset_from_text(input &string) ?i64 {
	trimmed := rust_trim(input)
	mut direction := u8(0)
	mut start := 0
	for start < trimmed.len {
		ch := trimmed[start]
		if ch == `+` || ch == `f` || ch == `F` || ch == `-` || ch == `b` || ch == `B` {
			direction = ch
			start++
		} else {
			break
		}
	}
	if direction == 0 { return none }
	mut end := start
	for end < trimmed.len && trimmed[end] != file_row_column_delimiter { end++ }
	part := trimmed[start..end]
	line := rust_trim(&part)
	value := i64(parse_u32(&line) or { return none })
	return if direction == `+` || direction == `f` || direction == `F` { value } else { -value }
}

fn signed_i32(value u32) int {
	return if value > u32(0x7fffffff) {
		int(i64(value) - i64(0x100000000))
	} else {
		int(value)
	}
}

pub fn line_and_char_from_text(input &string) ?LineAndCharacter {
	text := *input
	mut split := 0
	for split < input.len && text[split] != file_row_column_delimiter { split++ }
	row_text := text[..split]
	trimmed_row := rust_trim(&row_text)
	row := parse_u32(&trimmed_row) or { return none }
	mut column := ?u32(none)
	if split < input.len {
		column_text := text[split + 1..]
		column = parse_line_column(&column_text)
	}
	return LineAndCharacter{ line: row, character: column }
}

pub fn (modal &GoToLine) relative_line_from_query(mut host Host) ?int {
	input := host.editor_text(modal.line_editor.get().id)
	return relative_line_from_text(&input)
}

pub fn (modal &GoToLine) line_and_char_from_query(mut host Host) ?LineAndCharacter {
	input := host.editor_text(modal.line_editor.get().id)
	return line_and_char_from_text(&input)
}

pub fn (_ &CancelAction) invoke(mut modal GoToLine, mut host Host) { modal.cancel(mut host) }

pub fn (_ &ConfirmAction) invoke(mut modal GoToLine, mut host Host) { modal.confirm(mut host) }

pub fn (_ &GoToLine) cancel(mut host Host) { host.emit_dismiss() }

pub fn (mut modal GoToLine) confirm(mut host Host) {
	if start := modal.anchor_from_query(mut host) {
		editor := modal.active_editor.get().id
		host.select_cursor_center_unfold(editor, start)
		host.focus_editor(editor)
		host.notify_editor(editor)
	}
	modal.prev_scroll_position = none
	host.emit_dismiss()
}

pub fn (modal &GoToLine) render(mut host Host) RenderedModal {
	help := if offset := modal.relative_line_from_query(mut host) {
		target := saturated_target(modal.current_line, offset)
		sign := if offset >= 0 { '+' } else { '' }
		arc.new('Go to line ${target} (${sign}${offset} from current)')
	} else if query := modal.line_and_char_from_query(mut host) {
		if character := query.character {
			arc.new('Go to line ${query.line}, character ${character}')
		} else {
			arc.new('Go to line ${query.line}')
		}
	} else {
		modal.current_text.clone()
	}
	return RenderedModal{
		vertical:            true
		width_rems:          24
		elevation:           2
		key_context:         'GoToLine'
		cancel:              CancelAction{}
		confirm:             ConfirmAction{}
		line_editor:         modal.line_editor.clone()
		input_border_bottom: 1
		input_border_color:  host.border_variant_color()
		input_padding_x:     2
		input_padding_y:     1
		help_horizontal:     true
		help_padding_x:      2
		help_padding_y:      1
		help_gap:            1
		help_muted:          true
		help_text:           help
	}
}
