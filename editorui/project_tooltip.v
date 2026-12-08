// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import os
import time

const project_tooltip_delay_ms = 1500
const project_tooltip_font_size = 14.0
const project_tooltip_line_height = 18

struct ProjectHover implements Copy {
	row        int
	x          f64
	y          f64
	started_at i64
	show_path  bool
	guide      int = -1
}

fn (mut editor Editor) clear_project_hover() {
	if editor.project.hover == none { return }
	editor.project.hover = none
	editor.needs_redraw = true
}

fn (editor &Editor) hoverable_project_row(x f64, y f64) ?ProjectRowHit {
	if !editor.focused || editor.prompt != .none || !editor.project_contains(x, y) { return none }
	if extent := editor.project.horizontal_extent {
		if extent > editor.project_width() && contains_point(editor.project_scrollbar_track(), x, y) {
			return none
		}
	}
	return editor.project_row_at(y)
}

fn (mut editor Editor) track_project_hover(event &editorplatform.Event) {
	if event.button != 0 {
		editor.clear_project_hover()
		return
	}
	hit := editor.hoverable_project_row(event.x, event.y) or {
		editor.clear_project_hover()
		return
	}
	row := hit.index
	guide := $if macos {
		if hit.sticky { -1 } else { editor.project_guide_at(row, event.x, event.y) or { -1 } }
	} $else {
		-1
	}
	if hover := editor.project.hover {
		if hover.row == row {
			if hover.guide != guide { editor.needs_redraw = true }
			if !hover.show_path {
				editor.project.hover = ProjectHover{ ...hover, x: event.x, y: event.y, guide: guide }
			} else if hover.guide != guide {
				editor.project.hover = ProjectHover{ ...hover, guide: guide }
			}
			return
		}
	}
	editor.project.hover = ProjectHover{
		row: row
		x: event.x
		y: event.y
		started_at: time.sys_mono_now() / 1_000_000
		guide: guide
	}
	editor.needs_redraw = true
}

fn (mut editor Editor) advance_project_hover(now i64) {
	hover := editor.project.hover or { return }
	hit := editor.hoverable_project_row(hover.x, hover.y) or { ProjectRowHit{ index: -1 } }
	if hit.index != hover.row {
		editor.clear_project_hover()
	} else if !hover.show_path && now - hover.started_at >= project_tooltip_delay_ms {
		editor.project.hover = ProjectHover{ ...hover, show_path: true }
		editor.needs_redraw = true
	}
}

fn project_tooltip_path(path &string) string {
	home := os.home_dir()
	defer { drop_owned(home) }
	if home.len > 1 && path.starts_with(home) {
		if path.len == home.len { return '~'.to_owned() }
		if (*path)[home.len] == `/` { return '~' + (*path)[home.len..] }
	}
	return path.clone()
}

fn (mut editor Editor) draw_project_tooltip() ! {
	hover := editor.project.hover or { return }
	if !hover.show_path { return }
	hit := editor.hoverable_project_row(hover.x, hover.y) or { return }
	if hit.index != hover.row { return }
	max_width := fmin(288, f64(editor.width - 32))
	max_rows := (editor.height - 24) / project_tooltip_line_height
	if max_width <= 0 || max_rows < 2 { return }
	entry := &editor.project.tree.entries[editor.project.rows[hit.index].last]
	path := project_tooltip_path(&entry.path)
	defer { drop_owned(path) }
	starts := editor.window.wrap_ui_starts(&path, project_tooltip_font_size, max_width)!
	defer { drop_owned(starts) }
	mut lines := []string{cap: imin(starts.len, max_rows)}
	defer { drop_owned(lines) }
	mut first := 0
	if starts.len > max_rows {
		lines << '…'.to_owned()
		first = starts.len - max_rows + 1
	}
	mut widest := 0.0
	for index in first .. starts.len {
		end := if index + 1 < starts.len { int(starts[index + 1]) } else { path.len }
		line := path[int(starts[index])..end]
		metrics := editor.window.measure_ui_text(&line, project_tooltip_font_size)!
		widest = fmax(widest, metrics.width)
		lines << line
	}
	width := fmin(widest, max_width) + 16
	height := f64(lines.len * project_tooltip_line_height + 8)
	left := fmax(8, fmin(hover.x + 8, editor.width - 8 - width))
	below := hover.y + 10
	top := if below + height <= editor.height - 8 { below } else { fmax(8, hover.y - height - 8) }
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: width, height: height }, editor.theme.border)!
	editor.window.fill_rect(editorplatform.Rect{ x: left + 1, y: top + 1, width: width - 2, height: height - 2 }, editor.theme.panel)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 8, y: top + 4, width: width - 16, height: height - 8 })!
	for index, line in lines {
		editor.window.draw_ui_text(&line, left + 8, top + 4 + index * project_tooltip_line_height,
			project_tooltip_font_size, editor.theme.foreground)!
	}
	editor.window.pop_clip()!
}
