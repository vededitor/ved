// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import time

const document_drag_scroll_interval = 95_000_000

struct DocumentDragScroll implements Copy {
mut:
	direction int
	next_tick i64
	x         f64
	y         f64
	modifiers u32
}

fn (mut editor Editor) schedule_document_drag_scroll(x f64, y f64, modifiers u32) {
	height := editor.text_view_height()
	edge := fmin(14, height / 3)
	direction := if x < editor.project_width() || x >= editor.width {
		0
	} else if y < text_view_top + edge {
		-1
	} else if y >= text_view_top + height - edge {
		1
	} else {
		0
	}
	if direction != editor.document_drag_scroll.direction {
		editor.document_drag_scroll.next_tick = time.sys_mono_now() + document_drag_scroll_interval
	}
	editor.document_drag_scroll.direction = direction
	editor.document_drag_scroll.x = x
	editor.document_drag_scroll.y = y
	editor.document_drag_scroll.modifiers = modifiers
}

fn (mut editor Editor) advance_document_drag_scroll() ! {
	scroll := editor.document_drag_scroll
	if scroll.direction == 0 { return }
	text_dragging := editor.text_drag.moved && editor.text_drag_is_current(editor.text_drag)
	selecting := editor.prompt == .none && editor.mouse_selection.mode != .none
	if !text_dragging && !selecting {
		editor.document_drag_scroll = DocumentDragScroll{}
		return
	}
	now := time.sys_mono_now()
	if now < scroll.next_tick { return }
	top := editor.first_display_line()!
	next := editor.offset_display_line(top, scroll.direction)!
	if scroll.direction > 0 {
		// Stop once the last display row fits without scrolling it to the top.
		last := editor.offset_display_line(top, editor.visible_rows() - 1)!
		if last.row == editor.tabs[editor.active_tab].document.line_count() - 1 && last.end == last.line_end {
			editor.document_drag_scroll.direction = 0
			return
		}
	}
	if next == top {
		editor.document_drag_scroll.direction = 0
		return
	}
	editor.document_drag_scroll.next_tick = now + document_drag_scroll_interval
	editor.set_display_top(next)
	if text_dragging {
		editor.update_text_drop_preview(scroll.x, scroll.y, scroll.modifiers)!
	} else {
		editor.update_mouse_selection(scroll.x, scroll.y)!
	}
}
