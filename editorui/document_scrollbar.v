// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

const document_scrollbar_width = 8.0

struct DocumentScrollbar implements Copy {
	track    editorplatform.Rect
	thumb    editorplatform.Rect
	last_top DisplayLine
}

fn (editor &Editor) document_scrollbar_track() editorplatform.Rect {
	return editorplatform.Rect{
		x: fmax(0, f64(editor.width) - document_scrollbar_width)
		y: text_view_top
		width: fmin(document_scrollbar_width, editor.width)
		height: editor.text_view_height()
	}
}

// Every logical line has the same weight. A wrapped display row takes a
// fraction of its line, so jumping can avoid laying out the intervening text.
fn document_scrollbar_position(line DisplayLine) f64 {
	return f64(line.row) + f64(line.start) / f64(imax(1, line.line_end))
}

fn (mut editor Editor) document_scrollbar_layout(top DisplayLine) DocumentScrollbar {
	last_row := editor.tabs[editor.active_tab].document.line_count() - 1
	end := editor.tabs[editor.active_tab].document.line_end(last_row) - editor.tabs[editor.active_tab].document.line_start(last_row)
	last := editor.display_line(last_row, end) or { return DocumentScrollbar{} }
	last_top := editor.offset_display_line(last, 1 - editor.visible_rows()) or { return DocumentScrollbar{} }
	last_position := document_scrollbar_position(last_top)
	if last_position == 0 { return DocumentScrollbar{} }
	track := editor.document_scrollbar_track()
	extent := f64(last_row + 1)
	height := fmax(fmin(24, track.height / 2), track.height * (extent - last_position) / extent)
	ratio := fmin(1, document_scrollbar_position(top) / last_position)
	return DocumentScrollbar{
		track: track
		thumb: editorplatform.Rect{
			x: track.x
			y: track.y + ratio * (track.height - height)
			width: track.width
			height: height
		}
		last_top: last_top
	}
}

fn (mut editor Editor) draw_document_scrollbar(top DisplayLine) ! {
	layout := editor.document_scrollbar_layout(top)
	if layout.thumb.height == 0 { return }
	editor.window.fill_rect(layout.track, panel)!
	color := if editor.scrollbar_grab_y != none { accent } else { muted }
	editor.window.fill_rect(editorplatform.Rect{
		x: layout.thumb.x + 1
		y: layout.thumb.y
		width: fmax(1, layout.thumb.width - 2)
		height: layout.thumb.height
	}, color)!
}

fn (mut editor Editor) press_document_scrollbar(x f64, y f64) !bool {
	if !contains_point(editor.document_scrollbar_track(), x, y) { return false }
	top := editor.first_display_line()!
	layout := editor.document_scrollbar_layout(top)
	if layout.thumb.height == 0 { return false }
	if contains_point(layout.thumb, x, y) {
		editor.scrollbar_grab_y = y - layout.thumb.y
	} else {
		page := imax(1, editor.visible_rows() - 1)
		direction := if y < layout.thumb.y { -page } else { page }
		next := editor.offset_display_line(top, direction)!
		editor.set_display_top(if layout.last_top.precedes(next) { layout.last_top } else { next })
	}
	editor.follow_cursor = false
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) drag_document_scrollbar(y f64) ! {
	grab_y := editor.scrollbar_grab_y or { return }
	top := editor.first_display_line()!
	layout := editor.document_scrollbar_layout(top)
	travel := layout.track.height - layout.thumb.height
	if travel <= 0 { return }
	ratio := fmax(0, fmin(1, (y - grab_y - layout.track.y) / travel))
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
	if editor.scrollbar_grab_y == none { return }
	editor.scrollbar_grab_y = none
	editor.needs_redraw = true
}
