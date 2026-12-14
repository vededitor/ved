// Zed crates/editor/src/scroll/actions.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module editorscrollactions

pub enum EditorMode {
	single_line
	multi_line
}

pub enum ScrollCursorPosition {
	center
	top
	bottom
}

pub fn (position ScrollCursorPosition) next() ScrollCursorPosition {
	return match position {
		.center { .top }
		.top { .bottom }
		.bottom { .center }
	}
}

pub struct ScrollPoint {
pub:
	x f64
	y f64
}

// A scheduled reset is owned by the editor. Drop cancels the V UI task.
// The host must hold only a weak editor identifier in the delayed callback.
pub struct ResetTask implements Owned, Drop {
pub:
	id u64
	cancel fn (u64) @[required]
}

fn (mut task ResetTask) drop() { task.cancel(task.id) }

// Sibling editor/display snapshot and V UI executor boundary.
pub interface ScrollHost {
mut:
	take_rename(commit bool) bool
	has_mouse_context_menu() bool
	propagate()
	request_autoscroll_next()
	set_scroll_position(point ScrollPoint)
	vertical_scroll_margin() u32
	newest_selection_head_row() u32
	sticky_header_count_for_selection() u32
	show_headers() bool
	buffer_header_height() u32
	visible_line_count() ?u32
	set_scroll_top_row(row u32)
	schedule_reset(editor_id u64, generation u64, timeout_ms u64) ResetTask
}

pub struct EditorScrollActions {
pub:
	editor_id u64
	debounce_timeout_ms u64
pub mut:
	mode EditorMode
	next_scroll_position ScrollCursorPosition
mut:
	generation u64
	reset_task ?ResetTask
}

pub fn (actions &EditorScrollActions) next_screen(mut host ScrollHost) {
	if host.take_rename(true) { return }
	if host.has_mouse_context_menu() { return }
	if actions.mode == .single_line {
		host.propagate()
		return
	}
	host.request_autoscroll_next()
}

pub fn (_ &EditorScrollActions) scroll(position ScrollPoint, mut host ScrollHost) {
	host.set_scroll_position(position)
}

pub fn (mut actions EditorScrollActions) scroll_cursor_center_top_bottom(mut host ScrollHost) {
	match actions.next_scroll_position {
		.center { actions.scroll_cursor_center(mut host) }
		.top { actions.scroll_cursor_top(mut host) }
		.bottom { actions.scroll_cursor_bottom(mut host) }
	}
	actions.next_scroll_position = actions.next_scroll_position.next()
	actions.generation++
	// Replacing the owned task cancels an older debounce.
	actions.reset_task = host.schedule_reset(actions.editor_id, actions.generation, actions.debounce_timeout_ms)
}

pub fn (mut actions EditorScrollActions) reset_scroll_position(generation u64) {
	if generation == actions.generation {
		actions.next_scroll_position = .center
	}
}

fn saturating_sub(a u32, b u32) u32 {
	return if a > b { a - b } else { u32(0) }
}

pub fn (_ &EditorScrollActions) scroll_cursor_top(mut host ScrollHost) {
	scroll_margin_rows := host.vertical_scroll_margin()
	new_screen_top := host.newest_selection_head_row()
	sticky_headers_len := host.sticky_header_count_for_selection()
	header_offset := if host.show_headers() { host.buffer_header_height() } else { u32(0) }
	// If the number of sticky headers exceeds the vertical_scroll_margin,
	// we need to adjust the scroll top a bit further
	adjustment := (if scroll_margin_rows > sticky_headers_len { scroll_margin_rows } else { sticky_headers_len }) + header_offset
	host.set_scroll_top_row(saturating_sub(new_screen_top, adjustment))
}

pub fn (_ &EditorScrollActions) scroll_cursor_center(mut host ScrollHost) {
	visible_rows := host.visible_line_count() or { return }
	new_screen_top := host.newest_selection_head_row()
	host.set_scroll_top_row(saturating_sub(new_screen_top, visible_rows / 2))
}

pub fn (_ &EditorScrollActions) scroll_cursor_bottom(mut host ScrollHost) {
	scroll_margin_rows := host.vertical_scroll_margin()
	visible_rows := host.visible_line_count() or { return }
	new_screen_top := host.newest_selection_head_row()
	host.set_scroll_top_row(saturating_sub(new_screen_top, saturating_sub(visible_rows, scroll_margin_rows)))
}
