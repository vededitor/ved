// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.platform.native.editorplatform
import modules.search.fuzzymatcher
import os

fn (editor &Editor) is_tab_picker() bool {
	return editor.prompt in [.tab_picker, .closed_tab_picker, .recent_file_picker]
}

fn (mut editor Editor) begin_tab_picker(kind PromptKind) {
	count := match kind {
		.closed_tab_picker { editor.closed_tabs.len }
		.recent_file_picker { editor.recent_files.len }
		else { editor.tabs.len }
	}
	mut candidates := []fuzzymatcher.StringCandidate{cap: count}
	for id in 0 .. count {
		path := match kind {
			.closed_tab_picker { &editor.closed_tabs[count - 1 - id].path }
			.recent_file_picker { &editor.recent_files[count - 1 - id] }
			else { &editor.tabs[id].document.path }
		}
		label := if path.len == 0 {
			'Untitled (tab ${id + 1})'
		} else {
			editor.project.tree.relative_path(path) or { path.clone() }
		}
		candidates << fuzzymatcher.string_candidate(id, label)
	}
	editor.tab_picker = FuzzyPicker{ candidates: candidates, nucleo: true }
	editor.begin_prompt(kind, ''.to_owned())
	editor.reset_tab_matches()
}

fn (mut editor Editor) reset_tab_matches() {
	query := editor.prompt_text.trim_space()
	defer { drop_owned(query) }
	initial := if editor.prompt == .tab_picker { editor.active_tab } else { 0 }
	editor.tab_picker.reset_matches(&query, initial)
	editor.status = ''
}

fn (mut editor Editor) activate_tab_match(index int, keep_open bool) {
	if index >= editor.tab_picker.matches.len { return }
	target := editor.tab_picker.matches[index].id
	match editor.prompt {
		.closed_tab_picker {
			editor.reopen_closed_tab_at(editor.closed_tabs.len - 1 - target) or {
				editor.report(err.msg())
				return
			}
		}
		.recent_file_picker {
			path := editor.recent_files[editor.recent_files.len - 1 - target].clone()
			editor.open_file(path, false, none) or {
				editor.report(err.msg())
				return
			}
		}
		else {
			if keep_open { editor.promote_preview_tab(target) }
			editor.activate_tab(target)
			editor.focus_document()
		}
	}
	editor.dismiss_prompt()
	editor.status = ''
	editor.needs_redraw = true
}

fn (mut editor Editor) click_tab_match(x f64, y f64) {
	layout := editor.picker_layout(editor.tab_picker.selected, picker_row_height)
	index := layout.row_at(x, y) or { return }
	editor.activate_tab_match(index, false)
}

fn (mut editor Editor) draw_tab_picker() ! {
	layout := editor.picker_layout(editor.tab_picker.selected, picker_row_height)
	left := layout.left + 20
	kind := editor.prompt
	title := match kind {
		.closed_tab_picker { 'Recently Closed Tabs' }
		.recent_file_picker { 'Recently Opened Files' }
		else { 'Switch Tab' }
	}
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.tab_picker.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == editor.tab_picker.selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y,
				width: layout.width - 24, height: picker_row_height }, editor.theme.selection)!
		}
		id := editor.tab_picker.matches[index].id
		label := &editor.tab_picker.candidates[id].text
		name := os.file_name(*label)
		defer { drop_owned(name) }
		if kind == .tab_picker && editor.tab_dirty(id) {
			mark := '•'
			editor.window.draw_ui_text(&mark, left, y + 3, 13, editor.theme.accent)!
		}
		preview := kind == .tab_picker && editor.tabs[id].preview
		if preview {
			editor.window.draw_ui_italic_text(&name, left + 14, y + 3, 13, editor.theme.foreground)!
		} else {
			editor.window.draw_ui_text(&name, left + 14, y + 3, 13, editor.theme.foreground)!
		}
		if name.len < label.len {
			directory := os.dir(*label)
			defer { drop_owned(directory) }
			metrics := if preview {
				editor.window.measure_ui_italic_text(&name, 13)!
			} else {
				editor.window.measure_ui_text(&name, 13)!
			}
			editor.window.draw_ui_text(&directory, left + 26 + metrics.width, y + 4, 12, editor.theme.muted)!
		}
	}
	editor.window.pop_clip()!
	hint := if editor.tab_picker.candidates.len == 0 {
		if kind == .recent_file_picker { 'No recently opened files' } else { 'No recently closed tabs' }
	} else if end == 0 {
		if kind == .recent_file_picker { 'No matching files' } else { 'No matching tabs' }
	} else {
		match kind {
			.closed_tab_picker { '↑ ↓  Select     Enter  Reopen     Esc  Close' }
			.recent_file_picker { '↑ ↓  Select     Enter  Open     Esc  Close' }
			else {
				target := editor.tab_picker.matches[editor.tab_picker.selected].id
				if editor.tabs[target].preview {
					'Enter  Switch     Shift+Enter  Keep Open     Esc  Close'
				} else {
					'↑ ↓  Select     Enter  Switch     Esc  Close'
				}
			}
		}
	}
	editor.window.draw_ui_text(&hint, left, layout.top + layout.height - 23, 12, editor.theme.muted)!
}
