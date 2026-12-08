// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

fn (editor &Editor) horizontal_scrollbar_track() editorplatform.Rect {
	y := text_view_top + editor.text_view_height()
	return editorplatform.Rect{
		x: editor.text_view_left()
		y: y
		width: editor.text_view_width()
		height: fmax(0, editor.line_ending_control().y - y)
	}
}

fn (editor &Editor) horizontal_offset_to_reveal(x f64) f64 {
	current := editor.tabs[editor.active_tab].scroll_x
	width := fmax(24, editor.text_view_width() - 16)
	if x < current { return fmax(0, x) }
	if x > current + width { return x - width }
	return fmax(0, current)
}

fn (mut editor Editor) horizontal_scrollbar_limit(lines &[]DisplayLine, scroll_x f64) !f64 {
	active := editor.active_tab
	if editor.tabs[active].soft_wrap { return 0 }
	if drag := editor.scrollbar_drag {
		if drag.axis == .horizontal { return drag.horizontal_limit }
	}
	mut widest := 0.0
	for line in lines {
		text := editor.display_text(line)
		defer { drop_owned(text) }
		if text.len == 0 { continue }
		metrics := editor.window.measure_text(&text, editor.font_size)!
		widest = fmax(widest, metrics.width)
	}
	width := editor.text_view_width()
	limit := if widest > width { widest - fmax(1, width - 16) } else { 0 }
	// A shorter visible page can still be scrolled back from a previous offset.
	return fmax(limit, scroll_x)
}

fn (editor &Editor) horizontal_scrollbar_layout(limit f64, scroll_x f64) DocumentScrollbar {
	return horizontal_scrollbar(editor.horizontal_scrollbar_track(), limit, scroll_x)
}

fn horizontal_scrollbar(track editorplatform.Rect, limit f64, scroll_x f64) DocumentScrollbar {
	if limit <= 0 || track.width <= 0 || track.height <= 0 { return DocumentScrollbar{} }
	width := scrollbar_thumb_length(track.width, track.width, track.width + limit)
	ratio := fmin(1, scroll_x / limit)
	return DocumentScrollbar{
		track: track
		thumb: editorplatform.Rect{
			x: track.x + ratio * (track.width - width)
			y: track.y
			width: width
			height: track.height
		}
	}
}

fn (mut editor Editor) scroll_horizontal(steps f64) ! {
	active := editor.active_tab
	if steps == 0 || editor.tabs[active].soft_wrap { return }
	current := editor.tabs[active].scroll_x
	limit := if steps > 0 {
		lines := editor.visible_display_lines()!
		defer { drop_owned(lines) }
		editor.horizontal_scrollbar_limit(&lines, current)!
	} else {
		current
	}
	editor.set_horizontal_scroll_offset(current + steps * 40, limit)
}

fn (mut editor Editor) press_horizontal_scrollbar(x f64, y f64) !bool {
	if editor.tabs[editor.active_tab].soft_wrap { return false }
	lines := editor.visible_display_lines()!
	defer { drop_owned(lines) }
	current := editor.tabs[editor.active_tab].scroll_x
	limit := editor.horizontal_scrollbar_limit(&lines, current)!
	bar := editor.horizontal_scrollbar_layout(limit, current)
	if bar.thumb.width == 0 { return false }
	if contains_point(bar.thumb, x, y) {
		editor.scrollbar_drag = ScrollbarDrag{
			axis: .horizontal
			grab_offset: x - bar.thumb.x
			horizontal_limit: limit
		}
	} else {
		page := fmax(1, bar.track.width - 16)
		direction := if x < bar.thumb.x { -page } else { page }
		editor.set_horizontal_scroll_offset(current + direction, limit)
	}
	editor.follow_cursor = false
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) drag_horizontal_scrollbar(x f64, drag ScrollbarDrag) {
	bar := editor.horizontal_scrollbar_layout(drag.horizontal_limit, editor.tabs[editor.active_tab].scroll_x)
	offset := horizontal_drag_offset(bar, x, drag) or { return }
	editor.set_horizontal_scroll_offset(offset, drag.horizontal_limit)
	editor.follow_cursor = false
	editor.needs_redraw = true
}

fn horizontal_drag_offset(bar DocumentScrollbar, x f64, drag ScrollbarDrag) ?f64 {
	travel := bar.track.width - bar.thumb.width
	if travel <= 0 { return none }
	return (x - drag.grab_offset - bar.track.x) / travel * drag.horizontal_limit
}

fn (mut editor Editor) set_horizontal_scroll_offset(offset f64, limit f64) {
	editor.tabs[editor.active_tab].scroll_x = fmax(0, fmin(limit, offset))
}
