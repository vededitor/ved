// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import time

const tab_drag_threshold = 6.0
const tab_drag_scroll_interval = 180_000_000

struct TabDrag implements Copy {
mut:
	source           int = -1
	start_x          f64
	first            int
	moved            bool
	boundary         int = -1
	scroll_direction int
	scroll_at        i64
}

fn (mut editor Editor) cancel_tab_drag() {
	if editor.tab_drag.source < 0 { return }
	editor.tab_drag = TabDrag{}
	editor.needs_redraw = true
}

fn (mut editor Editor) update_tab_drag(x f64, y f64) {
	if editor.tab_drag.source < 0 { return }
	start := editor.tab_drag.start_x
	if !editor.tab_drag.moved && x > start - tab_drag_threshold && x < start + tab_drag_threshold { return }
	editor.tab_drag.moved = true
	direction := editor.tab_drag_scroll_direction(x, y)
	if direction != editor.tab_drag.scroll_direction {
		editor.tab_drag.scroll_direction = direction
		editor.tab_drag.scroll_at = time.sys_mono_now() + tab_drag_scroll_interval
		editor.needs_redraw = true
	}
	boundary := editor.tab_drop_boundary(x, y) or { -1 }
	if boundary != editor.tab_drag.boundary {
		editor.tab_drag.boundary = boundary
		editor.needs_redraw = true
	}
	editor.advance_tab_drag_scroll()
}

fn (editor &Editor) tab_drag_scroll_direction(x f64, y f64) int {
	layout := editor.tab_layout()
	if !layout.overflow || y < 0 || y >= tab_bar_height || x < layout.arrows_x
		|| x >= editor.width - editor.project_width() - editor.tab_bar_end_width() { return 0 }
	if x < layout.arrows_x + tab_control_width {
		return if layout.first > 0 { -1 } else { 0 }
	}
	return if x < layout.arrows_x + 2 * tab_control_width && layout.first + layout.count < editor.tabs.len { 1 } else { 0 }
}

fn (mut editor Editor) advance_tab_drag_scroll() {
	direction := editor.tab_drag.scroll_direction
	if direction == 0 { return }
	now := time.sys_mono_now()
	if now < editor.tab_drag.scroll_at { return }
	layout := editor.tab_layout()
	last := editor.tabs.len - layout.count
	first := imax(0, imin(layout.first + direction, last))
	editor.tab_drag.first = first
	if first + direction < 0 || first + direction > last {
		editor.tab_drag.scroll_direction = 0
	}
	editor.tab_drag.scroll_at = now + tab_drag_scroll_interval
	editor.needs_redraw = true
}

fn (editor &Editor) tab_drop_boundary(x f64, y f64) ?int {
	if y < 0 || y >= tab_bar_height { return none }
	layout := editor.tab_layout()
	if x < layout.start || x >= layout.arrows_x { return none }
	// The halves of a tab offer insertion on its near or far side.
	mut boundary := layout.first + layout.count
	for index in layout.first .. layout.first + layout.count {
		if x < editor.tab_left(layout, index) + editor.tab_slot_width(layout, index) / 2 {
			boundary = index
			break
		}
	}
	if boundary == editor.tab_drag.source || boundary == editor.tab_drag.source + 1 { return none }
	return boundary
}

fn (mut editor Editor) finish_tab_drag(x f64, y f64) {
	if editor.tab_drag.source < 0 { return }
	if !editor.tab_drag.moved {
		editor.cancel_tab_drag()
		return
	}
	source := editor.tab_drag.source
	boundary := editor.tab_drop_boundary(x, y) or { -1 }
	editor.cancel_tab_drag()
	if boundary < 0 { return }
	target := if boundary > source { boundary - 1 } else { boundary }
	editor.reorder_tab(source, target)
}
