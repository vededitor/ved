// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import math

// Zed's project panel labels use the default label size, 0.875 rem.
const project_label_size = $if macos { 14.0 } $else { 13.0 }
const project_label_top = $if macos { 3.5 } $else { 3.0 }
const macos_project_indent = 20

struct ProjectRow implements Copy {
	first int
	last  int
	depth int
	parent int = -1
}

// A displayed row can span several tree entries. Keep selection in terms of
// real entries so file operations continue to act on an individual folder.
fn (mut editor Editor) rebuild_project_rows() {
	$if macos {
		selected := editor.project.selected
		path := editor.project_entry_path(selected)
		defer { drop_owned(path) }
		editor.project.tree.load_compact_folders(&editor.project.unfolded_folders)
		editor.project.selected = editor.project_row_for_path(&path, selected)
	}
	revision := editor.project.tree.revision()
	if previous := editor.project.rows_revision {
		if previous == revision { return }
	}
	editor.project.rows_revision = revision
	editor.project.horizontal_extent = none
	editor.clear_project_hover()
	$if macos {
		entries := &editor.project.tree.entries
		n := entries.len
		mut ends := []int{len: n}
		for first := n - 1; first >= 0; first-- {
			mut end := first + 1
			for end < n && (*entries)[end].depth > (*entries)[first].depth { end = ends[end] }
			ends[first] = end
		}
		mut ancestors := []int{}
		mut rows := []ProjectRow{cap: n}
		creation_parent := editor.project.creation_parent or { -1 }
		for first := 0; first < n; {
			for ancestors.len > 0 && ends[rows[ancestors.last()].last] <= first {
				ancestors.delete_last()
			}
			mut last := first
			for last != creation_parent && last + 1 < ends[last] {
				child := last + 1
				if !(*entries)[child].folder || ends[child] != ends[last] { break }
				if (*entries)[last].path in editor.project.unfolded_folders { break }
				last = child
			}
			parent := if ancestors.len > 0 { ancestors.last() } else { -1 }
			rows << ProjectRow{ first: first, last: last, depth: ancestors.len, parent: parent }
			if last + 1 < ends[last] { ancestors << rows.len - 1 }
			first = last + 1
		}
		editor.project.rows = rows
	} $else {
		mut rows := []ProjectRow{cap: editor.project.tree.entries.len}
		for index, entry in editor.project.tree.entries {
			rows << ProjectRow{ first: index, last: index, depth: entry.depth }
		}
		editor.project.rows = rows
	}
}

fn (editor &Editor) project_visible_row(entry int) int {
	mut first := 0
	mut end := editor.project.rows.len
	for first < end {
		middle := first + (end - first) / 2
		if editor.project.rows[middle].last < entry {
			first = middle + 1
		} else {
			end = middle
		}
	}
	return imax(0, imin(first, editor.project.rows.len - 1))
}

fn (mut editor Editor) select_project_row(row int) {
	if editor.project.rows.len == 0 { return }
	index := imax(0, imin(row, editor.project.rows.len - 1))
	editor.project.selected = editor.project.rows[index].last
}

fn (mut editor Editor) move_project_selection(rows int) {
	editor.select_project_row(editor.project_visible_row(editor.project.selected) + rows)
}

fn (editor &Editor) project_icon_x(row ProjectRow) f64 {
	$if macos {
		// Depth -1 is the root row; its icon starts 8 points into the panel.
		return f64(editor.project_left() + 8 + (row.depth + 1) * macos_project_indent) - editor.project.scroll_x
	}
	return f64(editor.project_left() + 12 + row.depth * 14) - editor.project.scroll_x
}

fn (editor &Editor) project_label_x(row ProjectRow) f64 {
	offset := $if macos { 22 } $else { 16 }
	return editor.project_icon_x(row) + offset
}

// Zed pads each folded folder name by two points, so its separator has two
// points on either side.
const project_component_padding = $if macos { 2.0 } $else { 0.0 }

// project_text_width is the width a label takes in Zed's layout, where
// GPUI rounds text widths up to whole points.
fn project_text_width(width f64) f64 {
	return $if macos { math.ceil(width) } $else { width }
}

fn (mut editor Editor) project_component_at(row ProjectRow, x f64) int {
	mut left := editor.project_label_x(row)
	if row.first == row.last || x < left { return row.last }
	separator := '/'
	gap := editor.window.measure_ui_text(&separator, project_label_size) or { return row.last }
	for index in row.first .. row.last {
		label := &editor.project.tree.entries[index].name
		metrics := editor.window.measure_ui_text(label, project_label_size) or { return row.last }
		left += project_text_width(metrics.width) + project_text_width(gap.width) + 2 * project_component_padding
		if x < left { return index }
	}
	return row.last
}

fn (mut editor Editor) draw_project_label(row ProjectRow, y f64, color editorplatform.Color) ! {
	mut x := editor.project_label_x(row)
	if row.first == row.last {
		entry := &editor.project.tree.entries[row.last]
		entry_color := editor.project_clipboard_color(&entry.path, color)
		editor.window.draw_ui_text(&entry.name, x, y + project_label_top, project_label_size, entry_color)!
		return
	}
	separator := '/'
	gap := editor.window.measure_ui_text(&separator, project_label_size)!
	for index in row.first .. row.last + 1 {
		entry := &editor.project.tree.entries[index]
		label := &entry.name
		entry_color := editor.project_clipboard_color(&entry.path, color)
		editor.window.draw_ui_text(label, x, y + project_label_top, project_label_size, entry_color)!
		metrics := editor.window.measure_ui_text(label, project_label_size)!
		if editor.project.focused && editor.project.selected == index {
			editor.window.fill_rect(editorplatform.Rect{ x: x, y: y + project_label_top + 16, width: metrics.width, height: 1 }, color)!
		}
		x += project_text_width(metrics.width)
		if index < row.last {
			x += project_component_padding
			editor.window.draw_ui_text(&separator, x, y + project_label_top, project_label_size, color)!
			x += project_text_width(gap.width) + project_component_padding
		}
	}
}

fn (editor &Editor) project_clipboard_color(path &string, color editorplatform.Color) editorplatform.Color {
	return if editor.project_cut_pending && editor.project_copy_source.contains_path(path) { editor.theme.muted } else { color }
}
