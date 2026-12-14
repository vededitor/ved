// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

fn (mut editor Editor) project_horizontal_limit() !f64 {
	viewport := editor.project_width()
	if extent := editor.project.horizontal_extent { return fmax(0, extent - viewport) }
	mut extent := 0.0
	separator := '/'
	gap := editor.window.measure_ui_text(&separator, project_label_size)!
	for row in editor.project.rows {
		mut right := editor.project_label_x(row) - editor.project_left() + editor.project.scroll_x
		right += gap.width * (row.last - row.first)
		for index in row.first .. row.last + 1 {
			label := &editor.project.tree.entries[index].name
			metrics := editor.window.measure_ui_text(label, project_label_size)!
			right += metrics.width
		}
		extent = fmax(extent, right + 12)
	}
	editor.project.horizontal_extent = extent
	return fmax(0, extent - viewport)
}

fn (editor &Editor) project_scrollbar_track() editorplatform.Rect {
	bottom := f64(editor.height - status_bar_height)
	height := fmax(0, fmin(document_scrollbar_width, bottom - project_rows_top))
	return editorplatform.Rect{
		x: editor.project_left() + 1
		y: bottom - height
		width: fmax(0, editor.project_width() - 2)
		height: height
	}
}

fn (editor &Editor) project_horizontal_scrollbar(limit f64) DocumentScrollbar {
	return horizontal_scrollbar(editor.project_scrollbar_track(), limit, editor.project.scroll_x)
}

fn (mut editor Editor) scroll_project_horizontal(steps f64) ! {
	if steps == 0 { return }
	limit := editor.project_horizontal_limit()!
	editor.set_project_horizontal_offset(editor.project.scroll_x + steps * 32, limit)
}

fn (mut editor Editor) press_project_scrollbar(x f64, y f64) !bool {
	if !contains_point(editor.project_scrollbar_track(), x, y) { return false }
	limit := editor.project_horizontal_limit()!
	bar := editor.project_horizontal_scrollbar(limit)
	if bar.thumb.width == 0 { return false }
	if contains_point(bar.thumb, x, y) {
		editor.scrollbar_drag = ScrollbarDrag{
			axis: .project_horizontal
			grab_offset: x - bar.thumb.x
			horizontal_limit: limit
		}
		editor.needs_redraw = true
	} else {
		page := fmax(1, bar.track.width - 16)
		direction := if x < bar.thumb.x { -page } else { page }
		editor.set_project_horizontal_offset(editor.project.scroll_x + direction, limit)
	}
	return true
}

fn (mut editor Editor) drag_project_scrollbar(x f64, drag ScrollbarDrag) {
	bar := editor.project_horizontal_scrollbar(drag.horizontal_limit)
	offset := horizontal_drag_offset(bar, x, drag) or { return }
	editor.set_project_horizontal_offset(offset, drag.horizontal_limit)
}

fn (mut editor Editor) set_project_horizontal_offset(offset f64, limit f64) {
	editor.project.scroll_x = fmax(0, fmin(limit, offset))
	editor.needs_redraw = true
}
