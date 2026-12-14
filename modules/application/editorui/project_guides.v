// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform

// The root row is not one of editor.project.rows. Its guide uses this index.
const project_root_guide = -2

fn (editor &Editor) active_project_guide() int {
	selected := editor.project_visible_row(editor.project.selected)
	rows := &editor.project.rows
	if selected >= rows.len { return -1 }
	if selected + 1 < rows.len && (*rows)[selected + 1].parent == selected {
		return selected
	}
	parent := (*rows)[selected].parent
	return if parent >= 0 { parent } else { project_root_guide }
}

fn (editor &Editor) project_guide_depth(guide int) int {
	return if guide == project_root_guide { -1 } else { editor.project.rows[guide].depth }
}

// Guides run below the middle of their folder's icon.
fn (editor &Editor) project_guide_x(depth int) f64 {
	return editor.project_icon_x(ProjectRow{ depth: depth }) + 8
}

// Split the guide into visible row segments so it paints over row backgrounds
// and keeps its endpoints when the rest of the branch scrolls out of view.
fn (editor &Editor) project_guide_bounds(index int, guide int) editorplatform.Rect {
	rows := &editor.project.rows
	depth := editor.project_guide_depth(guide)
	y := project_rows_top + (index - editor.project.scroll) * project_row_height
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
	for depth in -1 .. row.depth {
		editor.window.fill_rect(editorplatform.Rect{
			x: editor.project_guide_x(depth)
			y: y
			width: 1
			height: project_row_height
		}, editor.theme.project_guide)!
	}
}

// project_guide_parent returns the guide drawn after `guide` for a row: its
// folder's parent, the root guide, or -1 after the root.
fn (editor &Editor) project_guide_parent(guide int) int {
	if guide == project_root_guide { return -1 }
	parent := editor.project.rows[guide].parent
	return if parent >= 0 { parent } else { project_root_guide }
}

fn (editor &Editor) project_guide_at(index int, x f64, y f64) ?int {
	for guide := editor.project_guide_parent(index); guide != -1; guide = editor.project_guide_parent(guide) {
		bounds := editor.project_guide_bounds(index, guide)
		if x >= bounds.x - 3 && x < bounds.x + bounds.width + 3 && y >= bounds.y
			&& y < bounds.y + bounds.height {
			return guide
		}
	}
	return none
}

fn (mut editor Editor) draw_project_guides(index int, active int, hovered int) ! {
	for guide := editor.project_guide_parent(index); guide != -1; guide = editor.project_guide_parent(guide) {
		bounds := editor.project_guide_bounds(index, guide)
		color := if guide == active || guide == hovered { editor.theme.project_guide_active } else { editor.theme.project_guide }
		editor.window.fill_rect(bounds, color)!
	}
}
