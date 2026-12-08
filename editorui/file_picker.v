// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp
import editorplatform
import os

const picker_batch = 256
const picker_limit = 50
const picker_row_height = 24
const picker_rows_top = 96

enum FilePickerOpenMode {
	regular
	preview
	open_and_continue
	marked
}

struct FilePickerMark implements Copy {
	id       int
	location ?editorapp.FileLocation
}

struct FilePicker implements Owned {
mut:
	files         editorapp.ProjectFiles
	search        editorapp.FileSearch
	matches       []editorapp.FileMatch
	marked        []FilePickerMark
	matched       int
	selected      int
	moved         bool
	direct_query  bool
	direct_target editorapp.OpenTarget
}

fn (editor &Editor) local_search_root() string {
	return if editor.project.tree.root.len > 0 {
		editor.project.tree.root.clone()
	} else if editor.tabs[editor.active_tab].document.path.len > 0 {
		os.dir(editor.tabs[editor.active_tab].document.path)
	} else {
		''.to_owned()
	}
}

fn (mut editor Editor) begin_file_picker() {
	root := editor.local_search_root()
	if root.len == 0 || !os.is_dir(root) {
		editor.begin_prompt(.open, ''.to_owned())
		return
	}
	mut files := editorapp.project_files(root) or {
		editor.report(err.msg())
		return
	}
	files.seed_recent_paths(&editor.recent_files)
	editor.file_picker = FilePicker{ files: files }
	editor.begin_prompt(.file_picker, ''.to_owned())
	editor.status = ''
	editor.advance_file_picker()
}

fn (mut editor Editor) reset_file_matches() {
	editor.file_picker.matches = []editorapp.FileMatch{}
	editor.file_picker.matched = 0
	editor.file_picker.selected = 0
	editor.file_picker.moved = false
	query := editor.prompt_text.trim_space()
	editor.status = ''
	editor.file_picker.direct_query = os.is_abs_path(query) || editorapp.is_file_url_reference(&query)
	if editor.file_picker.direct_query {
		editor.file_picker.direct_target = editorapp.resolve_existing_file(&query) or { editorapp.OpenTarget{} }
		return
	}
	editor.file_picker.direct_target = editorapp.OpenTarget{}
	editor.file_picker.search = editorapp.file_search(&query)
	editor.advance_file_picker()
}

fn (mut editor Editor) advance_file_picker() {
	if editor.file_picker.direct_query { return }
	if !editor.file_picker.files.scanning() && editor.file_picker.matched == editor.file_picker.files.len() { return }
	editor.file_picker.files.scan(picker_batch)
	first := editor.file_picker.matched
	end := imin(first + picker_batch, editor.file_picker.files.len())
	if end > first {
		editor.file_picker.search.match_batch(&editor.file_picker.files, first, end)
		editor.file_picker.add_matches()
		editor.file_picker.matched = end
	}
	editor.needs_redraw = true
}

fn (mut picker FilePicker) add_matches() {
	if picker.search.matches.len == 0 { return }
	selected_id := if picker.moved && picker.selected < picker.matches.len {
		picker.matches[picker.selected].id
	} else {
		-1
	}
	for found in picker.search.matches { picker.matches << found }
	picker.matches.sort_with_compare(fn (a &editorapp.FileMatch, b &editorapp.FileMatch) int {
		if a.literal != b.literal { return if a.literal { -1 } else { 1 } }
		if a.score != b.score { return if a.score > b.score { -1 } else { 1 } }
		return a.id - b.id
	})
	if picker.matches.len > picker_limit {
		picker.matches.delete_many(picker_limit, picker.matches.len - picker_limit)
	}
	picker.selected = 0
	if selected_id >= 0 {
		for index, found in picker.matches {
			if found.id == selected_id {
				picker.selected = index
				return
			}
		}
		picker.moved = false
	}
}

fn (mut editor Editor) move_file_match(rows int) {
	if editor.file_picker.matches.len == 0 { return }
	editor.file_picker.selected = imax(0, imin(editor.file_picker.matches.len - 1,
		editor.file_picker.selected + rows))
	editor.file_picker.moved = true
	editor.needs_redraw = true
}

fn (picker &FilePicker) marked_index(id int) ?int {
	for index, result in picker.marked {
		if result.id == id { return index }
	}
	return none
}

fn (mut editor Editor) toggle_file_mark() {
	if editor.file_picker.matches.len == 0 { return }
	result := editor.file_picker.matches[editor.file_picker.selected]
	if index := editor.file_picker.marked_index(result.id) {
		editor.file_picker.marked.delete(index)
	} else {
		location := editor.file_picker.result_location(result)
		editor.file_picker.marked << FilePickerMark{ id: result.id, location: location }
	}
	editor.move_file_match(1)
}

fn (picker &FilePicker) result_count() int {
	if !picker.direct_query { return picker.matches.len }
	return if picker.direct_target.path.len > 0 { 1 } else { 0 }
}

fn (picker &FilePicker) selected_file() !editorapp.OpenTarget {
	if picker.direct_query {
		return editorapp.OpenTarget{
			path: picker.direct_target.path.clone()
			location: picker.direct_target.location
		}
	}
	result := picker.matches[picker.selected]
	return picker.indexed_file(result.id, picker.result_location(result))
}

fn (picker &FilePicker) result_location(result editorapp.FileMatch) ?editorapp.FileLocation {
	if result.literal { return none }
	return picker.search.location
}

fn (picker &FilePicker) indexed_file(id int, location ?editorapp.FileLocation) !editorapp.OpenTarget {
	relative := picker.files.relative_path(id)
	path := os.join_path(picker.files.root, relative)
	return editorapp.OpenTarget{ path: editorapp.document_path(&path)!, location: location }
}

fn (mut editor Editor) open_marked_file(result FilePickerMark) ! {
	target := editor.file_picker.indexed_file(result.id, result.location)!
	location := target.location
	editor.open_file(target.path, false, location)!
}

fn (mut editor Editor) open_marked_files() ! {
	mut failed := []FilePickerMark{}
	mut first_error := ''
	for index in 0 .. editor.file_picker.marked.len {
		result := editor.file_picker.marked[index]
		editor.open_marked_file(result) or {
			failed << result
			if first_error.len == 0 { first_error = err.msg() }
		}
	}
	editor.file_picker.marked = failed
	if first_error.len > 0 { return error(first_error) }
}

fn (mut editor Editor) open_file_match(mode FilePickerOpenMode) ! {
	if mode == .marked {
		editor.open_marked_files()!
	} else {
		if editor.file_picker.result_count() == 0 { return }
		target := editor.file_picker.selected_file()!
		location := target.location
		if mode == .preview {
			editor.open_file_preview(target.path, location)!
			editor.focus_document()
		} else {
			editor.open_file(target.path, false, location)!
		}
	}
	if mode == .open_and_continue {
		if !editor.file_picker.direct_query && editor.file_picker.marked.len > 0 {
			result := editor.file_picker.matches[editor.file_picker.selected]
			if index := editor.file_picker.marked_index(result.id) {
				editor.file_picker.marked.delete(index)
			}
		}
		editor.move_file_match(1)
	} else {
		editor.dismiss_prompt()
	}
	editor.status = ''
	editor.needs_redraw = true
}

struct PickerLayout implements Copy {
	left      f64
	top       f64
	width     f64
	height    f64
	rows      int
	first     int
	row_height int
}

fn (editor &Editor) picker_layout(selected int, row_height int) PickerLayout {
	width := fmin(680, fmax(64, editor.width - 32))
	footer := if editor.prompt == .project_search { 62 } else { 30 }
	rows := imin(9, imax(1, (editor.height - 136 - footer) / row_height))
	height := picker_rows_top + rows * row_height + footer
	return PickerLayout{
		left: (editor.width - width) / 2
		top: fmax(8, fmin(editor.height * 0.16, editor.height - height - 30))
		width: width
		height: height
		rows: rows
		first: imax(0, selected - rows + 1)
		row_height: row_height
	}
}

fn (layout PickerLayout) row_at(x f64, y f64) ?int {
	local_y := y - layout.top - picker_rows_top
	if x < layout.left || x >= layout.left + layout.width || local_y < 0 { return none }
	row := int(local_y) / layout.row_height
	if row >= layout.rows { return none }
	return layout.first + row
}

fn (mut editor Editor) click_file_picker(x f64, y f64) {
	layout := editor.picker_layout(editor.file_picker.selected, picker_row_height)
	index := layout.row_at(x, y) or { return }
	if index < editor.file_picker.result_count() {
		editor.file_picker.selected = index
		editor.file_picker.moved = true
		editor.open_file_match(.regular) or { editor.report(err.msg()) }
	}
}

fn (mut editor Editor) draw_picker_header(layout PickerLayout, title &string) ! {
	left := layout.left
	top := layout.top
	width := layout.width
	editor.window.fill_rect(editorplatform.Rect{ x: left - 1, y: top - 1, width: width + 2, height: layout.height + 2 }, editor.theme.accent)!
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: width, height: layout.height }, editor.theme.panel)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 20, y: top + 12, width: width - 40, height: 26 })!
	editor.window.draw_ui_text(title, left + 20, top + 16, 17, editor.theme.foreground)!
	editor.window.pop_clip()!
	editor.draw_prompt_field(left, top, width)!
	editor.window.push_clip(editorplatform.Rect{ x: left + 12, y: top + picker_rows_top, width: width - 24, height: layout.rows * layout.row_height })!
}

fn (mut editor Editor) draw_file_picker() ! {
	layout := editor.picker_layout(editor.file_picker.selected, picker_row_height)
	left := layout.left
	top := layout.top
	width := layout.width
	title := 'Find File'
	editor.draw_picker_header(layout, &title)!
	count := editor.file_picker.result_count()
	marked_count := editor.file_picker.marked.len
	show_marks := marked_count > 0 && !editor.file_picker.direct_query
	end := imin(count, layout.first + layout.rows)
	for index in layout.first .. end {
		y := top + picker_rows_top + (index - layout.first) * picker_row_height
		if index == editor.file_picker.selected {
			editor.window.fill_rect(editorplatform.Rect{ x: left + 12, y: y, width: width - 24, height: picker_row_height }, editor.theme.selection)!
		}
		if show_marks
			&& editor.file_picker.marked_index(editor.file_picker.matches[index].id) != none {
			mark := '✓'
			editor.window.draw_ui_text(&mark, left + 15, y + 3, 13, editor.theme.accent)!
		}
		path := if editor.file_picker.direct_query {
			editor.file_picker.direct_target.path.clone()
		} else {
			editor.file_picker.files.relative_path(editor.file_picker.matches[index].id)
		}
		x := left + if show_marks { 32 } else { 20 }
		editor.window.draw_ui_text(&path, x, y + 3, 13, editor.theme.foreground)!
	}
	editor.window.pop_clip()!
	scanning := !editor.file_picker.direct_query && (editor.file_picker.files.scanning()
		|| editor.file_picker.matched < editor.file_picker.files.len())
	hint := if marked_count > 0 {
		'${marked_count} marked   Enter  Open Marked'
	} else if scanning {
		'Searching…'
	} else if count == 0 {
		'No matching files'
	} else {
		full_hint := $if macos {
			if editor.file_picker.direct_query {
				'Enter  Open     Shift+Enter  Open and Continue     Option+Enter  Preview     Esc  Close'
			} else {
				'Tab  Mark     Enter  Open     Shift+Enter  Open and Continue     Option+Enter  Preview     Esc  Close'
			}
		} $else {
			if editor.file_picker.direct_query {
				'Enter  Open     Shift+Enter  Open and Continue     Esc  Close'
			} else {
				'Tab  Mark     Enter  Open     Shift+Enter  Open and Continue     Esc  Close'
			}
		}
		if editor.window.measure_ui_text(&full_hint, 12)!.width <= width - 40 {
			full_hint
		} else if !editor.file_picker.direct_query {
			'Tab  Mark     Shift+Enter  Open & Stay'
		} else {
			'Shift+Enter  Open and Continue'
		}
	}
	defer { unsafe { hint.free() } }
	editor.window.draw_ui_text(&hint, left + 20, top + layout.height - 23, 12, editor.theme.muted)!
}
