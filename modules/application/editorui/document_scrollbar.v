// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import time

// Zed's vertical scrollbar is 15 points wide, including its left border.
const document_scrollbar_width = $if macos { 15.0 } $else { 8.0 }

enum ScrollbarAxis {
	vertical
	horizontal
	project_horizontal
}

struct DocumentScrollbar implements Copy {
	track editorplatform.Rect
	thumb editorplatform.Rect
}

struct VerticalScrollbar implements Copy {
	bar      DocumentScrollbar
	last_top DisplayLine
	// The scrollable extent in lines, for proportional thumbs.
	extent   f64
	// The thumb's top is in proportion to the top row, as in Zed.
	proportional bool
}

struct ScrollbarDrag implements Copy {
	axis             ScrollbarAxis
	grab_offset      f64
	horizontal_limit f64
}

fn (editor &Editor) document_scrollbar_track() editorplatform.Rect {
	$if macos {
		// The track runs down to the status bar's border.
		return editorplatform.Rect{
			x: fmax(editor.editor_left(), f64(editor.editor_right()) - document_scrollbar_width)
			y: editor.text_view_top()
			width: fmin(document_scrollbar_width, editor.width)
			height: fmax(0, f64(editor.height - status_bar_height) - editor.text_view_top())
		}
	}
	return editorplatform.Rect{
		x: fmax(editor.editor_left(), f64(editor.editor_right()) - document_scrollbar_width)
		y: editor.text_view_top()
		width: fmin(document_scrollbar_width, editor.width)
		height: editor.text_view_height()
	}
}

fn scrollbar_thumb_length(track f64, visible f64, extent f64) f64 {
	return fmax(fmin(24, track / 2), track * visible / extent)
}

// Every logical line has the same weight. A wrapped display row takes a
// fraction of its line, so jumping can avoid laying out the intervening text.
fn document_scrollbar_position(line DisplayLine) f64 {
	return f64(line.row) + f64(line.start) / f64(imax(1, line.line_end))
}

fn (mut editor Editor) document_scrollbar_layout(top DisplayLine) VerticalScrollbar {
	$if macos {
		return editor.zed_scrollbar_layout(top)
	}
	last_top := editor.last_page_top() or { return VerticalScrollbar{} }
	last_position := document_scrollbar_position(last_top)
	if last_position == 0 { return VerticalScrollbar{} }
	track := editor.document_scrollbar_track()
	extent := f64(editor.tabs[editor.active_tab].document.line_count())
	height := scrollbar_thumb_length(track.height, extent - last_position, extent)
	ratio := fmin(1, document_scrollbar_position(top) / last_position)
	return VerticalScrollbar{
		bar: DocumentScrollbar{
			track: track
			thumb: editorplatform.Rect{
				x: track.x
				y: track.y + ratio * (track.height - height)
				width: track.width
				height: height
			}
		}
		last_top: last_top
	}
}

// Zed always shows the thumb. It covers the visible rows out of the lines plus
// one page of overscroll, so a fitting document still has a thumb, and its top
// is in proportion to the top row.
fn (mut editor Editor) zed_scrollbar_layout(top DisplayLine) VerticalScrollbar {
	last_top := editor.last_page_top() or { return VerticalScrollbar{} }
	track := editor.document_scrollbar_track()
	if track.height <= 0 || editor.line_height <= 0 { return VerticalScrollbar{} }
	lines := f64(editor.tabs[editor.active_tab].document.line_count())
	last := document_scrollbar_position(last_top)
	if editor.tabs[editor.active_tab].soft_wrap && last > 0 {
		// Zed counts wrapped rows, which are not laid out here. Keep the
		// line-weighted travel so the thumb still reaches the last page.
		height := scrollbar_thumb_length(track.height, lines - last, lines)
		ratio := fmin(1, document_scrollbar_position(top) / last)
		return VerticalScrollbar{
			bar: DocumentScrollbar{
				track: track
				thumb: editorplatform.Rect{ x: track.x, y: track.y + ratio * (track.height - height), width: track.width, height: height }
			}
			last_top: last_top
			extent: lines
		}
	}
	visible := track.height / editor.line_height
	extent := lines + visible - 1
	height := fmin(track.height, scrollbar_thumb_length(track.height, visible, extent))
	y := fmin(track.y + document_scrollbar_position(top) / extent * track.height, track.y + track.height - height)
	return VerticalScrollbar{
		bar: DocumentScrollbar{
			track: track
			thumb: editorplatform.Rect{ x: track.x, y: y, width: track.width, height: height }
		}
		last_top: last_top
		extent: extent
		proportional: true
	}
}

const scrollbar_show_ms = 1000

fn snap_to_pixel(value f64, scale f64) f64 {
	return if scale > 0 { math.round(value * scale) / scale } else { value }
}

// show_scrollbars shows the active tab's scrollbar and, with overlay
// scrollers, hides it again after a second, as Zed's scroll manager does.
fn (mut editor Editor) show_scrollbars() {
	active := editor.active_tab
	if !editor.tabs[active].scrollbar_shown {
		editor.tabs[active].scrollbar_shown = true
		editor.needs_redraw = true
	}
	editor.tabs[active].scrollbar_hide_at = if editor.window.overlay_scrollers() {
		time.sys_mono_now() / 1_000_000 + scrollbar_show_ms
	} else {
		0
	}
}

fn (mut editor Editor) advance_scrollbar_hide(now i64) {
	active := editor.active_tab
	hide_at := editor.tabs[active].scrollbar_hide_at
	if hide_at == 0 || now < hide_at { return }
	editor.tabs[active].scrollbar_hide_at = 0
	editor.tabs[active].scrollbar_shown = false
	editor.needs_redraw = true
}

// scrollbar_visible follows Zed's `auto` setting: the scroll manager's state,
// a caret out of view, or an open search.
fn (editor &Editor) scrollbar_visible(caret_in_view bool) bool {
	// Zed's automatic scrollbar also shows with the selection's other
	// occurrences.
	occurrences := $if macos { editor.occurrences.ranges.len > 0 } $else { false }
	return editor.tabs[editor.active_tab].scrollbar_shown || !caret_in_view || occurrences
		|| (editor.prompt == .replace_query && editor.prompt_text.len > 0)
		|| (editor.prompt == .find && (editor.prompt_text.len > 0 || editor.search_bar_other.len > 0))
}

// vertical_thumb_middle is the window y of the middle of the vertical thumb,
// for tests.
pub fn (mut editor Editor) vertical_thumb_middle() !f64 {
	top := editor.first_display_line()!
	thumb := editor.document_scrollbar_layout(top).bar.thumb
	return title_bar_band + thumb.y + thumb.height / 2
}

// draw_vertical_scrollbar draws Zed's track border, the caret marker under the
// translucent thumb, and the thumb with its left border.
fn (mut editor Editor) draw_vertical_scrollbar(layout VerticalScrollbar, cursor_row int) ! {
	$if !macos {
		editor.draw_scrollbar(layout.bar, .vertical)!
		return
	}
	track := layout.bar.track
	thumb := layout.bar.thumb
	if thumb.height == 0 || layout.extent <= 0 { return }
	theme := editor.theme
	editor.window.fill_rect(editorplatform.Rect{ x: track.x, y: track.y, width: 1, height: track.height }, theme.scrollbar_track_border)!
	// Zed's marker and thumb edges fall on device pixels.
	scale := editor.window.scale()
	marker := snap_to_pixel(track.y + f64(cursor_row) / layout.extent * track.height, scale)
	editor.window.fill_rect(editorplatform.Rect{ x: track.x + 1, y: marker, width: track.width - 1, height: 2 }, theme.accent)!
	// Zed marks each other caret too.
	others := editor.tabs[editor.active_tab].document.other_selections()
	for other in others {
		row := editor.tabs[editor.active_tab].document.position(other.cursor).row
		y := snap_to_pixel(track.y + f64(row) / layout.extent * track.height, scale)
		editor.window.fill_rect(editorplatform.Rect{ x: track.x + 1, y: y, width: track.width - 1, height: 2 }, theme.accent)!
	}
	drop_owned(others)
	if editor.search_bar_shown() {
		matches := editor.tabs[editor.active_tab].search_highlights.all()
		editor.draw_search_markers(track, layout.extent, &matches)!
		drop_owned(matches)
	} else if editor.occurrences.ranges.len > 0 {
		ranges := editor.occurrences.ranges.clone()
		editor.draw_search_markers(track, layout.extent, &ranges)!
		drop_owned(ranges)
	}
	dragging := if drag := editor.scrollbar_drag { drag.axis == .vertical } else { false }
	top := snap_to_pixel(thumb.y, scale)
	height := snap_to_pixel(thumb.y + thumb.height, scale) - top
	editor.window.fill_rect(editorplatform.Rect{ x: thumb.x, y: top, width: 1, height: height }, theme.border_variant)!
	editor.window.fill_rect(editorplatform.Rect{ x: thumb.x + 1, y: top, width: thumb.width - 1, height: height },
		if dragging { theme.accent } else { theme.scrollbar })!
}

fn (mut editor Editor) draw_scrollbar(bar DocumentScrollbar, axis ScrollbarAxis) ! {
	if bar.thumb.width == 0 || bar.thumb.height == 0 { return }
	if axis == .project_horizontal {
		editor.window.fill_rect(bar.track, editor.theme.panel)!
	} else {
		$if !macos { editor.window.fill_rect(bar.track, editor.theme.panel)! }
	}
	dragging := if drag := editor.scrollbar_drag { drag.axis == axis } else { false }
	x_inset := if axis == .vertical { fmin(1, bar.thumb.width / 4) } else { 0 }
	// Zed's horizontal thumb has no border.
	y_inset := if axis != .vertical && $if macos { axis != .horizontal } $else { true } { fmin(1, bar.thumb.height / 4) } else { 0 }
	editor.window.fill_rect(editorplatform.Rect{
		x: bar.thumb.x + x_inset
		y: bar.thumb.y + y_inset
		width: bar.thumb.width - 2 * x_inset
		height: bar.thumb.height - 2 * y_inset
	}, if dragging { editor.theme.accent } else { editor.theme.scrollbar })!
}

fn (mut editor Editor) press_document_scrollbar(x f64, y f64) !bool {
	if contains_point(editor.horizontal_scrollbar_track(), x, y) {
		return editor.press_horizontal_scrollbar(x, y)
	}
	if !contains_point(editor.document_scrollbar_track(), x, y) { return false }
	top := editor.first_display_line()!
	layout := editor.document_scrollbar_layout(top)
	thumb := layout.bar.thumb
	if thumb.height == 0 { return false }
	if contains_point(thumb, x, y) {
		editor.scrollbar_drag = ScrollbarDrag{ axis: .vertical, grab_offset: y - thumb.y }
	} else {
		page := imax(1, editor.visible_rows() - 1)
		direction := if y < thumb.y { -page } else { page }
		next := editor.offset_display_line(top, direction)!
		editor.set_display_top(if layout.last_top.precedes(next) { layout.last_top } else { next })
	}
	editor.follow_cursor = false
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) drag_document_scrollbar(x f64, y f64) ! {
	drag := editor.scrollbar_drag or { return }
	if drag.axis == .horizontal {
		editor.drag_horizontal_scrollbar(x, drag)
		return
	}
	if drag.axis == .project_horizontal {
		editor.drag_project_scrollbar(x, drag)
		return
	}
	top := editor.first_display_line()!
	layout := editor.document_scrollbar_layout(top)
	travel := layout.bar.track.height - layout.bar.thumb.height
	if travel <= 0 { return }
	last := document_scrollbar_position(layout.last_top)
	ratio := if layout.proportional {
		// The pointer maps directly to a line.
		fmax(0, fmin(1, (y - drag.grab_offset - layout.bar.track.y) / layout.bar.track.height * layout.extent / fmax(last, 0.000_001)))
	} else {
		fmax(0, fmin(1, (y - drag.grab_offset - layout.bar.track.y) / travel))
	}
	if ratio == 1 {
		editor.set_display_top(layout.last_top)
	} else {
		position := ratio * last
		wrapped := editor.tabs[editor.active_tab].soft_wrap
		row := imin(layout.last_top.row, int(position + if wrapped { 0.000_000_001 } else { 0.5 }))
		document := &editor.tabs[editor.active_tab].document
		length := document.line_end(row) - document.line_start(row)
		column := if wrapped { imax(0, int((position - row) * length + 0.5)) } else { 0 }
		editor.set_display_top(editor.display_line(row, column)!)
	}
	editor.follow_cursor = false
	editor.needs_redraw = true
}

fn (mut editor Editor) cancel_document_scrollbar_drag() {
	if editor.scrollbar_drag == none { return }
	editor.scrollbar_drag = none
	editor.needs_redraw = true
}

// draw_search_markers marks the search bar's matches in the middle third of
// the track, as Zed's marker_quads_for_ranges does: each match's rows, at
// least 5 points tall, merged with the next one when they touch, in the
// info color.
fn (mut editor Editor) draw_search_markers(track editorplatform.Rect, extent f64, matches &[]editorapp.SelectionRange) ! {
	active := editor.active_tab
	if matches.len == 0 { return }
	column := math.floor((track.width - 1) / 3)
	unit := track.height / extent
	mut start := -1.0
	mut end := -1.0
	for found in *matches {
		first := editor.tabs[active].document.position(found.start).row
		last := editor.tabs[active].document.position(found.end).row
		top := f64(first) * unit
		bottom := f64(last) * unit + fmax(unit, 5)
		if start >= 0 && end >= top - 1 {
			end = fmax(end, bottom)
			continue
		}
		if start >= 0 {
			editor.window.fill_rect(editorplatform.Rect{ x: track.x + 1 + column, y: track.y + start, width: column, height: end - start },
				editor.theme.accent)!
		}
		start = top
		end = bottom
	}
	editor.window.fill_rect(editorplatform.Rect{ x: track.x + 1 + column, y: track.y + start, width: column, height: end - start },
		editor.theme.accent)!
}
