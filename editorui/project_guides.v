// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform

fn (editor &Editor) active_project_guide() int {
	selected := editor.project_visible_row(editor.project.selected)
	rows := &editor.project.rows
	if selected >= rows.len { return -1 }
	if selected + 1 < rows.len && (*rows)[selected + 1].parent == selected {
		return selected
	}
	return (*rows)[selected].parent
}

fn (editor &Editor) project_guide_x(depth int) f64 {
	return f64(editor.project_left() + 15 + depth * macos_project_indent) - editor.project.scroll_x
}

// Split the guide into visible row segments so it paints over row backgrounds
// and keeps its endpoints when the rest of the branch scrolls out of view.
fn (editor &Editor) project_guide_bounds(index int, parent int) editorplatform.Rect {
	rows := &editor.project.rows
	depth := (*rows)[parent].depth
	y := tab_bar_height + (index - editor.project.scroll) * project_row_height
	top := if index > 0 && (*rows)[index - 1].depth > depth { 0 } else { 4 }
	bottom := if index + 1 < rows.len && (*rows)[index + 1].depth > depth { 0 } else { 4 }
	return editorplatform.Rect{
		x: editor.project_guide_x(depth)
		y: y + top
		width: 1
		height: project_row_height - top - bottom
	}
}

fn (mut editor Editor) draw_sticky_project_guides(row ProjectRow, y f64) ! {
	for depth in 0 .. row.depth {
		editor.window.fill_rect(editorplatform.Rect{
			x: editor.project_guide_x(depth)
			y: y
			width: 1
			height: project_row_height
		}, editor.theme.project_guide)!
	}
}

fn (editor &Editor) project_guide_at(index int, x f64, y f64) ?int {
	rows := &editor.project.rows
	for parent := (*rows)[index].parent; parent >= 0; parent = (*rows)[parent].parent {
		bounds := editor.project_guide_bounds(index, parent)
		if x >= bounds.x - 3 && x < bounds.x + bounds.width + 3 && y >= bounds.y
			&& y < bounds.y + bounds.height {
			return parent
		}
	}
	return none
}

fn (mut editor Editor) draw_project_guides(index int, active int, hovered int) ! {
	for parent := editor.project.rows[index].parent; parent >= 0; parent = editor.project.rows[parent].parent {
		bounds := editor.project_guide_bounds(index, parent)
		color := if parent == active || parent == hovered { editor.theme.project_guide_active } else { editor.theme.project_guide }
		editor.window.fill_rect(bounds, color)!
	}
}
