// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

// Zed's thumb is at least 25 points long.
const zed_min_scrollbar_thumb = 25.0

fn (editor &Editor) horizontal_scrollbar_track() editorplatform.Rect {
	$if macos {
		// Zed's horizontal scrollbar overlays the bottom of the text, from the
		// text's left edge to the vertical scrollbar.
		bottom := f64(editor.height - status_bar_height)
		return editorplatform.Rect{
			x: editor.text_view_left()
			y: bottom - document_scrollbar_width
			width: editor.text_view_width()
			height: document_scrollbar_width
		}
	}
	y := editor.text_view_top() + editor.text_view_height()
	return editorplatform.Rect{
		x: editor.text_view_left()
		y: y
		width: editor.text_view_width()
		height: fmax(0, editor.line_ending_control().y - y)
	}
}

fn (editor &Editor) horizontal_offset_to_reveal(x f64) f64 {
	return editor.horizontal_offset_from(x, editor.tabs[editor.active_tab].scroll_x)
}

fn (editor &Editor) horizontal_offset_from(x f64, current f64) f64 {
	$if macos {
		// Zed's autoscroll_horizontally keeps one em advance right of the
		// caret, up to the longest line, within its viewport. Its left target
		// also adds the gutter margin, which would leave column 1 scrolled by
		// the margin; zed.v reveals the caret itself, which Zed's captures
		// cannot confirm because Zed ignores injected keys.
		viewport := editor.zed_horizontal_viewport()
		left := x
		right := if editor.tabs[editor.active_tab].longest_ready {
			fmin(x + editor.digits.advance, editor.tabs[editor.active_tab].longest_width)
		} else {
			x + editor.digits.advance
		}
		if right - left > viewport { return current }
		if left < current { return left }
		if right > current + viewport { return right - viewport }
		return current
	}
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
	$if macos {
		// Zed scrolls to the longest line in the buffer.
		limit := fmax(0, editor.longest_line_width()! - editor.zed_horizontal_viewport())
		return fmax(limit, scroll_x)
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
	$if macos {
		return editor.zed_horizontal_scrollbar(limit, scroll_x)
	}
	return horizontal_scrollbar(editor.horizontal_scrollbar_track(), limit, scroll_x)
}

// horizontal_thumb_middle is the window point at the middle of the
// horizontal thumb, for tests.
pub fn (mut editor Editor) horizontal_thumb_middle() !(f64, f64) {
	lines := editor.visible_display_lines()!
	defer { drop_owned(lines) }
	current := editor.tabs[editor.active_tab].scroll_x
	thumb := editor.horizontal_scrollbar_layout(editor.horizontal_scrollbar_limit(&lines, current)!, current).thumb
	return thumb.x + thumb.width / 2, title_bar_band + thumb.y + thumb.height / 2
}

// zed_horizontal_viewport is the width Zed's horizontal scrolling shows:
// the text width less two of GPUI's em widths.
fn (editor &Editor) zed_horizontal_viewport() f64 {
	return fmax(1, editor.text_view_width() - 2 * editor.digits.em_width)
}

// zed_horizontal_scrollbar follows Zed's ScrollbarLayout: the thumb covers
// the viewport out of the longest line, and travels the rest of the track as
// the view scrolls to the limit.
fn (editor &Editor) zed_horizontal_scrollbar(limit f64, scroll_x f64) DocumentScrollbar {
	track := editor.horizontal_scrollbar_track()
	if limit <= 0 || track.width <= 0 { return DocumentScrollbar{} }
	viewport := editor.zed_horizontal_viewport()
	width := fmin(track.width, fmax(zed_min_scrollbar_thumb, track.width * viewport / (viewport + limit)))
	return DocumentScrollbar{
		track: track
		thumb: editorplatform.Rect{
			x: track.x + (track.width - width) * fmin(1, scroll_x / limit)
			y: track.y
			width: width
			height: track.height
		}
	}
}

// longest_line_width measures the line with the most bytes, as Zed measures
// its longest row, once per revision.
fn (mut editor Editor) longest_line_width() !f64 {
	active := editor.active_tab
	revision := editor.tabs[active].document.revision()
	if editor.tabs[active].longest_ready && editor.tabs[active].longest_revision == revision {
		return editor.tabs[active].longest_width
	}
	mut longest := 0
	mut longest_length := -1
	for row in 0 .. editor.tabs[active].document.line_count() {
		length := editor.tabs[active].document.line_end(row) - editor.tabs[active].document.line_start(row)
		if length > longest_length {
			longest = row
			longest_length = length
		}
	}
	text := editor.tabs[active].document.text_range(editor.tabs[active].document.line_start(longest),
		editor.tabs[active].document.line_end(longest))
	defer { drop_owned(text) }
	width := if text.len > 0 { editor.window.measure_text(&text, editor.font_size)!.width } else { 0.0 }
	editor.tabs[active].longest_width = width
	editor.tabs[active].longest_revision = revision
	editor.tabs[active].longest_ready = true
	return width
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
