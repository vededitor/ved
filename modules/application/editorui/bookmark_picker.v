// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import modules.search.fuzzymatcher

const bookmark_row_height = 42
const bookmark_preview_columns = 80

// Disk reloads wait until the prompt closes, so rows stay stable in the picker.
struct BookmarkTarget implements Copy {
	tab         int
	row         int
	heading_len int
}

struct BookmarkPicker implements Owned {
mut:
	picker  FuzzyPicker
	targets []BookmarkTarget
}

fn (mut editor Editor) begin_bookmark_picker() {
	mut candidates := []fuzzymatcher.StringCandidate{}
	mut targets := []BookmarkTarget{}
	for tab in 0 .. editor.tabs.len {
		document := &editor.tabs[tab].document
		labels := document.bookmark_labels()
		defer { drop_owned(labels) }
		if labels.len == 0 { continue }
		mut rows := labels.keys()
		defer { drop_owned(rows) }
		rows.sort()
		path := if document.path.len == 0 {
			'Untitled (tab ${tab + 1})'
		} else {
			editor.project.tree.relative_path(&document.path) or { document.path.clone() }
		}
		defer { drop_owned(path) }
		for row in rows {
			heading := '${path}:${row + 1}'
			defer { drop_owned(heading) }
			line := document.text_range(document.line_start(row), document.offset_at(row, bookmark_preview_columns))
			defer { drop_owned(line) }
			preview := line.trim_space()
			defer { drop_owned(preview) }
			label := labels[row].clone()
			defer { drop_owned(label) }
			candidates << fuzzymatcher.string_candidate(targets.len, if label.len == 0 {
				'${heading} ${preview}'
			} else if preview.len == 0 {
				'${heading} ${label}'
			} else {
				'${heading} ${label} · ${preview}'
			})
			targets << BookmarkTarget{ tab: tab, row: row, heading_len: heading.len }
		}
	}
	editor.bookmark_picker = BookmarkPicker{ picker: FuzzyPicker{ candidates: candidates }, targets: targets }
	editor.begin_prompt(.bookmark_picker, ''.to_owned())
	editor.reset_bookmark_matches()
}

fn (mut editor Editor) reset_bookmark_matches() {
	query := editor.prompt_text.trim_space()
	defer { drop_owned(query) }
	editor.bookmark_picker.picker.reset_matches(&query, 0)
	editor.status = ''
}

fn (mut editor Editor) activate_bookmark_match(index int) {
	if index >= editor.bookmark_picker.picker.matches.len { return }
	id := editor.bookmark_picker.picker.matches[index].id
	target := editor.bookmark_picker.targets[id]
	origin := editor.navigation_location()
	editor.dismiss_prompt()
	editor.promote_preview_tab(target.tab)
	editor.activate_tab(target.tab)
	editor.go_to_location(editorapp.FileLocation{ line: u32(target.row + 1) })
	editor.record_navigation(origin)
}

fn (mut editor Editor) click_bookmark_match(x f64, y f64) {
	layout := editor.picker_layout(editor.bookmark_picker.picker.selected, bookmark_row_height)
	index := layout.row_at(x, y) or { return }
	editor.activate_bookmark_match(index)
}

fn (mut editor Editor) draw_bookmark_picker() ! {
	selected := editor.bookmark_picker.picker.selected
	layout := editor.picker_layout(selected, bookmark_row_height)
	left := layout.left + 20
	title := 'Bookmarks'
	editor.draw_picker_header(layout, &title)!
	end := imin(editor.bookmark_picker.picker.matches.len, layout.first + layout.rows)
	for index in layout.first .. end {
		y := layout.top + picker_rows_top + (index - layout.first) * bookmark_row_height
		if index == selected {
			editor.window.fill_rect(editorplatform.Rect{ x: layout.left + 12, y: y,
				width: layout.width - 24, height: bookmark_row_height }, editor.theme.selection)!
		}
		id := editor.bookmark_picker.picker.matches[index].id
		text := &editor.bookmark_picker.picker.candidates[id].text
		heading_len := editor.bookmark_picker.targets[id].heading_len
		heading := (*text)[..heading_len]
		defer { drop_owned(heading) }
		editor.window.draw_ui_text(&heading, left, y + 3, 13, editor.theme.foreground)!
		if text.len > heading_len + 1 {
			detail := (*text)[heading_len + 1..]
			defer { drop_owned(detail) }
			editor.window.draw_ui_text(&detail, left, y + 21, 12, editor.theme.muted)!
		}
	}
	editor.window.pop_clip()!
	hint := if editor.bookmark_picker.targets.len == 0 {
		'No bookmarks in open tabs'
	} else if end == 0 {
		'No matching bookmarks'
	} else {
		'↑ ↓  Select     Enter  Jump     Esc  Close'
	}
	editor.window.draw_ui_text(&hint, left, layout.top + layout.height - 23, 12, editor.theme.muted)!
}
