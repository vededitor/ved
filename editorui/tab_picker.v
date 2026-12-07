// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorplatform
import fuzzymatcher
import os

fn (mut editor Editor) begin_tab_picker() {
	mut candidates := []fuzzymatcher.StringCandidate{cap: editor.tabs.len}
	for id in 0 .. editor.tabs.len {
		path := &editor.tabs[id].document.path
		label := if path.len == 0 {
			'Untitled (tab ${id + 1})'
		} else {
			editor.project.tree.relative_path(path) or { path.clone() }
		}
		candidates << fuzzymatcher.string_candidate(id, label)
	}
	editor.tab_picker = FuzzyPicker{ candidates: candidates }
	editor.begin_prompt(.tab_picker, ''.to_owned())
	editor.reset_tab_matches()
}

fn (mut editor Editor) reset_tab_matches() {
	query := editor.prompt_text.trim_space()
	defer { drop_owned(query) }
	editor.tab_picker.reset_matches(&query, editor.active_tab)
}

fn (mut editor Editor) activate_tab_match(index int) {
	if index >= editor.tab_picker.matches.len { return }
	target := editor.tab_picker.matches[index].id
	editor.dismiss_prompt()
	editor.activate_tab(target)
	editor.focus_document()
	editor.needs_redraw = true
}

fn (mut editor Editor) click_tab_match(x f64, y f64) {
	layout := editor.picker_layout(editor.tab_picker.selected, picker_row_height)
	index := layout.row_at(x, y) or { return }
	editor.activate_tab_match(index)
}

fn (mut editor Editor) draw_tab_picker() ! {
	layout := editor.picker_layout(editor.tab_picker.selected, picker_row_height)
	left := layout.left + 20
	title := 'Switch Tab'
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.tab_picker.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == editor.tab_picker.selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y,
				width: layout.width - 24, height: picker_row_height }, selection)!
		}
		id := editor.tab_picker.matches[index].id
		label := &editor.tab_picker.candidates[id].text
		name := os.file_name(*label)
		defer { drop_owned(name) }
		if editor.tabs[id].document.is_dirty() {
			mark := '•'
			editor.window.draw_text(&mark, left, y + 3, 13, accent)!
		}
		editor.window.draw_text(&name, left + 14, y + 3, 13, foreground)!
		if name.len < label.len {
			directory := os.dir(*label)
			defer { drop_owned(directory) }
			metrics := editor.window.measure_text(&name, 13)!
			editor.window.draw_text(&directory, left + 26 + metrics.width, y + 4, 12, muted)!
		}
	}
	editor.window.pop_clip()!
	hint := if end == 0 { 'No matching tabs' } else { '↑ ↓  Select     Enter  Switch     Esc  Close' }
	editor.window.draw_text(&hint, left, layout.top + layout.height - 23, 12, muted)!
}
