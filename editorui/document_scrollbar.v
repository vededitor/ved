// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

const document_scrollbar_width = 8.0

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
}

struct ScrollbarDrag implements Copy {
	axis             ScrollbarAxis
	grab_offset      f64
	horizontal_limit f64
}

fn (editor &Editor) document_scrollbar_track() editorplatform.Rect {
	return editorplatform.Rect{
		x: fmax(editor.editor_left(), f64(editor.editor_right()) - document_scrollbar_width)
		y: text_view_top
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

fn (mut editor Editor) draw_scrollbar(bar DocumentScrollbar, axis ScrollbarAxis) ! {
	if bar.thumb.width == 0 || bar.thumb.height == 0 { return }
	if axis == .project_horizontal {
		editor.window.fill_rect(bar.track, editor.theme.panel)!
	} else {
		$if !macos { editor.window.fill_rect(bar.track, editor.theme.panel)! }
	}
	dragging := if drag := editor.scrollbar_drag { drag.axis == axis } else { false }
	x_inset := if axis == .vertical { fmin(1, bar.thumb.width / 4) } else { 0 }
	y_inset := if axis != .vertical { fmin(1, bar.thumb.height / 4) } else { 0 }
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
	ratio := fmax(0, fmin(1, (y - drag.grab_offset - layout.bar.track.y) / travel))
	if ratio == 1 {
		editor.set_display_top(layout.last_top)
	} else {
		position := ratio * document_scrollbar_position(layout.last_top)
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
