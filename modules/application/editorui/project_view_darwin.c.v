// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import os

// Zed 1.31.0's project search is a tab. Its toolbar is the ProjectSearchBar:
// Collapse All, the query input with its case, whole word and regex
// options, Toggle Filters and Toggle Replace, then the match navigation and
// count. Its body is a multibuffer of excerpts, two context lines around
// each match, under a header for each file. zed.v draws the results
// read-only: Enter moves the keyboard from the query to the results, as
// Zed's confirmed search does, and Enter or Alt+Enter there opens the
// selected match, as Zed's Open File does.
const search_view_context = 2
// The query input's top and its row's center, below the tab bar.
const search_view_input_top = 6.0
const search_view_center = 22.0
// The input starts after the toolbar's padding and the 20-point Collapse
// All button, and the mode column keeps its 256-point minimum after it.
const search_view_input_left = 38.0
// Zed's buffer header: 4 points of padding around a box two lines tall,
// which ends 15 points before the pane's right edge.
const search_header_padding = 4.0
const search_header_right = 15.0
const search_header_radius = 4.0
const search_header_chevron_left = 11.5
const search_header_name_left = 64.0
// The file name's button and the path label: 4 points of button padding
// and a 2-point gap.
const search_header_path_gap = 6.0
// The breadcrumb's divider, 6 points after the path, and the symbols after it.
const search_header_divider_gap = 6.0
const search_header_symbols_gap = 8.5
// Open File's outlined button, 8 points inside the box's right edge.
const search_open_button_right = 9.5
const search_open_button_height = 23.0
// The editor's rem is the buffer font size times 1.125, so the button's
// 14-point label and key icons are 14.77 points.
const search_open_label_size = 14.0 * 16.875 / 16.0
// The header's labels use the buffer font at that size too.
const search_header_label_size = search_open_label_size
const search_open_padding = 4.75
const search_open_key_gap = 7.0
const search_open_key_pitch = 15.0
const search_open_label_top = 2.0
// Expand Excerpt's icon is 1.2 times the buffer font.
const search_expand_icon_left = 10.5

enum SearchRowKind {
	header
	boundary
	line
}

// SearchViewRow is one display row of the results. A header is two rows
// tall and covers matches first .. end of one file.
struct SearchViewRow implements Copy {
	kind   SearchRowKind
	first  int
	end    int
	row    int
	expand int
	expand_match int
}

const search_expand_up = 1
const search_expand_down = 2

// project_search_seed is Zed's QuerySeed: the buffer search query while
// the bar's query has the keyboard, else the cursor's suggestion, escaped
// for a regex search.
fn (editor &Editor) project_search_seed() string {
	if editor.search_bar_handoff.len > 0 { return editor.search_bar_handoff.clone() }
	seed := editor.cursor_search_seed(true)
	if seed.len > 0 && editor.project_search_options.regex { return editorapp.regex_escape(seed) }
	return seed
}

fn (editor &Editor) search_view_tab() ?int {
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].project_search { return index }
	}
	return none
}

fn (editor &Editor) saved_search_origin(document &editorapp.Document) SavedSearchOrigin {
	search := editor.search_view_tab() or { return SavedSearchOrigin{} }
	checkpoint := document.project_history_checkpoint(editor.tabs[search].navigation_id) or {
		return SavedSearchOrigin{}
	}
	return SavedSearchOrigin{
		tab_id: editor.tabs[search].navigation_id
		path: document.path.clone()
		checkpoint: checkpoint
	}
}

fn (editor &Editor) search_view_active() bool {
	return editor.tabs[editor.active_tab].project_search
}

// deploy_search_view opens the project search tab after the active tab, or
// returns to the open one with its query selected. As in Zed, the buffer
// search bar's query, a selection or the word at the caret becomes the
// query.
fn (mut editor Editor) deploy_search_view(root string, folder_label string) {
	initial := editor.project_search_seed()
	origin := editor.navigation_location()
	if index := editor.search_view_tab() {
		moved := editor.project_search.files.root != root
		if moved {
			files := editorapp.project_files(root) or {
				editor.report(err.msg())
				return
			}
			editor.project_search.files = files
		}
		editor.project_search.folder_label = folder_label
		editor.activate_tab(index)
		editor.record_navigation(origin)
		query := if initial.len > 0 { initial.clone() } else { editor.project_search.query.clone() }
		// Zed's deploy focuses the query, whichever field had the keyboard.
		editor.project_search.field = 0
		editor.begin_prompt(.project_search, query)
		editor.project_search.results_focused = false
		if initial.len > 0 || moved { editor.reset_project_search() }
		editor.status = ''
		return
	}
	files := editorapp.project_files(root) or {
		editor.report(err.msg())
		return
	}
	editor.project_search = ProjectTextSearch{ files: files, folder_label: folder_label }
	editor.insert_tab(Tab{ document: editorapp.new_untitled(), project_search: true }, editor.active_tab + 1)
	editor.record_navigation(origin)
	editor.begin_prompt(.project_search, initial)
	editor.reset_project_search()
	editor.status = ''
}

// sync_search_view_focus gives the keyboard back to the search tab's query
// or results after a click or a command left it without a prompt.
fn (mut editor Editor) sync_search_view_focus() {
	if !editor.search_view_active() {
		if editor.prompt == .project_search { editor.prompt = .none }
		return
	}
	if editor.prompt == .none && !editor.project.focused {
		editor.focus_search_view_field(editor.project_search.field)
		editor.project_search.results_focused = false
	}
}

// park_search_view_focus leaves the search tab without a prompt, keeping
// its query and results, so another part of the window takes the click.
fn (mut editor Editor) park_search_view_focus() {
	if editor.prompt == .project_search { editor.prompt = .none }
}

fn (mut editor Editor) close_search_view() {
	for mut tab in editor.tabs {
		if tab.saved_search.tab_id != 0 { tab.saved_search = SavedSearchOrigin{} }
	}
	editor.project_search = ProjectTextSearch{}
	if editor.prompt == .project_search { editor.prompt = .none }
}

// search_view_key handles the keys the search tab treats differently from a
// picker. It returns false for the prompt's usual editing keys.
fn (mut editor Editor) search_view_key(key u64, modifiers u32) bool {
	alt := modifiers & editorplatform.mod_alt != 0
	if key == editorplatform.key_escape {
		editor.project_search.results_focused = !editor.project_search.results_focused
		if editor.project_search.results_focused { editor.record_project_search_history(false) }
		editor.prompt_selection_end = 0
		editor.needs_redraw = true
		return true
	}
	// Handle Save All here because the prompt does not forward Option shortcuts.
	if key == `s` && modifiers in [editorplatform.mod_super | editorplatform.mod_alt,
		editorplatform.mod_control | editorplatform.mod_alt] {
		editor.start_save_all()
		return true
	}
	// In the replacement, Enter replaces the selected match and Cmd+Enter
	// every match.
	if key == editorplatform.key_enter && editor.project_search.field == 3 && !editor.project_search.results_focused
		&& modifiers in [u32(0), editorplatform.mod_super] {
		editor.replace_project_matches(modifiers == editorplatform.mod_super)
		return true
	}
	// Cmd+Shift+Enter collapses or expands every file, as Zed's Toggle All
	// Search Results does.
	if key == editorplatform.key_enter && modifiers == editorplatform.mod_super | editorplatform.mod_shift {
		editor.toggle_all_search_results()
		return true
	}
	if key == editorplatform.key_enter && modifiers & ~editorplatform.mod_alt == 0 {
		if editor.project_search.results_focused || alt {
			editor.open_project_match()
		} else if editor.project_search.matches.len > 0 {
			editor.record_project_search_history(true)
			editor.project_search.results_focused = true
			editor.project_search.selected = 0
			editor.project_search.scroll = 0
			editor.needs_redraw = true
		}
		return true
	}
	if editor.project_search.results_focused && modifiers == 0
		&& key in [editorplatform.key_page_up, editorplatform.key_page_down] {
		editor.page_search_results(if key == editorplatform.key_page_up { -1 } else { 1 })
		return true
	}
	if editor.project_search.results_focused
		&& ((modifiers == 0 && key in [editorplatform.key_home, editorplatform.key_end])
		|| (modifiers == editorplatform.mod_super && key in [editorplatform.key_up, editorplatform.key_down])) {
		last := key in [editorplatform.key_end, editorplatform.key_down]
		target := if last { editor.project_search.matches.len - 1 } else { 0 }
		editor.select_search_view_match(target - editor.project_search.selected)
		return true
	}
	if editor.project_search.results_focused && modifiers == 0
		&& key in [editorplatform.key_left, editorplatform.key_right] {
		selected := editor.project_search.selected
		if selected >= 0 && selected < editor.project_search.matches.len {
			path := &editor.project_search.matches[selected].path
			if (*path in editor.project_search.folded) != (key == editorplatform.key_left) {
				editor.project_search.chosen = true
				editor.toggle_search_file_fold(path.clone())
				editor.reveal_search_view_match()
			}
		}
		return true
	}
	if key in [editorplatform.key_up, editorplatform.key_down] && modifiers == 0 {
		up := key == editorplatform.key_up
		// In the query and the filters, Up and Down recall their history; in
		// the results each folded file is a single stop.
		if editor.project_search.results_focused {
			step := editor.project_search.visible_match_step(if up { -1 } else { 1 })
			if step != 0 { editor.select_search_view_match(step) }
		} else {
			editor.step_project_search_history(up)
		}
		return true
	}
	if key == `g` && modifiers & ~editorplatform.mod_shift == editorplatform.mod_super {
		editor.select_search_view_match(if modifiers & editorplatform.mod_shift != 0 { -1 } else { 1 })
		return true
	}
	// Cmd+Shift+J toggles the filter row; Tab and Shift+Tab move between the
	// query and the filters.
	if key == `j` && modifiers == editorplatform.mod_super | editorplatform.mod_shift {
		editor.toggle_search_view_filters()
		return true
	}
	if key == editorplatform.key_tab && modifiers & ~editorplatform.mod_shift == 0 && !editor.project_search.results_focused {
		// Zed cycles the query, the replacement and the filters shown.
		mut fields := [0]
		if editor.project_search.replace { fields << 3 }
		if editor.project_search.filters { fields << [1, 2] }
		current := fields.index(editor.project_search.field)
		if fields.len > 1 && current >= 0 {
			step := if modifiers & editorplatform.mod_shift != 0 { fields.len - 1 } else { 1 }
			editor.focus_search_view_field(fields[(current + step) % fields.len])
		}
		return true
	}
	// Cmd+Shift+H toggles the replace row, as Zed's Toggle Replace does.
	if key == `h` && modifiers == editorplatform.mod_super | editorplatform.mod_shift {
		editor.toggle_search_view_replace()
		return true
	}
	// Zed's Alt+Cmd+C and Alt+Cmd+W toggle Match Case and Whole Word.
	if key in [`c`, `w`, `x`, `g`] && modifiers == editorplatform.mod_super | editorplatform.mod_alt {
		editor.toggle_project_search_option(key)
		return true
	}
	if key == `f` && modifiers == editorplatform.mod_super {
		editor.project_search.results_focused = false
		editor.prompt_cursor = editor.prompt_text.len
		editor.prompt_selection_start = 0
		editor.prompt_selection_end = editor.prompt_text.len
		editor.needs_redraw = true
		return true
	}
	// The results are read-only.
	if editor.project_search.results_focused && modifiers & editorplatform.mod_super == 0
		&& key !in [editorplatform.key_tab] {
		return true
	}
	return false
}

// Measure a page in rendered rows. Context and boundaries take space but
// cannot be selected. All matches in a folded file share its header.
fn (mut editor Editor) page_search_results(direction int) {
	count := editor.project_search.matches.len
	if count == 0 { return }
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	mut offsets := []f64{len: count, init: -1.0}
	mut y := 0.0
	for row in rows {
		if row.kind == .header && editor.project_search.matches[row.first].path in editor.project_search.folded {
			for i in row.first .. row.end { offsets[i] = y }
		} else if row.kind == .line {
			for i in row.first .. row.end {
				if int(editor.project_search.matches[i].location.line) + editor.project_search.matches[i].line_breaks == row.row + 1 { offsets[i] = y }
			}
		}
		y += editor.search_row_height(row)
	}
	selected := editor.project_search.selected
	if offsets[selected] < 0 { return }
	// Leave room for the sticky file header.
	page := fmax(editor.line_height, editor.search_view_body_height() - 2 * editor.line_height)
	mut target := selected
	for i := selected + direction; i >= 0 && i < count; i += direction {
		if offsets[i] < 0 { continue }
		if offsets[i] == offsets[selected] && editor.project_search.matches[i].path in editor.project_search.folded { continue }
		target = i
		if (offsets[i] - offsets[selected]) * direction >= page { break }
	}
	if target == selected { return }
	editor.project_search.scroll = fmax(0, editor.project_search.scroll + offsets[target] - offsets[selected])
	editor.project_search.selected = target
	editor.project_search.chosen = true
	editor.reveal_search_row(&rows)
	editor.needs_redraw = true
}

// Arrow keys leave a folded header in one step. Match commands still
// visit each occurrence, including those inside folded files.
fn (search &ProjectTextSearch) visible_match_step(direction int) int {
	count := search.matches.len
	if count == 0 { return 0 }
	path := &search.matches[search.selected].path
	if *path !in search.folded { return direction }
	for distance in 1 .. count {
		step := distance * direction
		next := (search.selected + step + count) % count
		if search.matches[next].path != *path { return step }
	}
	return 0
}

// select_search_view_match moves to the next or previous match, wrapping
// around as Zed's Select Next Match does, and scrolls it into view.
fn (mut editor Editor) select_search_view_match(step int) {
	count := editor.project_search.matches.len
	if count == 0 { return }
	editor.project_search.selected = (editor.project_search.selected + step + count) % count
	editor.project_search.chosen = true
	editor.reveal_search_view_match()
	editor.needs_redraw = true
}

fn (mut editor Editor) reveal_search_view_match() {
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	editor.reveal_search_row(&rows)
}

fn (mut editor Editor) reveal_search_row(rows &[]SearchViewRow) {
	mut y := 0.0
	for row in rows {
		height := editor.search_row_height(row)
		if editor.search_row_selected(row) {
			view := editor.search_view_body_height()
			if y < editor.project_search.scroll + 2 * editor.line_height {
				editor.project_search.scroll = fmax(0, y - 2 * editor.line_height)
			} else if y + height > editor.project_search.scroll + view {
				editor.project_search.scroll = y + height - view
			}
			return
		}
		y += height
	}
}

fn (editor &Editor) search_row_selected(row SearchViewRow) bool {
	selected := editor.project_search.selected
	if selected < 0 || selected >= editor.project_search.matches.len { return false }
	found := &editor.project_search.matches[selected]
	if row.kind == .header {
		return selected >= row.first && selected < row.end && found.path in editor.project_search.folded
	}
	if row.kind != .line { return false }
	return found.path == editor.project_search.matches[row.first].path && int(found.location.line) + found.line_breaks - 1 == row.row
}

fn (editor &Editor) search_row_height(row SearchViewRow) f64 {
	return if row.kind == .header { 2 * editor.line_height } else { editor.line_height }
}

fn (editor &Editor) search_view_body_height() f64 {
	return f64(editor.height - status_bar_height) - editor.text_view_top()
}

// search_buffer returns the open tab or the loaded copy that shows a
// result's file: (tab, -1) or (-1, buffer).
fn (mut editor Editor) search_buffer(relative &string) (int, int) {
	path := os.join_path(editor.project_search.files.root, *relative)
	defer { drop_owned(path) }
	for index in 0 .. editor.tabs.len {
		if editor.tabs[index].document.path == path { return index, -1 }
	}
	if index := editor.search_buffer_index(&path) { return -1, index }
	// Don't preview a different file if the result path became a link.
	document := if editorapp.is_canonical_path(&path) {
		editorapp.open_document(path.clone()) or { editorapp.new_untitled() }
	} else {
		editorapp.new_untitled()
	}
	editor.project_search.buffers << SearchViewBuffer{ absolute_path: path.clone(), document: document }
	return -1, editor.project_search.buffers.len - 1
}

fn (mut editor Editor) search_line_count(relative &string) int {
	tab, buffer := editor.search_buffer(relative)
	return if tab >= 0 {
		editor.tabs[tab].document.line_count()
	} else {
		editor.project_search.buffers[buffer].document.line_count()
	}
}

fn (search &ProjectTextSearch) expansion_index(path &string, ordinal int) ?int {
	for i, extra in search.expansions {
		if extra.ordinal == ordinal && extra.path == *path { return i }
	}
	return none
}

fn (search &ProjectTextSearch) excerpt_range(first int, index int, last int) (int, int) {
	found := &search.matches[index]
	line := int(found.location.line) - 1
	mut start := line - search_view_context
	mut stop := line + found.line_breaks + search_view_context
	if i := search.expansion_index(&found.path, index - first) {
		start -= search.expansions[i].above
		stop += search.expansions[i].below
	}
	return imax(0, start), imin(last, stop)
}

// search_view_rows lays the matches out as Zed's multibuffer does: a header
// for each file, then its excerpts, which merge when their context lines
// touch, with a boundary row between two excerpts of one file.
fn (mut editor Editor) search_view_rows() []SearchViewRow {
	mut rows := []SearchViewRow{}
	matches := editor.project_search.matches.len
	mut first := 0
	for first < matches {
		mut end := first + 1
		for end < matches && editor.project_search.matches[end].path == editor.project_search.matches[first].path {
			end++
		}
		path := editor.project_search.matches[first].path.clone()
		defer { drop_owned(path) }
		last := editor.search_line_count(&path) - 1
		rows << SearchViewRow{ kind: .header, first: first, end: end }
		// A folded file shows its header alone.
		if path in editor.project_search.folded {
			first = end
			continue
		}
		mut index := first
		for index < end {
			head := index
			start, mut stop := editor.project_search.excerpt_range(first, index, last)
			index++
			for index < end {
				next, next_stop := editor.project_search.excerpt_range(first, index, last)
				if next > stop + 1 { break }
				stop = imax(stop, next_stop)
				index++
			}
			if rows.last().kind != .header {
				rows << SearchViewRow{ kind: .boundary, first: first, end: end, expand: search_expand_up | search_expand_down }
			}
			for row in start .. stop + 1 {
				mut expand := 0
				if row == start && start > 0 { expand |= search_expand_up }
				if row == stop && stop < last { expand |= search_expand_down }
				rows << SearchViewRow{ kind: .line, first: first, end: end, row: row, expand: expand,
					expand_match: if row == start { head } else { index - 1 } }
			}
		}
		first = end
	}
	return rows
}

fn (editor &Editor) search_view_layout() SearchBarLayout {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	top := editor.toolbar_top()
	input_left := left + search_view_input_left
	input_right := fmax(input_left + 128, right - 8 - search_mode_width - 8)
	modes_left := input_right + 8
	return SearchBarLayout{
		center: top + search_view_center
		right: right
		input: editorplatform.Rect{ x: input_left, y: top + search_view_input_top, width: input_right - input_left, height: search_query_height(editor.search_query_rows) }
		options_left: input_right - 1 - 4 - 2 * search_button_pitch - search_button_size
		modes_left: modes_left
		// Filters and Replace, then the match column's 4-point gap and margin.
		divider: modes_left + 2 * search_button_pitch - 4 + 8
	}
}

// The filter row, 8 points below the query's, adds 40 points to the
// search tab's toolbar.
const search_view_row_pitch = 40.0
// The filters' text starts this far into their inputs.
const search_view_filter_left = 9.0

fn (editor &Editor) search_view_extent() f64 {
	if !editor.search_view_active() { return 0 }
	filters := if editor.project_search.filters { search_view_row_pitch } else { 0.0 }
	return filters + editor.search_query_extra() + editor.search_view_replace_extent() + editor.search_view_error_extent()
}

// Zed's rows follow the query: its error, the replace row, the filters.
fn (editor &Editor) search_view_replace_extent() f64 {
	if !editor.project_search.replace { return 0 }
	return search_view_row_pitch + search_query_height(editor.search_replacement_rows) - 32
}

// search_view_row_offset is how far a row's center is below the query's:
// 1 the replace row, 2 the filters.
fn (editor &Editor) search_view_row_offset(row int) f64 {
	offset := search_view_row_pitch + editor.search_query_extra() + editor.search_view_error_extent()
	return if row == 2 { offset + editor.search_view_replace_extent() } else { offset }
}

// search_view_replace_input is the replacement's input, as wide as the
// query's.
fn (editor &Editor) search_view_replace_input() editorplatform.Rect {
	input := editor.search_view_layout().input
	return editorplatform.Rect{ ...input, y: input.y + editor.search_view_row_offset(1),
		height: search_query_height(editor.search_replacement_rows) }
}

// An invalid regex query adds Zed's error label under the query row, as
// in the buffer search bar.
fn (editor &Editor) search_view_error_extent() f64 {
	message := editor.project_search_error()
	defer { drop_owned(message) }
	return if message.len > 0 { search_error_height } else { 0.0 }
}

// search_view_filter_inputs are the include and exclude inputs, which
// split the query input's width with an 8-point gap.
fn (editor &Editor) search_view_filter_inputs() (editorplatform.Rect, editorplatform.Rect) {
	input := editor.search_view_layout().input
	width := (input.width - 8) / 2
	top := input.y + editor.search_view_row_offset(2)
	include := editorplatform.Rect{ x: input.x, y: top, width: width, height: 32 }
	exclude := editorplatform.Rect{ ...include, x: input.x + width + 8 }
	return include, exclude
}

// search_view_field_text is a field's text: the prompt's while it edits it.
fn (editor &Editor) search_view_field_text(field int) string {
	if editor.prompt == .project_search && editor.project_search.field == field { return editor.prompt_text.clone() }
	return match field {
		1 { editor.project_search.include.clone() }
		2 { editor.project_search.exclude.clone() }
		3 { editor.project_search.replacement.clone() }
		else { editor.project_search.query.clone() }
	}
}

// focus_search_view_field gives a field the keyboard, with the caret at its
// end, as Zed's Tab and Shift+Tab cycle them.
fn (mut editor Editor) focus_search_view_field(field int) {
	editor.project_search.field = field
	editor.project_search.results_focused = false
	editor.prompt = .project_search
	editor.prompt_text = match field {
		1 { editor.project_search.include.clone() }
		2 { editor.project_search.exclude.clone() }
		3 { editor.project_search.replacement.clone() }
		else { editor.project_search.query.clone() }
	}
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selection_end = 0
	editor.needs_redraw = true
}

// toggle_search_view_replace shows the replace row with the keyboard in
// the replacement, or hides it and returns the keyboard to the query.
fn (mut editor Editor) toggle_search_view_replace() {
	editor.project_search.replace = !editor.project_search.replace
	editor.focus_search_view_field(if editor.project_search.replace { 3 } else { 0 })
}

// draw_search_view_replace draws Zed's replace row: the replacement's input
// under the query's, with Replace Next and Replace All in the mode column.
fn (mut editor Editor) draw_search_view_replace(layout SearchBarLayout, valid_query bool) ! {
	theme := editor.theme
	center := layout.center + editor.search_view_row_offset(1)
	input := editor.search_view_replace_input()
	editor.window.stroke_rounded_rect(input, search_input_radius, theme.border)!
	text := editor.search_view_field_text(3)
	defer { drop_owned(text) }
	focused := editor.prompt == .project_search && !editor.project_search.results_focused && editor.project_search.field == 3
	if editor.search_replacement_rows > 1 {
		editor.draw_search_query_rows(&text, true, focused, theme.foreground, input, input.x + input.width - 5, false)!
	} else {
		editor.draw_search_field(&text, focused, 'Replace in project…', theme.foreground, input.x + search_query_text_left,
			center, editor.search_replacement_width(), false)!
	}
	// Replace All needs the complete set of results.
	enabled := valid_query && editor.project_search.matches.len > 0 && !editor.project_search_pending()
	editor.draw_search_button(.replace_next, layout.modes_left, center, false, enabled)!
	editor.draw_search_button(.replace_all, layout.modes_left + search_button_pitch, center, false, enabled && !editor.project_search.truncated())!
}

// Normal disk polling pauses while the search prompt is open. Refresh
// each target once before validating its matches, preserving dirty text.
fn (mut editor Editor) check_project_replace_file(tab int, buffer int) ! {
	// A preview or tab may predate a link replacing the file or its parent.
	path := if tab >= 0 {
		&editor.tabs[tab].document.path
	} else {
		&editor.project_search.buffers[buffer].absolute_path
	}
	if !editorapp.is_canonical_path(path) {
		return error(project_match_changed_message)
	}
	if tab >= 0 {
		if editor.tabs[tab].document.read_only { return error('The document is read-only.') }
		// Reloading can remove rows from the batch being validated.
		count := editor.project_search.matches.len
		if editor.check_tab_disk(tab) && editor.project_search.matches.len != count {
			return error(project_match_changed_message)
		}
	} else {
		// Refresh can replace the preview with a fresh disk copy. Honor
		// the same path-specific mode that reopening the file restores.
		closed := editor.closed_tab_for_path(path) or { -1 }
		if editor.project_search.buffers[buffer].document.read_only
			|| (closed >= 0 && editor.closed_tabs[closed].read_only) {
			return error('The document is read-only.')
		}
		if !editor.project_search.buffers[buffer].document.has_saved_file() {
			return error(project_match_changed_message)
		}
		if fresh := editor.project_search.buffers[buffer].document.check_preview_disk() {
			editor.project_search.buffers[buffer] = SearchViewBuffer{
				absolute_path: path.clone()
				document: fresh
			}
			editor.needs_redraw = true
		}
	}
	status := if tab >= 0 {
		editor.tabs[tab].document.disk_status()
	} else {
		editor.project_search.buffers[buffer].document.disk_status()
	}
	if status != .current { return error(disk_status_message(status)) }
}

// Replace Next shifts the remaining ranges after editing. Refresh their
// starting positions before the first edit creates replacement history.
fn (mut editor Editor) refresh_replace_next_ranges(selected int, tab int, buffer int) bool {
	path := editor.project_search.matches[selected].path.clone()
	defer { drop_owned(path) }
	mut first := selected
	mut end := selected + 1
	for first > 0 && editor.project_search.matches[first - 1].path == path { first-- }
	for end < editor.project_search.matches.len && editor.project_search.matches[end].path == path { end++ }
	for i in first .. end {
		if editor.project_search.matches[i].replacement != none { return true }
	}
	document := if tab >= 0 {
		&editor.tabs[tab].document
	} else {
		&editor.project_search.buffers[buffer].document
	}
	count := end - first
	mut current := []editorapp.ProjectTextMatch{}
	defer { drop_owned(current) }
	document.search_project_buffer(&path, &editor.project_search.searched, count + 1, mut current,
		editor.project_search_options)
	// A different count or ordinal requires a normal refresh. Never
	// silently redirect the command to another occurrence.
	expected := if path == editor.project_search.overflow_path { count + 1 } else { count }
	if current.len != expected || current[selected - first].range != editor.project_search.matches[selected].range {
		return false
	}
	for i in first .. end {
		if current[i - first] != editor.project_search.matches[i] {
			editor.project_search.matches[i] = current[i - first].clone()
		}
	}
	return true
}

// replace_project_matches replaces the selected match and selects the
// next, or every match, as Zed's Replace Next and Replace All do. Files
// with a tab change there; the others change in the search tab, which
// holds them unsaved until it saves them.
fn (mut editor Editor) replace_project_matches(all bool) {
	search_id := editor.tabs[editor.active_tab].navigation_id
	count := editor.project_search.matches.len
	if count == 0 || editor.project_search.searched.len == 0 { return }
	if editor.project_search_pending() { return }
	// An invalid regex leaves the last successful search visible.
	query_error := editor.project_search_error()
	defer { drop_owned(query_error) }
	if query_error.len > 0 { return }
	// Replace All may run before the next idle event revisits edited tabs.
	if all {
		for id in editor.project_search.edited_tabs {
			index := editor.navigation_tab_index(id) or { continue }
			if editor.search_matches_changed(index) {
				editor.report(project_match_changed_message)
				return
			}
		}
	}
	if all && editor.project_search.truncated() {
		editor.report('More than ${project_search_limit} matches. Narrow the search to replace all.')
		return
	}
	query := editor.project_search.searched.clone()
	replacement := editor.project_search.replacement.clone()
	defer {
		drop_owned(query)
		drop_owned(replacement)
	}
	if !all { editor.project_search.confirm_default_match() }
	first := if all { 0 } else { editor.project_search.selected }
	end := if all { count } else { first + 1 }
	// Validate the entire batch before the first edit. Another tab may
	// have changed a later file since these results were collected.
	mut tab := -1
	mut buffer := -1
	for item in first .. end {
		if item == first || editor.project_search.matches[item].path != editor.project_search.matches[item - 1].path {
			path := editor.project_search.matches[item].path.clone()
			tab, buffer = editor.search_buffer(&path)
			drop_owned(path)
			editor.check_project_replace_file(tab, buffer) or {
				editor.report(err.msg())
				return
			}
			// A preview may first load after the scan. New matches can
			// exceed the limit while all recorded ranges still match.
			if all && buffer >= 0 && editor.document_matches_changed(&editor.project_search.buffers[buffer].document,
				count_only: true) {
				editor.refresh_stale_search_file(editor.project_search.buffers[buffer].absolute_path.clone())
				editor.report(project_match_refresh_message)
				return
			}
		}
		result := &editor.project_search.matches[item]
		current := if tab >= 0 {
			editor.tabs[tab].document.project_match_is_current(result, &query, editor.project_search_options)
		} else {
			editor.project_search.buffers[buffer].document.project_match_is_current(result, &query, editor.project_search_options)
		}
		if !current || (!all && !editor.refresh_replace_next_ranges(item, tab, buffer)) {
			editor.queue_stale_search_match(&result.path)
			return
		}
	}
	mut index := first
	for index < end {
		// The matches of one file, in order, replace as one edit.
		path := editor.project_search.matches[index].path.clone()
		mut last := index + 1
		for last < end && editor.project_search.matches[last].path == path { last++ }
		mut ranges := []editorapp.SelectionRange{}
		for item in index .. last { ranges << editor.project_search.matches[item].range }
		tab, buffer = editor.search_buffer(&path)
		// A regex replacement expands each match's groups.
		mut texts := []string{}
		options := editor.project_search_options
		for item in 0 .. ranges.len {
			texts << if tab >= 0 {
				editor.tabs[tab].document.replacement_for(ranges[item], &query, &replacement, options)
			} else {
				editor.project_search.buffers[buffer].document.replacement_for(ranges[item], &query, &replacement, options)
			}
		}
		if tab >= 0 {
			before := editor.tabs[tab].document.revision()
			editor.tabs[tab].document.replace_project_ranges(&ranges, &texts, search_id) or {
				editor.report(err.msg())
				return
			}
			// A later replacement can still be discarded. Only a successful
			// save advances the checkpoint for the same search and file.
			same_origin := editor.tabs[tab].saved_search.tab_id == search_id
				&& editor.tabs[tab].saved_search.path == editor.tabs[tab].document.path
			if !same_origin && editor.tabs[tab].document.revision() != before {
				editor.tabs[tab].saved_search = editor.saved_search_origin(&editor.tabs[tab].document)
			}
		} else {
			editor.project_search.buffers[buffer].document.replace_project_ranges(&ranges, &texts, search_id) or {
				editor.report(err.msg())
				return
			}
		}
		editor.shift_project_matches(index, &texts, tab, buffer)
		drop_owned(ranges)
		drop_owned(texts)
		drop_owned(path)
		index = last
	}
	if !all { editor.select_search_view_match(1) }
	editor.needs_redraw = true
}

// Results are ordered by file and offset. Track replacements by result
// index because adjacent deletions can leave several matches at one offset.
fn (mut editor Editor) shift_project_matches(first int, texts &[]string, tab int, buffer int) {
	mut shift := 0
	for index in first .. editor.project_search.matches.len {
		if editor.project_search.matches[index].path != editor.project_search.matches[first].path { break }
		found := editor.project_search.matches[index].range
		start := found.start + shift
		if index - first < texts.len {
			shift += texts[index - first].len - (found.end - found.start)
		}
		end := found.end + shift
		position := if tab >= 0 {
			editor.tabs[tab].document.position(start)
		} else {
			editor.project_search.buffers[buffer].document.position(start)
		}
		mut replacement := ?string(none)
		mut line_breaks := editor.project_search.matches[index].line_breaks
		if index - first < texts.len {
			replacement = texts[index - first].clone()
			line_breaks = texts[index - first].count('\n')
		} else if previous := editor.project_search.matches[index].replacement {
			replacement = previous.clone()
		}
		editor.project_search.matches[index] = editorapp.ProjectTextMatch{
			ordinal: editor.project_search.matches[index].ordinal
			replacement: replacement
			line_breaks: line_breaks
			path: editor.project_search.matches[index].path.clone()
			excerpt: editor.project_search.matches[index].excerpt.clone()
			excerpt_clipped: editor.project_search.matches[index].excerpt_clipped
			line_hash: editor.project_search.matches[index].line_hash
			trimmed_hash: editor.project_search.matches[index].trimmed_hash
			case_context: editor.project_search.matches[index].case_context
			spacing: editor.project_search.matches[index].spacing
			indent: editor.project_search.matches[index].indent
			range: editorapp.SelectionRange{ start: start, end: end }
			location: editorapp.FileLocation{ line: u32(position.row + 1), column: u32(position.column + 1) }
		}
	}
}

// toggle_search_view_filters shows or hides the filter row and searches
// again with or without it, as Zed's Toggle Filters does.
fn (mut editor Editor) toggle_search_view_filters() {
	editor.project_search.filters = !editor.project_search.filters
	if !editor.project_search.filters && editor.project_search.field != 0 { editor.focus_search_view_field(0) }
	editor.restart_project_search(false)
	editor.needs_redraw = true
}

fn (mut editor Editor) draw_search_view() ! {
	editor.draw_search_view_bar()!
	if editor.project_search.matches.len == 0 {
		editor.draw_search_view_empty()!
	} else {
		editor.draw_search_view_results()!
	}
}

fn (mut editor Editor) draw_search_view_bar() ! {
	layout := editor.search_view_layout()
	theme := editor.theme
	left := f64(editor.editor_left())
	top := editor.toolbar_top()
	center := layout.center
	editor.window.fill_rect(editorplatform.Rect{ x: left, y: top, width: layout.right - left,
		height: toolbar_height - 1 + editor.search_view_extent() }, theme.background)!
	// Collapse All, or Expand All while a file is folded.
	collapse_icon := if editor.project_search.has_folds() { editorplatform.UiIcon.chevron_up_down } else { .chevron_down_up }
	editor.draw_search_button(collapse_icon, left + 10, center, false, true)!
	query_error := editor.project_search_error()
	defer { drop_owned(query_error) }
	editor.window.stroke_rounded_rect(layout.input, search_input_radius, if query_error.len > 0 { theme.error_color } else { theme.border })!
	if query_error.len > 0 {
		// Zed's label starts 8 points into the bar's 8-point padding.
		editor.window.draw_ui_text(&query_error, left + 16, layout.input.y + layout.input.height + search_error_text_top,
			search_count_size, theme.error_color)!
	}
	options := editor.project_search_options
	toggled := [!options.ignore_case, options.whole_word, options.regex]
	for index, icon in [editorplatform.UiIcon.case_sensitive, .whole_word, .regex] {
		editor.draw_search_button(icon, layout.options_left + index * search_button_pitch, center, toggled[index], true)!
	}
	query := editor.search_view_field_text(0)
	defer { drop_owned(query) }
	focused := editor.prompt == .project_search && !editor.project_search.results_focused && editor.project_search.field == 0
	// The query turns red once a search finds nothing.
	no_matches := editor.project_search.searched.len > 0 && !editor.project_search_pending()
		&& editor.project_search.matches.len == 0
	query_color := if no_matches { theme.error_color } else { theme.foreground }
	if editor.search_query_rows > 1 {
		editor.draw_search_query_rows(&query, false, focused, query_color, layout.input, layout.options_left, options.regex)!
	} else {
		editor.draw_search_field(&query, focused, 'Search all files…', query_color,
			layout.input.x + search_query_text_left, center, layout.options_left - layout.input.x - search_query_text_left, options.regex)!
	}
	editor.draw_search_button(.filter, layout.modes_left, center, editor.project_search.filters, true)!
	if editor.project_search.filters { editor.draw_search_view_filters(layout)! }
	editor.draw_search_button(.replace, layout.modes_left + search_button_pitch, center, editor.project_search.replace, true)!
	if editor.project_search.replace { editor.draw_search_view_replace(layout, query_error.len == 0)! }
	divider := layout.divider
	editor.window.fill_rect(editorplatform.Rect{ x: divider, y: center - 10, width: 1, height: 20 }, theme.border_variant)!
	count := editor.project_search.matches.len
	navigation := count > 0
	editor.draw_search_button(.chevron_left, divider + 7, center, false, navigation)!
	editor.draw_search_button(.chevron_right, divider + 7 + search_button_size, center, false, navigation)!
	label := if navigation {
		limit := if editor.project_search.truncated() { '+' } else { '' }
		'${editor.project_search.selected + 1}/${count}${limit}'
	} else {
		'0/0'.to_owned()
	}
	defer { drop_owned(label) }
	// Zed draws the count in the disabled color while a match is active.
	editor.window.draw_ui_text(&label, divider + 7 + 2 * search_button_size + 8, center - search_count_top,
		search_count_size, if navigation { theme.text_placeholder } else { theme.foreground })!
}

fn (mut editor Editor) draw_search_view_results() ! {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	body_top := editor.text_view_top()
	body := editorplatform.Rect{ x: left, y: body_top, width: right - left, height: editor.search_view_body_height() }
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	gutter := editor.search_gutter(&rows)
	mut total := 0.0
	for row in rows { total += editor.search_row_height(row) }
	editor.project_search.scroll = fmax(0, fmin(editor.project_search.scroll, total - editor.line_height))
	editor.window.push_clip(body)!
	mut y := body_top - editor.project_search.scroll
	sticky, sticky_y, _ := editor.sticky_search_header(&rows)
	for row in rows {
		height := editor.search_row_height(row)
		if y + height > body_top && y < body.y + body.height {
			match row.kind {
				.header {}
				.boundary {
					divider := left + search_expand_icon_left + 1.2 * editor.font_size + 4
					editor.window.fill_rect(editorplatform.Rect{ x: divider, y: y + math.floor(editor.line_height / 2), width: fmax(0, right - divider), height: 1 },
						editor.theme.border_variant)!
				}
				.line { editor.draw_search_view_line(row, y, gutter)! }
			}
			if row.expand != 0 { editor.draw_search_expand_icon(row.expand, y)! }
		}
		y += height
	}
	y = body_top - editor.project_search.scroll
	for index, row in rows {
		height := editor.search_row_height(row)
		if row.kind == .header && index != sticky && y + height > body_top && y < body.y + body.height {
			editor.draw_search_view_header(row, y, false)!
		}
		y += height
	}
	if sticky >= 0 { editor.draw_search_view_header(rows[sticky], sticky_y, true)! }
	editor.window.pop_clip()!
}

// Drawing and hit testing share the pinned header, its visible top as the
// next header pushes it away, and its original scroll offset.
fn (editor &Editor) sticky_search_header(rows &[]SearchViewRow) (int, f64, f64) {
	top := editor.text_view_top()
	mut sticky := -1
	mut offset := 0.0
	mut y := 0.0
	for index, row in rows {
		height := editor.search_row_height(row)
		if row.kind == .header {
			if y > editor.project_search.scroll {
				return sticky, top + fmin(0, y - editor.project_search.scroll - height), offset
			}
			sticky = if editor.project_search.matches[row.first].path in editor.project_search.folded { -1 } else { index }
			offset = y
		}
		y += height
	}
	return sticky, top, offset
}

fn (editor &Editor) search_header_box(y f64) editorplatform.Rect {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	return editorplatform.Rect{
		x: left + search_header_padding
		y: y + search_header_padding
		width: right - search_header_right - search_header_padding - (left + search_header_padding)
		height: 2 * editor.line_height - 2 * search_header_padding
	}
}

// search_open_button is Open File's outline, at the right of the header
// of the file with the selected match.
fn (mut editor Editor) search_open_button(box editorplatform.Rect) !editorplatform.Rect {
	label := 'Open File'
	width := 2 * search_open_padding + layout_width(editor.window.measure_ui_text(&label, search_open_label_size)!.width)
		+ 7.5 + 2 * search_open_label_size
	right := box.x + box.width - search_open_button_right
	return editorplatform.Rect{ x: right - width, y: box.y + (box.height - search_open_button_height) / 2,
		width: width, height: search_open_button_height }
}

fn (mut editor Editor) draw_search_view_header(row SearchViewRow, y f64, sticky bool) ! {
	theme := editor.theme
	box := editor.search_header_box(y)
	editor.window.draw_header_surface(box, search_header_radius, theme.panel, theme.border, sticky)!
	center := box.y + box.height / 2
	folded := editor.project_search.matches[row.first].path in editor.project_search.folded
	editor.window.draw_ui_icon(if folded { editorplatform.UiIcon.chevron_right } else { .chevron_down },
		box.x + search_header_chevron_left, center - 8, 16, theme.foreground)!
	result := &editor.project_search.matches[row.first]
	name := os.file_name(result.path)
	directory := if result.path.len > name.len { result.path[..result.path.len - name.len] } else { '' }
	defer {
		drop_owned(name)
		drop_owned(directory)
	}
	size := search_header_label_size
	text_top := center - editor.line_height / 2 + editor.text_baseline_padding(editor.window.scale())
	mut x := box.x + search_header_name_left
	editor.window.draw_text(&name, x, text_top, size, theme.foreground)!
	x += layout_width(editor.window.measure_text(&name, size)!.width) + search_header_path_gap
	if directory.len > 0 {
		editor.window.draw_text(&directory, x, text_top, size, theme.muted)!
		x += layout_width(editor.window.measure_text(&directory, size)!.width)
	}
	selected := editor.project_search.selected
	if selected < row.first || selected >= row.end { return }
	// The selected file's header shows the breadcrumbs at the selected match,
	// after a divider, and Open File.
	divider_color := mix_color(theme.border, theme.panel, 0.6)
	x += search_header_divider_gap
	editor.draw_search_header_symbols(x, text_top, divider_color, center)!
	button := editor.search_open_button(box)!
	editor.window.stroke_rounded_rect(button, 4, divider_color)!
	label := 'Open File'
	key_size := search_open_label_size
	editor.window.draw_ui_text(&label, button.x + search_open_padding + 0.25, button.y + search_open_label_top, key_size, theme.foreground)!
	keys_x := button.x + search_open_padding + layout_width(editor.window.measure_ui_text(&label, key_size)!.width)
		+ search_open_key_gap
	keys_y := button.y + (button.height - key_size) / 2
	editor.window.draw_ui_icon(.option, keys_x, keys_y, key_size, theme.muted)!
	editor.window.draw_ui_icon(.return_key, keys_x + search_open_key_pitch, keys_y, key_size, theme.muted)!
}

fn mix_color(color editorplatform.Color, base editorplatform.Color, alpha f64) editorplatform.Color {
	return editorplatform.Color{
		r: base.r + (color.r - base.r) * alpha
		g: base.g + (color.g - base.g) * alpha
		b: base.b + (color.b - base.b) * alpha
		a: 1
	}
}

// draw_search_header_symbols draws the outline items around the selected
// match, as the header's breadcrumbs.
fn (mut editor Editor) draw_search_header_symbols(divider_x f64, top f64, divider_color editorplatform.Color, center f64) ! {
	result := editor.project_search.matches[editor.project_search.selected].clone()
	defer { drop_owned(result) }
	tab, buffer := editor.search_buffer(&result.path)
	symbols := if tab >= 0 {
		editor.tabs[tab].highlights.prepare(&editor.tabs[tab].document, int(result.location.line))
		editor.tabs[tab].highlights.symbols_containing(&editor.tabs[tab].document, result.range.start)
	} else {
		editor.project_search.buffers[buffer].highlights.prepare(&editor.project_search.buffers[buffer].document,
			int(result.location.line))
		editor.project_search.buffers[buffer].highlights.symbols_containing(&editor.project_search.buffers[buffer].document,
			result.range.start)
	}
	defer { drop_owned(symbols) }
	if symbols.len == 0 { return }
	editor.window.fill_rect(editorplatform.Rect{ x: divider_x, y: center - 12, width: 1, height: 24 }, divider_color)!
	mut left := divider_x + 1 + search_header_symbols_gap
	size := search_header_label_size
	separator_width := layout_width(editor.window.measure_ui_text(&breadcrumb_separator, size)!.width)
	for index, symbol in symbols {
		if index > 0 {
			left += breadcrumb_gap
			editor.window.draw_ui_text(&breadcrumb_separator, left, top, size, editor.theme.text_placeholder)!
			left += separator_width + breadcrumb_gap
		}
		colors := symbol.highlights.map(editorplatform.TextColor{
			start:  it.start
			end:    it.end
			rgb:    if it.kind == .plain { color_rgb(editor.theme.buffer_foreground) } else { editor.theme.syntax_color(it.kind) }
			bold:   it.kind == .strong
			italic: it.kind == .link_text
		})
		editor.window.draw_colored_text(&symbol.text, left, top, size, editor.theme.muted, &colors)!
		drop_owned(colors)
		left += layout_width(editor.window.measure_text(&symbol.text, size)!.width)
	}
}

// SearchLine is what a result row draws from its file.
struct SearchLine implements Owned {
mut:
	text       string
	spans      []editorapp.SyntaxSpan
	line_start int
	guides     int
	runnable   bool
	// The guide of the block around the selected match, if it is in this file.
	active     ?ActiveIndent
}

fn search_line_from(document &editorapp.Document, mut highlights editorapp.SyntaxHighlights, row int, selected_row int) SearchLine {
	highlights.prepare(document, row + 1)
	start := document.line_start(row)
	return SearchLine{
		text: document.line(row)
		spans: highlights.visible_spans(row, 0, document.line_end(row) - start)
		line_start: start
		guides: document_indent_guides(document, row)
		runnable: document_runnable_row(document, highlights, row)
		active: if selected_row >= 0 { document_active_indent(document, selected_row) } else { none }
	}
}

fn (mut editor Editor) search_line(row SearchViewRow) SearchLine {
	path := editor.project_search.matches[row.first].path.clone()
	defer { drop_owned(path) }
	selected := editor.project_search.selected
	selected_row := if selected >= row.first && selected < row.end {
		int(editor.project_search.matches[selected].location.line) - 1
	} else {
		-1
	}
	tab, buffer := editor.search_buffer(&path)
	if tab >= 0 {
		return search_line_from(&editor.tabs[tab].document, mut editor.tabs[tab].highlights, row.row, selected_row)
	}
	return search_line_from(&editor.project_search.buffers[buffer].document, mut editor.project_search.buffers[buffer].highlights,
		row.row, selected_row)
}

// SearchGutter is the multibuffer's gutter: four zero widths before the
// line numbers, which have room for four digits or the widest number, and
// three after them.
struct SearchGutter implements Copy {
	numbers_right f64
	text_left     f64
}

fn (editor &Editor) search_gutter(rows &[]SearchViewRow) SearchGutter {
	mut widest := 0
	for row in *rows {
		if row.kind == .line { widest = imax(widest, row.row + 1) }
	}
	digits := imax(gutter_min_line_number_digits, widest.str().len)
	numbers_right := f64(editor.editor_left()) + 4 * editor.digits.width + f64(digits) * editor.digits.advance
	return SearchGutter{
		numbers_right: numbers_right
		text_left: numbers_right + 3 * editor.digits.width + editor.digits.descent
	}
}

fn (mut editor Editor) draw_search_view_line(row SearchViewRow, y f64, gutter SearchGutter) ! {
	theme := editor.theme
	line := editor.search_line(row)
	text := line.text.clone()
	defer {
		drop_owned(text)
		drop_owned(line)
	}
	text_left := gutter.text_left
	line_start := line.line_start
	line_end := line_start + text.len
	scale := editor.window.scale()
	// Indent guides, with the active block's in the active color.
	advance := editor.digits.advance
	tab_size := imax(1, editor.search_tab_size(row))
	for guide in 0 .. line.guides {
		x := text_left + f64(guide * tab_size) * advance
		snapped := if scale > 0 { math.round(x * scale) / scale } else { x }
		mut is_active := false
		if active := line.active {
			is_active = guide == active.depth && row.row > active.first && row.row <= active.last
		}
		editor.window.fill_rect(editorplatform.Rect{ x: snapped, y: y, width: 1, height: editor.line_height },
			if is_active { theme.project_guide_active } else { theme.project_guide })!
	}
	mut backgrounds := []HighlightBackground{}
	defer { drop_owned(backgrounds) }
	for index in row.first .. row.end {
		found := editor.project_search.matches[index].range
		if found.end <= line_start || found.start >= line_end { continue }
		start := imax(found.start, line_start) - line_start
		end := imin(found.end, line_end) - line_start
		active := index == editor.project_search.selected
		color := if active { theme.active_match } else { theme.matched }
		a := editor.window.caret_x(&text, editor.font_size, start)!
		b := editor.window.caret_x(&text, editor.font_size, end)!
		editor.window.fill_rect(editorplatform.Rect{ x: text_left + a, y: y, width: b - a, height: editor.line_height }, color)!
		backgrounds << HighlightBackground{ start: start, end: end, color: color }
		if active {
			// The results select the active match. Zed halves the selection's
			// opacity while the query has the keyboard.
			mut selection := theme.text_selection
			if !editor.project_search.results_focused || !editor.focused || editor.prompt != .project_search {
				selection = editorplatform.Color{ ...selection, a: selection.a * 0.5 }
			}
			starts := [text_left + a]
			ends := [text_left + b]
			editor.window.fill_selection(y, editor.line_height, 0.15 * editor.line_height, &starts, &ends, selection)!
			backgrounds << HighlightBackground{ start: start, end: end, color: selection }
		}
	}
	// Zed marks the other occurrences of the selected match's text in the
	// visible rows, ignoring case.
	occurrence := editor.search_selected_text()
	defer { drop_owned(occurrence) }
	if occurrence.trim_space().len > 0 {
		lower_text := text.to_lower()
		lower_occurrence := occurrence.to_lower()
		defer {
			drop_owned(lower_text)
			drop_owned(lower_occurrence)
		}
		selected_range := editor.project_search.matches[editor.project_search.selected].range
		mut from := 0
		for from < lower_text.len {
			found := lower_text.index_after(lower_occurrence, from) or { break }
			start := line_start + found
			if start != selected_range.start && lower_text.len == text.len {
				a := editor.window.caret_x(&text, editor.font_size, found)!
				b := editor.window.caret_x(&text, editor.font_size, found + lower_occurrence.len)!
				editor.window.fill_rect(editorplatform.Rect{ x: text_left + a, y: y, width: b - a, height: editor.line_height },
					theme.occurrence)!
				backgrounds << HighlightBackground{ start: found, end: found + lower_occurrence.len, color: theme.occurrence }
			}
			from = found + imax(1, lower_occurrence.len)
		}
	}
	colors := line.spans.map(editorplatform.TextColor{
		start:  it.start
		end:    imin(text.len, it.end)
		rgb:    theme.syntax_color(it.kind)
		bold:   it.kind == .strong
		italic: it.kind == .link_text
	})
	defer { drop_owned(colors) }
	baseline := y + editor.text_baseline_padding(scale)
	if backgrounds.len > 0 {
		adjusted := contrast_spans(text.len, &colors, color_rgb(theme.buffer_foreground), &backgrounds, theme.background)
		defer { drop_owned(adjusted) }
		editor.window.draw_colored_text(&text, text_left, baseline, editor.font_size, theme.buffer_foreground, &adjusted)!
	} else {
		editor.window.draw_colored_text(&text, text_left, baseline, editor.font_size, theme.buffer_foreground, &colors)!
	}
	// With the keyboard, the results show the caret at the selection's end.
	if editor.project_search.results_focused && editor.prompt == .project_search && editor.focused
		&& editor.caret_visible {
		selected := editor.project_search.selected
		if selected >= row.first && selected < row.end {
			end := editor.project_search.matches[selected].range.end
			if end >= line_start && end <= line_end {
				x := editor.window.caret_x(&text, editor.font_size, end - line_start)!
				editor.window.fill_rect(editorplatform.Rect{ x: text_left + x, y: y, width: 2, height: editor.line_height },
					theme.accent)!
			}
		}
	}
	number := (row.row + 1).str()
	defer { drop_owned(number) }
	active_row := editor.search_row_selected(row)
	width := editor.window.measure_text(&number, editor.font_size)!.width
	editor.window.draw_text(&number, gutter.numbers_right - width, baseline, editor.font_size,
		if active_row { theme.active_line_number } else { theme.line_number })!
	left := f64(editor.editor_left())
	if line.runnable {
		size := runnable_icon_rems * editor.gutter_rem()
		button := math.round(size + 2 * runnable_icon_padding)
		top := (editor.line_height - button) / 2 + runnable_icon_padding
		editor.window.draw_ui_icon(.play_outlined, left + runnable_icon_left, y + top, size, theme.muted)!
	}
}

fn (mut editor Editor) draw_search_expand_icon(expand int, y f64) ! {
	icon := match expand {
		search_expand_up { editorplatform.UiIcon.expand_up }
		search_expand_down { editorplatform.UiIcon.expand_down }
		else { editorplatform.UiIcon.expand_vertical }
	}
	size := 1.2 * editor.font_size
	// Zed places the button a point below the row's top.
	editor.window.draw_ui_icon(icon, editor.editor_left() + search_expand_icon_left, y + (editor.line_height - size) / 2 + 0.5,
		size, editor.theme.line_number)!
}

fn (mut editor Editor) search_tab_size(row SearchViewRow) int {
	path := editor.project_search.matches[row.first].path.clone()
	defer { drop_owned(path) }
	tab, buffer := editor.search_buffer(&path)
	return if tab >= 0 {
		editor.tabs[tab].document.indent_width()
	} else {
		editor.project_search.buffers[buffer].document.indent_width()
	}
}

// press_search_view handles a click in the search tab's toolbar or
// results. Elsewhere it leaves the tab without a prompt so the click works
// as usual, and returns false.
fn (mut editor Editor) press_search_view(event &editorplatform.Event) !bool {
	x := event.x
	y := event.y
	inside := x >= editor.editor_left() && x < editor.editor_right() && y >= editor.toolbar_top()
		&& y < editor.height - status_bar_height
	if !inside || editor.prompt !in [.none, .project_search] {
		editor.park_search_view_focus()
		return false
	}
	if event.button != 1 { return true }
	editor.project.focused = false
	if editor.prompt == .none { editor.sync_search_view_focus() }
	if y < editor.text_view_top() {
		editor.press_search_view_bar(event)!
		return true
	}
	if editor.press_search_landing(x, y)! { return true }
	editor.press_search_view_results(x, y, event.click_count == 2)!
	return true
}

fn (mut editor Editor) press_search_view_bar(event &editorplatform.Event) ! {
	x := event.x
	y := event.y
	layout := editor.search_view_layout()
	center := layout.center
	for index in 0 .. 3 {
		if in_search_button(x, y, layout.options_left + index * search_button_pitch, center) {
			editor.toggle_project_search_option([u64(`c`), `w`, `x`][index])
			return
		}
	}
	if in_search_button(x, y, layout.divider + 7, center) {
		editor.select_search_view_match(-1)
		return
	}
	if in_search_button(x, y, layout.divider + 7 + search_button_size, center) {
		editor.select_search_view_match(1)
		return
	}
	if in_search_button(x, y, f64(editor.editor_left()) + 10, center) {
		editor.toggle_all_search_results()
		return
	}
	if in_search_button(x, y, layout.modes_left, center) {
		editor.toggle_search_view_filters()
		return
	}
	if in_search_button(x, y, layout.modes_left + search_button_pitch, center) {
		editor.toggle_search_view_replace()
		return
	}
	if editor.project_search.replace {
		replace_center := center + editor.search_view_row_offset(1)
		input := editor.search_view_replace_input()
		if contains_point(input, x, y) {
			editor.press_search_input(true, input, event)!
			return
		}
		for index in 0 .. 2 {
			if in_search_button(x, y, layout.modes_left + index * search_button_pitch, replace_center) {
				editor.replace_project_matches(index == 1)
				return
			}
		}
	}
	if editor.project_search.filters {
		filter_center := center + editor.search_view_row_offset(2)
		include, exclude := editor.search_view_filter_inputs()
		for index, input in [include, exclude] {
			if contains_point(input, x, y) {
				editor.focus_search_view_field(index + 1)
				field := editorplatform.Rect{ ...input, x: input.x + search_view_filter_left - 2 }
				editor.press_prompt_input(field, search_query_size, x)!
				return
			}
		}
		if in_search_button(x, y, layout.modes_left, filter_center) {
			editor.project_search.open_only = !editor.project_search.open_only
			editor.restart_project_search(false)
			editor.needs_redraw = true
			return
		}
		if in_search_button(x, y, layout.modes_left + search_button_pitch, filter_center) {
			editor.project_search_options = editorapp.SearchOptions{
				...editor.project_search_options
				include_ignored: !editor.project_search_options.include_ignored
			}
			editor.restart_project_search(false)
			editor.needs_redraw = true
			return
		}
	}
	if contains_point(layout.input, x, y) {
		editor.press_search_input(false, layout.input, event)!
	}
}

// Measure the distance to each highlighted span, including zero-width
// replacements. Tabs and Unicode text can make columns unevenly spaced.
fn (mut editor Editor) select_search_line_match(row SearchViewRow, x f64) !bool {
	line := editor.search_line(row)
	defer { drop_owned(line) }
	mut nearest := -1
	mut distance := 0.0
	for index in row.first .. row.end {
		found := &editor.project_search.matches[index]
		first := int(found.location.line) - 1
		if row.row < first || row.row > first + found.line_breaks { continue }
		start := if row.row == first { found.range.start - line.line_start } else { 0 }
		end := if row.row == first + found.line_breaks { found.range.end - line.line_start } else { line.text.len }
		if start < 0 || end < start || end > line.text.len { continue }
		a := editor.window.caret_x(&line.text, editor.font_size, start)!
		b := editor.window.caret_x(&line.text, editor.font_size, end)!
		gap := fmax(0, fmax(fmin(a, b) - x, x - fmax(a, b)))
		if nearest < 0 || gap < distance {
			nearest = index
			distance = gap
			if gap == 0 { break }
		}
	}
	if nearest < 0 { return false }
	editor.project_search.selected = nearest
	editor.project_search.chosen = true
	return true
}

fn (mut editor Editor) press_search_header(row SearchViewRow, box editorplatform.Rect, x f64, y f64, offset f64) ! {
	selected := editor.project_search.selected
	if selected >= row.first && selected < row.end {
		button := editor.search_open_button(box)!
		if contains_point(button, x, y) {
			editor.open_project_match()
			return
		}
	}
	// Once folded, the header no longer sticks. Keep it in view.
	editor.project_search.scroll = fmin(editor.project_search.scroll, offset)
	editor.toggle_search_file_fold(editor.project_search.matches[row.first].path.clone())
}

fn (mut search ProjectTextSearch) expand_excerpt(row SearchViewRow) {
	path := &search.matches[row.first].path
	ordinal := row.expand_match - row.first
	index := search.expansion_index(path, ordinal) or {
		search.expansions << SearchExpansion{ path: path.clone(), ordinal: ordinal }
		search.expansions.len - 1
	}
	if row.expand & search_expand_up != 0 { search.expansions[index].above += search_view_context }
	if row.expand & search_expand_down != 0 { search.expansions[index].below += search_view_context }
}

fn (mut editor Editor) press_search_view_results(x f64, y f64, double_click bool) ! {
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	body_top := editor.text_view_top()
	sticky, sticky_y, offset := editor.sticky_search_header(&rows)
	if sticky >= 0 {
		box := editor.search_header_box(sticky_y)
		if contains_point(box, x, y) {
			editor.press_search_header(rows[sticky], box, x, y, offset)!
			return
		}
	}
	mut top := body_top - editor.project_search.scroll
	for index, row in rows {
		height := editor.search_row_height(row)
		if y >= top && y < top + height {
			left := editor.editor_left() + search_expand_icon_left
			if row.expand != 0 && x >= left && x < left + 1.2 * editor.font_size {
				if row.kind == .boundary {
					// A boundary always separates two line rows in the same file.
					editor.project_search.expand_excerpt(rows[index - 1])
					editor.project_search.expand_excerpt(rows[index + 1])
				} else {
					editor.project_search.expand_excerpt(row)
				}
				editor.needs_redraw = true
				return
			}
			match row.kind {
				.header {
					box := editor.search_header_box(top)
					if index != sticky && contains_point(box, x, y) {
						editor.press_search_header(row, box, x, y, editor.project_search.scroll)!
					}
				}
				.line {
					editor.project_search.results_focused = true
					editor.record_project_search_history(false)
					selected := editor.select_search_line_match(row, x - editor.search_gutter(&rows).text_left)!
					if selected && double_click { editor.open_project_match() }
				}
				.boundary {}
			}
			editor.needs_redraw = true
			return
		}
		top += height
	}
}

fn (mut editor Editor) scroll_search_view(wheel_y f64) {
	editor.project_search.scroll = fmax(0, editor.project_search.scroll + wheel_y * editor.line_height)
	editor.needs_redraw = true
}

// search_view_title is the tab's label: the query, cut at Zed's 24
// characters, or Project Search.
fn (editor &Editor) search_view_title() string {
	// Zed names the tab for the query of its results.
	query := editor.project_search.searched.replace('\n', '')
	if query.len == 0 { return 'Project Search'.to_owned() }
	runes := query.runes()
	if runes.len <= 24 { return query }
	return runes[..23].string() + '…'
}

// search_view_position_label is the status bar's position: the selected
// match's, with its length, as Zed's results editor selects it.
fn (editor &Editor) search_view_position_label() string {
	selected := editor.project_search.selected
	if selected < 0 || selected >= editor.project_search.matches.len { return ''.to_owned() }
	found := &editor.project_search.matches[selected]
	// Folding a file in Zed's results selects all of its text.
	if found.path in editor.project_search.folded {
		return editor.search_folded_file_label(found.path)
	}
	text := editor.search_match_text(selected)
	defer { drop_owned(text) }
	count := text.runes().len
	// The selection's head is its end.
	if found.line_breaks > 0 {
		tail := text.all_after_last('\n')
		column := tail.runes().len + 1
		lines := found.line_breaks + if column > 1 { 1 } else { 0 }
		prefix := if lines > 1 { '${lines} lines, ' } else { '' }
		return '${int(found.location.line) + found.line_breaks}:${column} (${prefix}${count} ${if count == 1 { 'character' } else { 'characters' }})'
	}
	label := '${found.location.line}:${int(found.location.column) + count}'
	if count == 0 { return label }
	return '${label} (${count} ${if count == 1 { 'character' } else { 'characters' }})'
}

fn (editor &Editor) search_match_text(index int) string {
	found := &editor.project_search.matches[index]
	path := os.join_path(editor.project_search.files.root, found.path)
	defer { drop_owned(path) }
	for tab in 0 .. editor.tabs.len {
		if editor.tabs[tab].document.path == path {
			return editor.tabs[tab].document.text_range(found.range.start, found.range.end)
		}
	}
	if buffer := editor.search_buffer_index(&path) {
		return editor.project_search.buffers[buffer].document.text_range(found.range.start, found.range.end)
	}
	return ''.to_owned()
}

// draw_search_view_frame draws the search tab below its tab bar.
fn (mut editor Editor) draw_search_view_frame() ! {
	editor.window.fill_rect(editorplatform.Rect{ x: editor.editor_left(), y: editor.text_view_top() - 1,
		width: editor.editor_right() - editor.editor_left(), height: 1 }, editor.theme.border_variant)!
	editor.draw_search_view()!
	editor.reveal_search_match_file()
	editor.draw_project()!
	editor.draw_status_bar(editorapp.Position{})!
	if editor.prompt !in [.none, .project_search] && !editor.native_file_confirmation && !editor.is_inline_project_name() {
		editor.draw_prompt()!
	}
	editor.tabs[editor.active_tab].drawn = true
	editor.draw_button_tooltip()!
	editor.draw_project_copy_error()!
	editor.window.pop_clip()!
	editor.window.present()!
	editor.needs_redraw = false
}

// Sort by path and occurrence so the selection survives a reorder even
// when adjacent deletions leave multiple matches at the same offset.
fn (mut editor Editor) sort_project_matches() {
	selected := editor.project_search.selected
	mut key_path := ''
	mut key_ordinal := -1
	if selected >= 0 && selected < editor.project_search.matches.len {
		key_path = editor.project_search.matches[selected].path.clone()
		key_ordinal = editor.project_search.matches[selected].ordinal
	}
	defer { drop_owned(key_path) }
	editor.project_search.matches.sort_with_compare(compare_project_matches)
	if !editor.project_search.chosen {
		editor.project_search.selected = 0
		return
	}
	for index in 0 .. editor.project_search.matches.len {
		if editor.project_search.matches[index].path == key_path
			&& editor.project_search.matches[index].ordinal == key_ordinal {
			editor.project_search.selected = index
			break
		}
	}
}

fn compare_project_matches(a &editorapp.ProjectTextMatch, b &editorapp.ProjectTextMatch) int {
	if a.path != b.path { return compare_relative_paths(&a.path, &b.path) }
	return a.ordinal - b.ordinal
}

// compare_relative_paths compares paths component by component, so `a/b`
// sorts before `a.txt`.
fn compare_relative_paths(a &string, b &string) int {
	length := imin(a.len, b.len)
	for index in 0 .. length {
		x := (*a)[index]
		y := (*b)[index]
		if x == y { continue }
		if x == `/` { return -1 }
		if y == `/` { return 1 }
		return if x < y { -1 } else { 1 }
	}
	return if a.len < b.len { -1 } else if a.len > b.len { 1 } else { 0 }
}

// reveal_search_match_file reveals the selected match's file in the project
// panel, which Zed's auto-reveal follows for the search tab.
fn (mut editor Editor) reveal_search_match_file() {
	selected := editor.project_search.selected
	if selected < 0 || selected >= editor.project_search.matches.len {
		// Without a match the search tab has no file, and the panel marks none.
		if editor.project.marked.len > 0 {
			editor.project.marked = ''
			editor.project_search.revealed = ''
			editor.needs_redraw = true
		}
		return
	}
	if editor.project_search.matches[selected].path == editor.project_search.revealed { return }
	editor.project_search.revealed = editor.project_search.matches[selected].path.clone()
	path := os.join_path(editor.project_search.files.root, editor.project_search.revealed)
	defer { drop_owned(path) }
	editor.reveal_project_file(&path)
}

// search_selected_text is the selected match's text, which Zed's results
// editor has selected.
fn (editor &Editor) search_selected_text() string {
	selected := editor.project_search.selected
	if selected < 0 || selected >= editor.project_search.matches.len { return ''.to_owned() }
	text := editor.search_match_text(selected)
	if text.contains('\n') { return ''.to_owned() }
	return text
}

// project_match_paths lists the matches' project-relative paths in the
// search tab's order, for tests.
pub fn (editor &Editor) project_match_paths() []string {
	return editor.project_search.matches.map(it.path.clone())
}

// select_project_match selects a match as a click on its line does, for tests.
pub fn (mut editor Editor) select_project_match(index int) {
	if index < 0 || index >= editor.project_search.matches.len { return }
	editor.project_search.selected = index
	editor.project_search.chosen = true
	editor.project_search.results_focused = true
	editor.needs_redraw = true
}

// search_tab_title is the active tab's title while it is the project search
// tab, and none otherwise, for tests.
// search_tab_query is the search tab's query field and its error, for
// tests.
pub fn (editor &Editor) search_tab_query() (string, string) {
	return editor.search_view_field_text(0), editor.project_search_error()
}

pub fn (editor &Editor) search_tab_title() ?string {
	if !editor.search_view_active() { return none }
	return editor.search_view_title()
}

// draw_search_view_filters draws Zed's filter row: the include and exclude
// inputs with their placeholders, then Only Search Open Files and Include
// Ignored.
fn (mut editor Editor) draw_search_view_filters(layout SearchBarLayout) ! {
	theme := editor.theme
	center := layout.center + editor.search_view_row_offset(2)
	include, exclude := editor.search_view_filter_inputs()
	placeholders := ['Include: e.g. src/**/*.rs', 'Exclude: e.g. vendor/*, *.lock']
	for index, input in [include, exclude] {
		editor.window.stroke_rounded_rect(input, search_input_radius, theme.border)!
		field := index + 1
		text := editor.search_view_field_text(field)
		focused := editor.prompt == .project_search && !editor.project_search.results_focused
			&& editor.project_search.field == field
		editor.draw_search_field(&text, focused, placeholders[index], theme.foreground, input.x + search_view_filter_left,
			center, input.width - search_view_filter_left - 5, false)!
		drop_owned(text)
	}
	editor.draw_search_button(.folder_search, layout.modes_left, center, editor.project_search.open_only, true)!
	editor.draw_search_button(.file_ignored, layout.modes_left + search_button_pitch, center,
		editor.project_search_options.include_ignored, true)!
}

// Zed's empty search tab: a Large heading, then the landing page's hint and
// buttons, or the No Results line, centered in the body. Labels follow
// GPUI's 1.618 line height; buttons are 22 points tall, 4 points apart.
const search_landing_heading_size = 16.0
const search_landing_text_size = 14.0
const search_landing_small_size = 12.0
const search_landing_button_height = 22.0
const search_landing_gap = 4.0

struct SearchLandingButton implements Owned {
	icon  editorplatform.UiIcon
	label string
	keys  []editorplatform.UiIcon
	key   string
}

fn search_landing_buttons() []SearchLandingButton {
	return [
		SearchLandingButton{ icon: .filter, label: 'Include/exclude specific paths', keys: [editorplatform.UiIcon.command, .shift], key: 'J' },
		SearchLandingButton{ icon: .replace, label: 'Find and replace', keys: [editorplatform.UiIcon.command, .shift], key: 'H' },
		SearchLandingButton{ icon: .regex, label: 'Match with regex', keys: [editorplatform.UiIcon.option, .command], key: 'X' },
		SearchLandingButton{ icon: .case_sensitive, label: 'Match case', keys: [editorplatform.UiIcon.option, .command], key: 'C' },
		SearchLandingButton{ icon: .whole_word, label: 'Match whole words', keys: [editorplatform.UiIcon.option, .command], key: 'W' },
	]
}

// SearchLandingLayout places the landing page or No Results: its left
// edge, its top and its width.
struct SearchLandingLayout {
	left  f64
	top   f64
	width f64
}

fn (mut editor Editor) search_landing_layout() !SearchLandingLayout {
	idle := editor.project_search.searched.len == 0
	heading := if idle { 'Search All Files' } else { 'No Results' }
	buttons := search_landing_buttons()
	hint := 'Start typing to search. For more options:'
	none_found := 'No results found in this project for the provided query'
	// The content's width is its widest row's.
	mut width := layout_width(editor.window.measure_ui_text(&heading, search_landing_heading_size)!.width)
	mut height := search_landing_heading_line + search_landing_gap
	if idle {
		width = fmax(width, layout_width(editor.window.measure_ui_text(&hint, search_landing_text_size)!.width))
		for index in 0 .. buttons.len {
			width = fmax(width, editor.search_landing_button_width(&buttons[index])!)
		}
		height += search_landing_text_line + 8 + f64(buttons.len) * (search_landing_button_height + search_landing_gap)
	} else {
		width = fmax(width, layout_width(editor.window.measure_ui_text(&none_found, search_landing_small_size)!.width))
		height += search_landing_small_size * 1.618
	}
	body_top := editor.text_view_top()
	// The buttons' measured width runs a point past Zed's.
	if idle { width -= 1 }
	return SearchLandingLayout{
		left: f64(editor.editor_left()) + (f64(editor.editor_right() - editor.editor_left()) - width) / 2
		top: math.floor(body_top + (editor.search_view_body_height() - height) / 2)
		width: width
	}
}

const search_landing_heading_line = search_landing_heading_size * 1.618
const search_landing_text_line = search_landing_text_size * 1.618

// search_landing_button_top is the top of the landing page's first button.
fn search_landing_button_top(layout SearchLandingLayout) f64 {
	return layout.top + search_landing_heading_line + search_landing_gap + search_landing_text_line + 8 + search_landing_gap
}

// draw_search_view_empty draws the landing page before a query, and No
// Results once a search finds nothing.
fn (mut editor Editor) draw_search_view_empty() ! {
	theme := editor.theme
	idle := editor.project_search.searched.len == 0
	heading := if idle { 'Search All Files' } else { 'No Results' }
	small_line := search_landing_small_size * 1.618
	buttons := search_landing_buttons()
	hint := 'Start typing to search. For more options:'
	none_found := 'No results found in this project for the provided query'
	layout := editor.search_landing_layout()!
	left := layout.left
	mut top := layout.top
	// The landing page's labels sit half a point above No Results'.
	label_shift := if idle { -0.5 } else { 0.0 }
	editor.draw_landing_label(&heading, left, top + label_shift, search_landing_heading_line, search_landing_heading_size, theme.foreground)!
	top += search_landing_heading_line + search_landing_gap
	if !idle {
		editor.draw_landing_label(&none_found, left, top, small_line, search_landing_small_size, theme.foreground)!
		return
	}
	editor.draw_landing_label(&hint, left, top + label_shift, search_landing_text_line, search_landing_text_size, theme.muted)!
	top = search_landing_button_top(layout)
	for index in 0 .. buttons.len {
		// Zed's buttons fill the page's width and take the hover color.
		// Zed's button box starts half a point above the labels' line.
		box_top := top - 0.5
		if editor.pointer_x >= left && editor.pointer_x < left + layout.width && editor.pointer_y >= box_top
			&& editor.pointer_y < box_top + search_landing_button_height {
			starts := [left]
			ends := [left + layout.width]
			editor.window.fill_selection(box_top, search_landing_button_height, icon_button_radius, &starts, &ends,
				theme.project_hover)!
		}
		editor.draw_search_landing_button(&buttons[index], left, top)!
		top += search_landing_button_height + search_landing_gap
	}
}

// Result line numbers and excerpt separators (zero) for layout tests.
pub fn (mut editor Editor) search_tab_lines() []int {
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	mut lines := []int{}
	for row in rows {
		if row.kind == .line { lines << row.row + 1 }
		if row.kind == .boundary { lines << 0 }
	}
	return lines
}

// Window coordinates at a byte offset on the first result line for input tests.
pub fn (mut editor Editor) search_tab_line_point(offset int) !(f64, f64) {
	rows := editor.search_view_rows()
	defer { drop_owned(rows) }
	mut y := title_bar_band + editor.text_view_top() - editor.project_search.scroll
	for row in rows {
		if row.kind == .line {
			line := editor.search_line(row)
			defer { drop_owned(line) }
			x := editor.window.caret_x(&line.text, editor.font_size, offset)!
			return editor.search_gutter(&rows).text_left + x, y + editor.line_height / 2
		}
		y += editor.search_row_height(row)
	}
	return error('No search result line')
}

// Window coordinates of the Match Case button for input tests.
pub fn (editor &Editor) search_tab_match_case_point() (f64, f64) {
	layout := editor.search_view_layout()
	return layout.options_left + search_button_size / 2, title_bar_band + layout.center
}

// search_tab_include_ignored_point is the window point at the middle of
// the filter row's Include Ignored button, for tests.
pub fn (editor &Editor) search_tab_include_ignored_point() (f64, f64) {
	layout := editor.search_view_layout()
	return layout.modes_left + search_button_pitch + search_button_size / 2,
		title_bar_band + layout.center + editor.search_view_row_offset(2)
}

// project_ignores reports whether the project's Git status ignores a path,
// for tests.
pub fn (editor &Editor) project_ignores(path string) bool { return editor.project.tree.git_status(&path) == .ignored }

// search_tab_unsaved reports whether the search tab has unsaved changes,
// for tests.
pub fn (editor &Editor) search_tab_unsaved() bool { return editor.project_search_dirty() }

// search_tab_options are the search tab's options, for tests.
pub fn (editor &Editor) search_tab_options() editorapp.SearchOptions { return editor.project_search_options }

// search_landing_button_point is the window point at the middle of a
// landing page button, for tests.
pub fn (mut editor Editor) search_landing_button_point(index int) !(f64, f64) {
	layout := editor.search_landing_layout()!
	y := search_landing_button_top(layout) + f64(index) * (search_landing_button_height + search_landing_gap)
		+ search_landing_button_height / 2
	return layout.left + layout.width / 2, title_bar_band + y
}

// press_search_landing runs the landing page button under a click: Toggle
// Filters, Toggle Replace, or one of the search options.
fn (mut editor Editor) press_search_landing(x f64, y f64) !bool {
	if editor.project_search.matches.len > 0 || editor.project_search.searched.len > 0 { return false }
	layout := editor.search_landing_layout()!
	buttons := search_landing_buttons()
	mut top := search_landing_button_top(layout)
	for index in 0 .. buttons.len {
		if x >= layout.left && x < layout.left + layout.width && y >= top && y < top + search_landing_button_height {
			match index {
				0 { editor.toggle_search_view_filters() }
				1 { editor.toggle_search_view_replace() }
				else {
					editor.toggle_project_search_option([u64(`x`), `c`, `w`][index - 2])
				}
			}
			editor.needs_redraw = true
			return true
		}
		top += search_landing_button_height + search_landing_gap
	}
	return false
}

// draw_landing_label draws a label centered in its line box, as GPUI does.
fn (mut editor Editor) draw_landing_label(text &string, x f64, top f64, line f64, size f64, color editorplatform.Color) ! {
	editor.window.draw_ui_text(text, x, top + (line - size * search_landing_text_box) / 2, size, color)!
}

// The UI font's text box is this many times its size.
const search_landing_text_box = 1.25

fn (mut editor Editor) search_landing_button_width(button &SearchLandingButton) !f64 {
	label := layout_width(editor.window.measure_ui_text(&button.label, search_landing_text_size)!.width)
	key := layout_width(editor.window.measure_ui_text(&button.key, search_landing_text_size)!.width)
	return search_landing_button_padding + 14 + search_landing_icon_gap + label + search_landing_key_gap
		+ f64(button.keys.len) * search_landing_key_size + search_landing_key_letter_gap + key + search_landing_button_end
}

const search_landing_button_padding = 4.0
// The key binding's own padding adds to the button's at its end.
const search_landing_button_end = 8.0
const search_landing_icon_gap = 4.5
const search_landing_key_gap = 6.0
const search_landing_key_size = 14.0
// The key itself follows the modifier icons.
const search_landing_key_letter_gap = 2.5

// draw_search_landing_button draws a landing page button: its small icon,
// its label and its key binding in the muted color.
fn (mut editor Editor) draw_search_landing_button(button &SearchLandingButton, x f64, top f64) ! {
	theme := editor.theme
	center := top + search_landing_button_height / 2
	mut left := x + search_landing_button_padding
	editor.window.draw_ui_icon(button.icon, left, center - 7, 14, theme.foreground)!
	left += 14 + search_landing_icon_gap
	text_line := search_landing_text_size * 1.618
	editor.draw_landing_label(&button.label, left, center - text_line / 2, text_line, search_landing_text_size, theme.foreground)!
	left += layout_width(editor.window.measure_ui_text(&button.label, search_landing_text_size)!.width) + search_landing_key_gap
	for icon in button.keys {
		editor.window.draw_ui_icon(icon, left, center - search_landing_key_size / 2, search_landing_key_size, theme.muted)!
		left += search_landing_key_size
	}
	left += search_landing_key_letter_gap
	editor.draw_landing_label(&button.key, left, center - text_line / 2, text_line, search_landing_text_size, theme.muted)!
}

// project_search_filters_shown reports whether the filter row shows, for tests.
pub fn (editor &Editor) project_search_filters_shown() bool { return editor.project_search.filters }

// path_glob_matches exposes the filters' path matching, for tests.
pub fn path_glob_matches(relative string, patterns string) bool { return path_matches_any(&relative, &patterns) }

fn (search &ProjectTextSearch) has_folds() bool {
	// F5 may retain folds beyond the result limit. The toggle acts on visible files.
	return search.fold_pending || (search.folded.len > 0 && search.matches.any(it.path in search.folded))
}

// Fold only the newly appended batch before sorting, so manually expanded
// files from earlier batches stay open.
fn (mut search ProjectTextSearch) fold_results_from(first int) {
	for index in first .. search.matches.len {
		if search.matches[index].path !in search.folded {
			search.folded << search.matches[index].path.clone()
		}
	}
}

// toggle_all_search_results folds every file's excerpts, or unfolds them
// all while any is folded.
fn (mut editor Editor) toggle_all_search_results() {
	if editor.project_search.has_folds() {
		editor.project_search.fold_pending = false
		editor.project_search.folded = []string{}
	} else {
		editor.project_search.fold_pending = editor.project_search_pending()
		editor.project_search.fold_results_from(0)
	}
	editor.project_search.scroll = 0
	editor.needs_redraw = true
}

// toggle_search_file_fold folds or unfolds one file's excerpts.
fn (mut editor Editor) toggle_search_file_fold(path string) {
	index := editor.project_search.folded.index(path)
	if index >= 0 {
		editor.project_search.folded.delete(index)
	} else {
		editor.project_search.folded << path
	}
	editor.needs_redraw = true
}

// search_folded_file_label is the status bar's position when the selected
// match's file is folded: the whole file, as Zed's fold selects it.
fn (editor &Editor) search_folded_file_label(relative string) string {
	path := os.join_path(editor.project_search.files.root, relative)
	defer { drop_owned(path) }
	mut text := ''
	for tab in 0 .. editor.tabs.len {
		if editor.tabs[tab].document.path == path { text = editor.tabs[tab].document.text() }
	}
	if text.len == 0 {
		if buffer := editor.search_buffer_index(&path) {
			text = editor.project_search.buffers[buffer].document.text()
		}
	}
	defer { drop_owned(text) }
	lines := text.split('\n')
	defer { drop_owned(lines) }
	last := lines.last()
	end_row := lines.len
	end_column := last.runes().len + 1
	mut rows := lines.len - 1
	if last.len > 0 { rows++ }
	characters := text.runes().len
	mut parts := []string{}
	if rows > 1 { parts << '${rows} lines' }
	if characters > 0 { parts << if characters > 1 { '${characters} characters' } else { '1 character' } }
	label := '${end_row}:${end_column}'
	if parts.len == 0 { return label }
	return '${label} (${parts.join(', ')})'
}

// folded_search_files lists the folded files, for tests.
pub fn (editor &Editor) folded_search_files() []string { return editor.project_search.folded.clone() }
