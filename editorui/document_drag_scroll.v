// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import time

const document_drag_scroll_interval = 95_000_000
const document_drag_scroll_edge = 14.0
const document_drag_scroll_step = 40.0

struct DocumentDragScroll implements Copy {
mut:
	vertical   int
	horizontal int
	next_tick  i64
	x          f64
	y          f64
	modifiers  u32
}

fn (mut editor Editor) schedule_document_drag_scroll(x f64, y f64, modifiers u32) {
	height := editor.text_view_height()
	in_editor := x >= editor.project_width() && x < editor.width
	vertical_edge := fmin(document_drag_scroll_edge, height / 3)
	vertical := if !in_editor {
		0
	} else if y < text_view_top + vertical_edge {
		-1
	} else if y >= text_view_top + height - vertical_edge {
		1
	} else {
		0
	}
	mut horizontal := 0
	if in_editor && y >= text_view_top && y < text_view_top + height
		&& !editor.tabs[editor.active_tab].soft_wrap && editor.mouse_selection.mode != .line {
		left := f64(editor.text_view_left())
		width := editor.text_view_width()
		edge := fmin(document_drag_scroll_edge, width / 3)
		if x < left + edge { horizontal = -1 }
		if x >= left + width - edge { horizontal = 1 }
	}
	if vertical != editor.document_drag_scroll.vertical || horizontal != editor.document_drag_scroll.horizontal {
		editor.document_drag_scroll.next_tick = time.sys_mono_now() + document_drag_scroll_interval
	}
	editor.document_drag_scroll.vertical = vertical
	editor.document_drag_scroll.horizontal = horizontal
	editor.document_drag_scroll.x = x
	editor.document_drag_scroll.y = y
	editor.document_drag_scroll.modifiers = modifiers
}

fn (mut editor Editor) advance_document_drag_scroll() ! {
	scroll := editor.document_drag_scroll
	if scroll.vertical == 0 && scroll.horizontal == 0 { return }
	text_dragging := editor.text_drag.moved && editor.text_drag_is_current(editor.text_drag)
	selecting := editor.prompt == .none && editor.mouse_selection.mode != .none
	if !text_dragging && !selecting {
		editor.document_drag_scroll = DocumentDragScroll{}
		return
	}
	now := time.sys_mono_now()
	if now < scroll.next_tick { return }
	vertical := editor.scroll_document_drag_vertical(scroll.vertical)!
	// A diagonal drag measures the new row underneath the pointer.
	horizontal := editor.scroll_document_drag_horizontal(scroll.horizontal, scroll.y)!
	if !vertical && !horizontal {
		editor.document_drag_scroll.vertical = 0
		editor.document_drag_scroll.horizontal = 0
		return
	}
	editor.document_drag_scroll.next_tick = now + document_drag_scroll_interval
	if text_dragging {
		editor.update_text_drop_preview(scroll.x, scroll.y, scroll.modifiers)!
	} else {
		editor.update_mouse_selection(scroll.x, scroll.y)!
	}
}

fn (mut editor Editor) scroll_document_drag_vertical(direction int) !bool {
	if direction == 0 { return false }
	top := editor.first_display_line()!
	if direction > 0 {
		// Stop once the last display row fits without scrolling it to the top.
		last := editor.offset_display_line(top, editor.visible_rows() - 1)!
		if last.row == editor.tabs[editor.active_tab].document.line_count() - 1 && last.end == last.line_end {
			return false
		}
	}
	next := editor.offset_display_line(top, direction)!
	if next == top { return false }
	editor.set_display_top(next)
	return true
}

fn (mut editor Editor) scroll_document_drag_horizontal(direction int, y f64) !bool {
	if direction == 0 { return false }
	active := editor.active_tab
	current := editor.tabs[active].scroll_x
	next := if direction < 0 {
		fmax(0, current - document_drag_scroll_step)
	} else {
		line := editor.display_line_at_y(y)!
		text := editor.display_text(line)
		defer { drop_owned(text) }
		metrics := editor.window.measure_text(&text, editor.font_size)!
		// Keep the line-end caret visible inside the right edge of the clip.
		limit := metrics.width - fmax(1, editor.text_view_width() - 16)
		fmin(current + document_drag_scroll_step, fmax(current, limit))
	}
	if next == current { return false }
	editor.tabs[active].scroll_x = next
	return true
}

fn (editor &Editor) document_drag_hit_x(x f64) f64 {
	left := f64(editor.text_view_left())
	return fmax(left, fmin(x, left + editor.text_view_width() - 1))
}
