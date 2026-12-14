// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import modules.application.editorapp
import modules.platform.native.editorplatform
import math
import time

// Zed 1.31.0's BufferSearchBar: the query input (480 points in a 760-point
// pane, as the mode column keeps its 256-point minimum) with its case,
// whole word and regex options, then Toggle Replace, Toggle Search
// Selection, Select All Matches, a divider, the match navigation, the
// `1/6` count, and Close at the right. Its square icon buttons are 20
// points around 16-point icons, 4 points apart.
const search_icon_size = 16.0
const search_button_size = 20.0
const search_button_pitch = 24.0
const search_mode_width = 256.0
const search_input_radius = 6.0
const search_query_size = 14.0
const search_query_line_height = 18.2
const search_bar_top = 44.0
const search_count_size = 12.0

// SearchBarLayout places the bar's parts; drawing and clicks share it.
struct SearchBarLayout {
	center       f64
	right        f64
	input        editorplatform.Rect
	options_left f64
	modes_left   f64
	divider      f64
}

fn (editor &Editor) search_bar_layout() SearchBarLayout {
	left := f64(editor.editor_left())
	right := f64(editor.editor_right())
	top := editor.toolbar_top() + search_bar_top
	input := editorplatform.Rect{
		x:      left + 8
		y:      top
		width:  fmax(128, right - left - 16 - 8 - search_mode_width)
		height: search_query_height(editor.search_query_rows)
	}
	modes_left := input.x + input.width + 8
	return SearchBarLayout{
		// The buttons center on the query's input as it grows.
		center: top + input.height / 2
		right: right
		input: input
		// The options end at the input's 4-point right padding.
		options_left: input.x + input.width - 1 - 4 - 2 * search_button_pitch - search_button_size
		modes_left: modes_left
		// The match column's left margin and border, after the 4-point gap.
		divider: modes_left + 3 * search_button_pitch + 8
	}
}

fn in_search_button(x f64, y f64, left f64, center f64) bool {
	return x >= left && x < left + search_button_size && y >= center - search_button_size / 2
		&& y < center + search_button_size / 2
}

fn (editor &Editor) search_replacement_input(input editorplatform.Rect) editorplatform.Rect {
	return editorplatform.Rect{ ...input, y: input.y + editor.search_replace_offset(),
		height: search_query_height(editor.search_replacement_rows) }
}

fn (editor &Editor) search_replacement_width() f64 {
	layout := if editor.search_view_active() { editor.search_view_layout() } else { editor.search_bar_layout() }
	return layout.input.width - search_query_text_left - 5
}

// Resolve the hit in a displayed fragment, then expand it in the logical
// line so a soft wrap never splits a selected word or line.
fn (mut editor Editor) search_input_range(text &string, start int, end int, x f64, mode MouseSelectionMode) !editorapp.SelectionRange {
	fragment := (*text)[start..end]
	index := editor.window.hit_test(&fragment, search_query_size, x)!
	if mode == .character {
		return editorapp.SelectionRange{ start: start + index, end: start + index }
	}
	first := ((*text)[..start].last_index('\n') or { -1 }) + 1
	last := text.index_after('\n', end) or { text.len }
	if mode == .line {
		return editorapp.SelectionRange{ start: first, end: imin(text.len, last + 1) }
	}
	glyph := editor.hit_glyph(&fragment, search_query_size, x, index)!
	if glyph == fragment.len { return editorapp.SelectionRange{ start: end, end: end } }
	line := (*text)[first..last]
	word := editor.word_range(&line, start + glyph - first, false)!
	return editorapp.SelectionRange{ start: first + word.start, end: first + word.end }
}

fn (editor &Editor) search_field_offset(replace bool, focused bool, caret_row int, count int) f64 {
	scroll := &editor.search_field_scroll
	offset := if replace { scroll.replacement } else { scroll.query }
	last := imax(0, count - search_query_max_rows)
	if !focused || scroll.manual { return fmin(offset, f64(last)) }
	// Reveal the caret with the smallest possible change to the viewport.
	first := int(math.round(offset))
	return f64(imin(last, imax(caret_row - search_query_max_rows + 1, imin(first, caret_row))))
}

fn (mut editor Editor) set_search_field_offset(replace bool, offset f64) {
	if replace { editor.search_field_scroll.replacement = offset } else { editor.search_field_scroll.query = offset }
}

fn (mut editor Editor) scroll_search_field(event &editorplatform.Event) !bool {
	project := editor.search_view_active() && editor.prompt in [.none, .project_search]
	if !project && !editor.search_bar_shown() { return false }
	input := if project { editor.search_view_layout().input } else { editor.search_bar_layout().input }
	replace := !contains_point(input, event.x, event.y)
	if replace {
		if (project && !editor.project_search.replace) || (!project && !editor.search_replace) { return false }
		field := if project { editor.search_view_replace_input() } else { editor.search_replacement_input(input) }
		if !contains_point(field, event.x, event.y) { return false }
	}
	visible := if replace { editor.search_replacement_rows } else { editor.search_query_rows }
	if visible < search_query_max_rows { return false }
	field := if replace { 3 } else { 0 }
	text := if project { editor.search_view_field_text(field) } else if replace {
		editor.search_bar_replacement()
	} else { editor.search_bar_query() }
	defer { drop_owned(text) }
	width := if replace { editor.search_replacement_width() } else { editor.search_query_width() }
	rows := editor.search_query_row_list(&text, width)!
	defer { drop_owned(rows) }
	if rows.len <= visible { return false }
	if editor.search_input_drag != none { return true }
	focused := if project {
		editor.prompt == .project_search && editor.project_search.field == field && !editor.project_search.results_focused
	} else { editor.search_in_replace == replace }
	offset := editor.search_field_offset(replace, focused, query_row_of(&rows, editor.prompt_cursor), rows.len)
	next := fmax(0, fmin(f64(rows.len - visible), offset + event.wheel_y * 3))
	editor.set_search_field_offset(replace, next)
	editor.search_field_scroll.manual = true
	editor.needs_redraw = true
	return true
}

fn (mut editor Editor) search_field_hit(text &string, replace bool, focused bool, input editorplatform.Rect, x f64, y f64, mode MouseSelectionMode) !(editorapp.SelectionRange, int, f64) {
	width := if replace { editor.search_replacement_width() } else { editor.search_query_width() }
	if input.height <= 32 {
		caret := if focused { editor.window.caret_x(text, search_query_size, editor.prompt_cursor)! } else { 0.0 }
		scroll := if focused { prompt_input_scroll(width, caret) } else { 0.0 }
		hit := editor.search_input_range(text, 0, text.len, x - input.x - search_query_text_left + scroll, mode)!
		return hit, 0, scroll
	}
	rows := editor.search_query_row_list(text, width)!
	defer { drop_owned(rows) }
	first := int(math.round(editor.search_field_offset(replace, focused, query_row_of(&rows, editor.prompt_cursor), rows.len)))
	hit := editor.search_row_hit(text, &rows, first, input, x, y, mode)!
	return hit, first, 0.0
}

fn (mut editor Editor) search_row_hit(text &string, rows &[]QueryRow, first int, input editorplatform.Rect, x f64, y f64, mode MouseSelectionMode) !editorapp.SelectionRange {
	offset := imax(0, imin(search_query_max_rows - 1, int((y - input.y - 5) / search_query_row_height)))
	row := rows[imin(rows.len - 1, first + offset)]
	return editor.search_input_range(text, row.start, row.end, x - input.x - search_query_text_left - row.indent, mode)!
}

fn (mut editor Editor) drag_search_input(drag SearchInputDrag, x f64, y f64) ! {
	input := drag.input
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	hit := if input.height <= 32 {
		editor.search_input_range(&text, 0, text.len, x - input.x - search_query_text_left + drag.scroll, drag.mode)!
	} else {
		width := if drag.replace { editor.search_replacement_width() } else { editor.search_query_width() }
		rows := editor.search_query_row_list(&text, width)!
		defer { drop_owned(rows) }
		last := imax(0, rows.len - search_query_max_rows)
		mut first := imin(drag.first, last)
		// Mouse-up uses the last displayed viewport without scheduling another tick.
		if editor.search_input_drag != none {
			mut direction := if y < input.y + document_drag_scroll_edge && first > 0 {
				-1
			} else if y >= input.y + input.height - document_drag_scroll_edge && first < last {
				1
			} else { 0 }
			now := time.sys_mono_now()
			mut next_tick := drag.next_tick
			if direction != drag.direction {
				next_tick = now + document_drag_scroll_interval
			} else if direction != 0 && now >= next_tick {
				first += direction
				next_tick = now + document_drag_scroll_interval
				if first == 0 || first == last { direction = 0 }
			}
			editor.search_input_drag = SearchInputDrag{
				...drag
				first: first
				direction: direction
				next_tick: next_tick
				x: x
				y: y
			}
		}
		editor.set_search_field_offset(drag.replace, first)
		if y < input.y && first == 0 {
			editorapp.SelectionRange{}
		} else if y >= input.y + input.height && first == last {
			editorapp.SelectionRange{ start: text.len, end: text.len }
		} else {
			editor.search_row_hit(&text, &rows, first, input, x, y, drag.mode)!
		}
	}
	if drag.mode == .character {
		editor.select_prompt_range(drag.origin.start, hit.start)
	} else if hit.start < drag.origin.start {
		editor.select_prompt_range(drag.origin.end, hit.start)
	} else {
		editor.select_prompt_range(drag.origin.start, imax(drag.origin.end, hit.end))
	}
}

// Measure the visible text before changing focus resets the caret and scroll.
fn (mut editor Editor) press_search_input(replace bool, input editorplatform.Rect, event &editorplatform.Event) ! {
	project := editor.search_view_active()
	field := if replace { 3 } else { 0 }
	focused := if project {
		editor.project_search.field == field && !editor.project_search.results_focused
	} else { editor.search_in_replace == replace }
	text := if project { editor.search_view_field_text(field) } else if replace {
		editor.search_bar_replacement()
	} else { editor.search_bar_query() }
	defer { drop_owned(text) }
	extend := event.modifiers & editorplatform.mod_shift != 0
	mode := if !extend && event.click_count >= 3 { MouseSelectionMode.line }
		else if !extend && event.click_count == 2 { MouseSelectionMode.word }
		else { MouseSelectionMode.character }
	hit, first, scroll := editor.search_field_hit(&text, replace, focused, input, event.x, event.y, mode)!
	anchor := if focused && extend { editor.prompt_anchor() } else { hit.start }
	if project {
		editor.focus_search_view_field(field)
	} else {
		editor.focus_search_field(replace)
	}
	editor.search_field_scroll.manual = false
	editor.set_search_field_offset(replace, first)
	editor.select_prompt_range(anchor, hit.end)
	editor.search_input_drag = SearchInputDrag{
		input: input
		replace: replace
		mode: mode
		origin: editorapp.SelectionRange{ start: anchor, end: hit.end }
		first: first
		scroll: scroll
	}
}

// press_search_bar handles a click on the bar: the fields take the
// keyboard, and the buttons run their actions.
fn (mut editor Editor) press_search_bar(event &editorplatform.Event) !bool {
	x := event.x
	y := event.y
	layout := editor.search_bar_layout()
	top := layout.input.y
	if y < top - 6 || y >= top + editor.search_bar_extent() - 6 { return false }
	center := layout.center
	active := editor.active_tab
	for index in 0 .. 3 {
		if in_search_button(x, y, layout.options_left + index * search_button_pitch, center) {
			editor.tabs[active].search_options = toggled_search_options(editor.tabs[active].search_options,
				[u64(`c`), `w`, `x`][index])
			editor.select_closest_search_match()
			editor.needs_redraw = true
			return true
		}
	}
	if contains_point(layout.input, x, y) {
		editor.press_search_input(false, layout.input, event)!
		return true
	}
	if in_search_button(x, y, layout.modes_left, center) {
		editor.toggle_search_replace()
		return true
	}
	if in_search_button(x, y, layout.modes_left + search_button_pitch, center) {
		editor.toggle_search_selection()
		return true
	}
	if in_search_button(x, y, layout.modes_left + 2 * search_button_pitch, center) {
		editor.select_all_search_matches()
		return true
	}
	if in_search_button(x, y, layout.divider + 9, center) || in_search_button(x, y, layout.divider + 9 + search_button_size, center) {
		editor.select_adjacent_search_match(x < layout.divider + 9 + search_button_size)
		return true
	}
	if in_search_button(x, y, layout.right - 8 - search_button_size, center) {
		editor.cancel_prompt()
		return true
	}
	if editor.search_replace {
		input := editor.search_replacement_input(layout.input)
		replace_center := input.y + input.height / 2
		if contains_point(input, x, y) {
			editor.press_search_input(true, input, event)!
			return true
		}
		for index in 0 .. 2 {
			if in_search_button(x, y, layout.modes_left + index * search_button_pitch, replace_center) {
				editor.replace_search_match(index == 1)
				return true
			}
		}
	}
	return true
}

fn (mut editor Editor) draw_search_bar() ! {
	layout := editor.search_bar_layout()
	right := layout.right
	center := layout.center
	theme := editor.theme
	input := layout.input
	query_error := editor.search_query_error()
	defer { drop_owned(query_error) }
	editor.window.stroke_rounded_rect(input, search_input_radius, if query_error.len > 0 { theme.error_color } else { theme.border })!
	if query_error.len > 0 {
		// Zed's small error label, 8 points into the bar under the query.
		editor.window.draw_ui_text(&query_error, input.x + 8, input.y + input.height + search_error_text_top, search_count_size,
			theme.error_color)!
	}
	options := editor.tabs[editor.active_tab].search_options
	option_icons := [editorplatform.UiIcon.case_sensitive, .whole_word, .regex]
	toggled := [!options.ignore_case, options.whole_word, options.regex]
	options_left := layout.options_left
	for index, icon in option_icons {
		x := options_left + index * search_button_pitch
		editor.draw_search_button(icon, x, center, toggled[index], true)!
	}
	// The query editor's text starts about 4 points into its column; 3.75
	// matches Zed's glyph positions best in captures.
	query := editor.search_bar_query()
	defer { drop_owned(query) }
	no_matches := query.len > 0 && editor.tabs[editor.active_tab].search_highlights.count() == 0
	query_color := if no_matches { theme.error_color } else { theme.foreground }
	if editor.search_query_wraps(&query, editor.search_query_width()) {
		editor.draw_search_query_rows(&query, false, !editor.search_in_replace, query_color, input, options_left, options.regex)!
	} else {
		editor.draw_search_field(&query, !editor.search_in_replace, 'Search…', query_color, input.x + search_query_text_left, center,
			editor.search_query_width(), options.regex)!
	}

	mut x := layout.modes_left
	modes := [editorplatform.UiIcon.replace, .quote, .select_all]
	for mode in modes {
		within := mode == .quote && editor.tabs[editor.active_tab].search_highlights.selection_scope_on()
		if within {
			// Zed fills Toggle Search Selection's button while it is on.
			starts := [x]
			ends := [x + search_button_size]
			editor.window.fill_selection(center - search_button_size / 2, search_button_size, 4, &starts, &ends,
				editor.theme.element_background)!
		}
		editor.draw_search_button(mode, x, center, within || (mode == .replace && editor.search_replace), true)!
		x += search_button_pitch
	}
	if editor.search_replace {
		// The replace row: its input and Replace Next and Replace All.
		replace_input := editor.search_replacement_input(input)
		replace_center := replace_input.y + replace_input.height / 2
		editor.window.stroke_rounded_rect(replace_input, search_input_radius, theme.border)!
		replacement := editor.search_bar_replacement()
		defer { drop_owned(replacement) }
		if editor.search_replacement_rows > 1 {
			editor.draw_search_query_rows(&replacement, true, editor.search_in_replace, theme.foreground, replace_input,
				replace_input.x + replace_input.width - 5, false)!
		} else {
			editor.draw_search_field(&replacement, editor.search_in_replace, 'Replace with…', theme.foreground,
				replace_input.x + search_query_text_left, replace_center, editor.search_replacement_width(), false)!
		}
		editor.draw_search_button(.replace_next, input.x + input.width + 8, replace_center, false, true)!
		editor.draw_search_button(.replace_all, input.x + input.width + 8 + search_button_pitch, replace_center, false, true)!
	}
	divider := layout.divider
	editor.window.fill_rect(editorplatform.Rect{ x: divider, y: center - 10, width: 1, height: 20 }, theme.border_variant)!
	index := editor.search_bar_active_index()
	count := editor.tabs[editor.active_tab].search_highlights.count()
	navigation := index >= 0
	editor.draw_search_button(.chevron_left, divider + 9, center, false, navigation)!
	editor.draw_search_button(.chevron_right, divider + 9 + search_button_size, center, false, navigation)!
	label := if query.len > 0 && navigation { '${index + 1}/${count}' } else { '0/0' }
	editor.window.draw_ui_text(&label, divider + 9 + 2 * search_button_size + 8, center - search_count_top,
		search_count_size, if navigation { theme.foreground } else { theme.text_placeholder })!
	editor.draw_search_button(.close, right - 8 - search_button_size, center, false, true)!
}

// The count's text box starts this far above the row's center.
const search_count_top = 8.5
// The error label's text box starts this far below the query's box.
const search_error_text_top = 5.75

// draw_search_button draws a square icon button whose left edge is x,
// centered on the row. A toggled one's icon uses the accent color.
fn (mut editor Editor) draw_search_button(icon editorplatform.UiIcon, x f64, center f64, toggled bool, enabled bool) ! {
	icon_size := search_icon_size
	inset := (search_button_size - icon_size) / 2
	color := if !enabled {
		editor.theme.text_placeholder
	} else if toggled {
		editor.theme.accent
	} else {
		editor.theme.foreground
	}
	editor.window.draw_ui_icon(icon, x + inset, center - icon_size / 2, icon_size, color)!
}

// QueryRow is one row of a query over several lines: its text's byte
// range, without the newline, and how far wrapping indents it.
struct QueryRow {
	start  int
	end    int
	indent f64
	// The indent guides the row's line takes, at 4 columns each.
	guides int
}

const search_query_text_left = 12.75

fn (editor &Editor) search_query_width() f64 {
	layout := if editor.search_view_active() { editor.search_view_layout() } else { editor.search_bar_layout() }
	return layout.options_left - layout.input.x - search_query_text_left
}

// search_query_wraps reports whether the query needs more than one row.
fn (mut editor Editor) search_query_wraps(text &string, available f64) bool {
	if text.contains('\n') { return true }
	width := editor.window.caret_x(text, search_query_size, text.len) or { return false }
	return width > available
}

// search_query_row_list lays the query out as Zed's auto-height query
// editor does: a row per line, each soft-wrapped at the input's width after
// whitespace, a wrapped row indented like its line.
fn (mut editor Editor) search_query_row_list(text &string, width f64) ![]QueryRow {
	mut rows := []QueryRow{}
	mut line_start := 0
	for {
		line_end := text.index_after('\n', line_start) or { text.len }
		line := (*text)[line_start..line_end]
		mut indent_end := 0
		for indent_end < line.len && line[indent_end] in [` `, `\t`] { indent_end++ }
		indent := if indent_end < line.len { editor.window.caret_x(&line, search_query_size, indent_end)! } else { 0.0 }
		// A blank line takes the guides of the lines around it later.
		guides := if indent_end == line.len { -1 } else { query_indent_columns(&line, indent_end) / 4 }
		if line.len == 0 || editor.window.caret_x(&line, search_query_size, line.len)! <= width {
			rows << QueryRow{ start: line_start, end: line_end, guides: guides }
		} else {
			editor.wrap_search_line(mut rows, &line, line_start, width, indent, indent_end, guides)!
		}
		if line_end >= text.len { break }
		line_start = line_end + 1
	}
	// Blank lines take the fewer guides of the lines before and after them.
	for index in 0 .. rows.len {
		if rows[index].guides >= 0 { continue }
		mut before := 0
		for back := index - 1; back >= 0; back-- {
			if rows[back].guides >= 0 {
				before = rows[back].guides
				break
			}
		}
		mut after := 0
		for next in index + 1 .. rows.len {
			if rows[next].guides >= 0 {
				after = rows[next].guides
				break
			}
		}
		rows[index] = QueryRow{ ...rows[index], guides: -1 - imin(before, after) }
	}
	return rows
}

// Measure only native cursor stops. Even a row narrower than one
// grapheme must consume that whole grapheme to make progress.
fn (mut editor Editor) wrap_search_line(mut rows []QueryRow, line &string, line_start int, width f64, indent f64, indent_end int, guides int) ! {
	stops := editor.window.grapheme_boundaries(line)!
	defer { drop_owned(stops) }
	last := stops.len - 1
	mut first := 0
	for first < last {
		start := int(stops[first])
		padding := if first == 0 { 0.0 } else { indent }
		available := fmax(1, width - padding)
		rest := (*line)[start..]
		mut fit := first + 1
		for fit < last && editor.window.caret_x(&rest, search_query_size, int(stops[fit + 1]) - start)! <= available {
			fit++
		}
		// Prefer a break after whitespace unless it would leave only indentation.
		mut cut := fit
		if fit < last {
			for cut > first && (*line)[int(stops[cut - 1])] !in [` `, `\t`] { cut-- }
			if cut == first || int(stops[cut]) <= indent_end { cut = fit }
		}
		rows << QueryRow{ start: line_start + start, end: line_start + int(stops[cut]), indent: padding, guides: guides }
		first = cut
	}
}

// query_indent_columns counts a line's indentation, a tab as 4 columns.
fn query_indent_columns(line &string, end int) int {
	mut columns := 0
	for index in 0 .. end {
		columns += if (*line)[index] == `\t` { 4 } else { 1 }
	}
	return columns
}

// query_row_guides is a row's guide count, blank rows' as found.
fn query_row_guides(row QueryRow) int {
	return if row.guides < 0 { -1 - row.guides } else { row.guides }
}

fn (mut editor Editor) search_field_rows(text &string, width f64) int {
	if !editor.search_query_wraps(text, width) { return 1 }
	rows := editor.search_query_row_list(text, width) or { return 1 }
	defer { drop_owned(rows) }
	return imax(1, imin(search_query_max_rows, rows.len))
}

// Size the query and replacement independently before laying out the toolbar.
fn (mut editor Editor) refresh_search_query_rows() {
	if !editor.search_bar_shown() && !editor.search_view_active() {
		editor.search_query_rows = 1
		return
	}
	query := if editor.search_view_active() { editor.search_view_field_text(0) } else { editor.search_bar_query() }
	defer { drop_owned(query) }
	editor.search_query_rows = editor.search_field_rows(&query, editor.search_query_width())
	editor.search_replacement_rows = 1
	if (editor.search_view_active() && editor.project_search.replace) || (editor.search_bar_shown() && editor.search_replace) {
		text := if editor.search_view_active() { editor.search_view_field_text(3) } else { editor.search_bar_replacement() }
		defer { drop_owned(text) }
		editor.search_replacement_rows = editor.search_field_rows(&text, editor.search_replacement_width())
	}
}

// query_row_of is the row that shows an offset, the later at a wrap.
fn query_row_of(rows &[]QueryRow, offset int) int {
	mut found := 0
	for index in 0 .. rows.len {
		if rows[index].start <= offset { found = index }
	}
	return found
}

// draw_search_query_rows draws a query over several rows, scrolled to keep
// the caret in view, with its selection, caret and regex colors.
fn (mut editor Editor) draw_search_query_rows(text &string, replace bool, focused bool, color editorplatform.Color, input editorplatform.Rect, options_left f64, regex bool) ! {
	rows := editor.search_query_row_list(text, options_left - input.x - search_query_text_left)!
	defer { drop_owned(rows) }
	x := input.x + search_query_text_left
	editor.window.push_clip(editorplatform.Rect{ x: x - 2, y: input.y + 1, width: options_left - x + 2, height: input.height - 2 })!
	caret_row := query_row_of(&rows, editor.prompt_cursor)
	mut first := int(math.round(editor.search_field_offset(replace, focused, caret_row, rows.len)))
	if drag := editor.search_input_drag {
		if focused { first = drag.first }
	}
	if focused && !editor.search_field_scroll.manual {
		editor.set_search_field_offset(replace, first)
	}
	colors := if regex && color != editor.theme.error_color { editor.regex_query_colors(text) } else { []editorplatform.TextColor{} }
	defer { drop_owned(colors) }
	selection_start := editor.prompt_selection_start
	selection_end := if focused { editor.prompt_selection_end } else { 0 }
	for index in first .. imin(rows.len, first + search_query_max_rows) {
		row := rows[index]
		top := input.y + 5 + f64(index - first) * search_query_row_height
		left := x + row.indent
		row_text := (*text)[row.start..row.end]
		// Zed's query editor draws the indent guides, one pixel wide, under the
		// selection.
		four := '    '
		guide_step := editor.window.caret_x(&four, search_query_size, 4)!
		for guide in 0 .. query_row_guides(row) {
			guide_x := math.round((x + f64(guide) * guide_step) * 2) / 2
			editor.window.fill_rect(editorplatform.Rect{ x: guide_x, y: top, width: 1, height: search_query_row_height },
				editor.theme.project_guide)!
		}
		if selection_end > selection_start && selection_end > row.start && selection_start <= row.end {
			// A selection from an earlier row fills a wrapped row's indent too,
			// and one that runs on past the row reaches a little beyond it.
			from := if selection_start < row.start { -row.indent } else { editor.window.caret_x(&row_text, search_query_size, selection_start - row.start)! }
			mut to := editor.window.caret_x(&row_text, search_query_size, imin(selection_end, row.end) - row.start)!
			if selection_end > row.end { to += 5 }
			editor.window.fill_rect(editorplatform.Rect{ x: left + from, y: top, width: to - from, height: search_query_row_height },
				editor.theme.text_selection)!
		}
		if colors.len > 0 {
			mut row_colors := []editorplatform.TextColor{}
			for span in colors {
				if span.end <= row.start || span.start >= row.end { continue }
				row_colors << editorplatform.TextColor{ ...span, start: imax(span.start, row.start) - row.start, end: imin(span.end, row.end) - row.start }
			}
			editor.window.draw_colored_text(&row_text, left, top, search_query_size, color, &row_colors)!
			drop_owned(row_colors)
		} else {
			editor.window.draw_text(&row_text, left, top, search_query_size, color)!
		}
		if focused && index == caret_row {
			caret := editor.window.caret_x(&row_text, search_query_size, editor.prompt_cursor - row.start)!
			editor.window.fill_rect(editorplatform.Rect{ x: left + caret, y: top, width: 2, height: search_query_row_height },
				editor.theme.accent)!
		}
	}
	editor.window.pop_clip()!
}

// A single visible row always recalls history. In a taller query, leave
// the arrows available for moving between rows, including soft wraps.
fn (mut editor Editor) search_history_navigates(up bool) bool {
	offset := if editor.prompt_selection_end > 0 { editor.prompt_selection_end } else { editor.prompt_cursor }
	if (up && offset == 0) || (!up && offset == editor.prompt_text.len) { return true }
	width := editor.search_query_width()
	return !editor.search_query_wraps(&editor.prompt_text, width)
}

// Shift at the first or last display row selects to the field boundary
// without recalling history or changing the selected search result.
fn (mut editor Editor) move_search_query_row(step int, extend bool, preferred_x f64) ! {
	anchor := editor.prompt_anchor()
	text := editor.prompt_text.clone()
	defer { drop_owned(text) }
	width := if (editor.search_view_active() && editor.project_search.field == 3)
		|| (editor.search_bar_shown() && editor.search_in_replace) {
		editor.search_replacement_width()
	} else { editor.search_query_width() }
	rows := editor.search_query_row_list(&text, width)!
	defer { drop_owned(rows) }
	current := query_row_of(&rows, editor.prompt_cursor)
	target := imax(0, imin(rows.len - 1, current + step))
	if target == current {
		if extend { editor.select_prompt_range(anchor, if step < 0 { 0 } else { text.len }) }
		return
	}
	mut x := preferred_x
	if x < 0 {
		row := rows[current]
		row_text := text[row.start..row.end]
		x = row.indent + editor.window.caret_x(&row_text, search_query_size, editor.prompt_cursor - row.start)!
	}
	next := rows[target]
	next_text := text[next.start..next.end]
	column := editor.window.hit_test(&next_text, search_query_size, x - next.indent)!
	// The insertion point at a soft break belongs to the following row.
	// Keep the caret on the target row when the preferred column overshoots.
	cursor := if column > 0 && column == next_text.len && target + 1 < rows.len
		&& rows[target + 1].start == next.end {
		next.start + editor.window.cluster_boundary(&next_text, column, -1)!
	} else { next.start + column }
	editor.select_prompt_range(if extend { anchor } else { cursor }, cursor)
	editor.search_preferred_x = x
}

// draw_search_field draws a field in the buffer font, or its placeholder,
// with the caret and selection when it has the keyboard.
fn (mut editor Editor) draw_search_field(text &string, focused bool, placeholder string, color editorplatform.Color, x f64, center f64, width f64, regex bool) ! {
	line_top := center - search_query_line_height / 2
	bounds := editorplatform.Rect{ x: x, y: line_top - 2, width: fmax(1, width), height: search_query_line_height + 4 }
	editor.window.push_clip(bounds)!
	caret := if focused { editor.window.caret_x(text, search_query_size, editor.prompt_cursor)! } else { 0.0 }
	mut scroll := if focused { prompt_input_scroll(width, caret) } else { 0.0 }
	if drag := editor.search_input_drag {
		if focused { scroll = drag.scroll }
	}
	left := x - scroll
	// A prompt's selection runs from its start, as when a query is seeded.
	if focused && editor.prompt_selection_end > 0 {
		start := editor.window.caret_x(text, search_query_size, editor.prompt_selection_start)!
		end := editor.window.caret_x(text, search_query_size, editor.prompt_selection_end)!
		editor.window.fill_rect(editorplatform.Rect{ x: left + start, y: line_top, width: end - start, height: search_query_line_height },
			editor.theme.text_selection)!
	}
	if focused && regex {
		// The regex grammar's bracket pair around the caret, as Zed's
		// matching bracket highlight shows it; an unclosed one alone.
		if pair := regex_bracket_pair(text, editor.prompt_cursor) {
			for bracket in [pair.source, pair.target] {
				if bracket >= text.len { continue }
				from := editor.window.caret_x(text, search_query_size, bracket)!
				to := editor.window.caret_x(text, search_query_size, bracket + 1)!
				editor.window.fill_rect(editorplatform.Rect{ x: left + from, y: line_top, width: to - from, height: search_query_line_height },
					editor.theme.bracket_highlight)!
			}
		}
	}
	text_top := center - search_query_text_top
	if text.len == 0 {
		editor.window.draw_text(&placeholder, left, text_top, search_query_size, editor.theme.text_placeholder)!
	} else if regex && color != editor.theme.error_color {
		// Zed highlights a regex query with its regex grammar.
		colors := editor.regex_query_colors(text)
		defer { drop_owned(colors) }
		editor.window.draw_colored_text(text, left, text_top, search_query_size, color, &colors)!
	} else {
		editor.window.draw_text(text, left, text_top, search_query_size, color)!
	}
	if focused {
		editor.window.fill_rect(editorplatform.Rect{ x: left + caret, y: line_top, width: 2, height: search_query_line_height },
			editor.theme.accent)!
	}
	editor.window.pop_clip()!
}

// The query's line box is centered in the row, and GPUI centers the font's
// ascent and descent in it, which fill its 1.3 line height.
const search_query_text_top = search_query_line_height / 2

// search_field_center is the window point at the middle of the query or
// the replacement, for tests.
pub fn (editor &Editor) search_field_center(replace bool) (f64, f64) {
	layout := editor.search_bar_layout()
	y := if replace { layout.input.y + editor.search_replace_offset() + search_query_height(editor.search_replacement_rows) / 2 } else { layout.center }
	return layout.input.x + layout.input.width / 2, title_bar_band + y
}

// regex_query_colors follows Zed's regex highlights: quantifiers,
// alternation, anchors and `.` as operators, escapes, brackets, and a
// count's digits and comma.
fn (editor &Editor) regex_query_colors(text &string) []editorplatform.TextColor {
	mut colors := []editorplatform.TextColor{}
	operator := editor.theme.syntax_color(.operator)
	escape := editor.theme.syntax_color(.string_escape)
	bracket := editor.theme.syntax_color(.punctuation)
	number := editor.theme.syntax_color(.number)
	keyword := editor.theme.syntax_color(.keyword)
	mut in_class := false
	mut in_count := false
	mut at := 0
	for at < text.len {
		ch := (*text)[at]
		mut end := at + 1
		mut rgb := u32(0)
		if ch == `\\` && at + 1 < text.len {
			end = at + 2
			next := (*text)[at + 1]
			rgb = if next in [`b`, `B`] || (next >= `1` && next <= `9`) { keyword } else { escape }
		} else if in_class {
			if ch == `]` {
				in_class = false
				rgb = bracket
			} else if ch == `-` || (ch == `^` && at > 0 && (*text)[at - 1] == `[`) {
				rgb = operator
			}
		} else if in_count {
			if ch == `}` {
				in_count = false
				rgb = bracket
			} else if ch.is_digit() {
				rgb = number
			} else if ch == `,` {
				rgb = bracket
			}
		} else if ch == `[` {
			in_class = true
			rgb = bracket
		} else if ch == `{` {
			in_count = true
			rgb = bracket
		} else if ch == `(` {
			// Group openers such as (?: and (?< are one bracket token.
			if at + 1 < text.len && (*text)[at + 1] == `?` {
				end = at + 2
				if end < text.len && (*text)[end] in [`:`, `<`, `=`, `!`] { end++ }
			}
			rgb = bracket
		} else if ch in [`)`, `}`] {
			rgb = bracket
		} else if ch in [`*`, `+`, `?`, `|`, `.`, `^`, `$`] {
			rgb = operator
		}
		if rgb != 0 {
			colors << editorplatform.TextColor{ start: at, end: imin(end, text.len), rgb: rgb }
		}
		at = imin(end, text.len)
	}
	return colors
}

// RegexBracketPair is an opening bracket and its closing one, which is past
// the end when the pattern leaves it open.
struct RegexBracketPair {
	source int
	target int
}

// regex_bracket_pair is the innermost of a regex's (), [] and {} pairs
// whose opening is at or before the caret and whose closing ends at or
// after it. A class's brackets hold the rest literally, a count's braces
// pair only around a valid count, and escaped brackets don't pair.
fn regex_bracket_pair(text &string, caret int) ?RegexBracketPair {
	mut pairs := []RegexBracketPair{}
	defer { drop_owned(pairs) }
	mut open := []int{}
	defer { drop_owned(open) }
	mut class_start := -1
	mut at := 0
	for at < text.len {
		ch := (*text)[at]
		if ch == `\\` {
			at += 2
			continue
		}
		if class_start >= 0 {
			if ch == `]` && at > class_start + 1 && !(at == class_start + 2 && (*text)[class_start + 1] == `^`) {
				pairs << RegexBracketPair{ source: class_start, target: at }
				class_start = -1
			}
			at++
			continue
		}
		match ch {
			`[` { class_start = at }
			`(` { open << at }
			`)` {
				if open.len > 0 { pairs << RegexBracketPair{ source: open.pop(), target: at } }
			}
			`{` {
				if end := regex_count_end(text, at) {
					pairs << RegexBracketPair{ source: at, target: end - 1 }
					at = end
					continue
				}
			}
			else {}
		}
		at++
	}
	if class_start >= 0 { pairs << RegexBracketPair{ source: class_start, target: text.len } }
	for index in 0 .. open.len {
		pairs << RegexBracketPair{ source: open[index], target: text.len }
	}
	mut best := ?RegexBracketPair(none)
	mut best_length := 0
	for index in 0 .. pairs.len {
		pair := pairs[index]
		end := imin(pair.target + 1, text.len)
		if pair.source > caret || end < caret { continue }
		if best == none || end - pair.source < best_length {
			best = pair
			best_length = end - pair.source
		}
	}
	return best
}

// regex_count_end is the index after a {n}, {n,} or {n,m} count at `{`.
fn regex_count_end(text &string, brace int) ?int {
	mut at := brace + 1
	if at >= text.len || !(*text)[at].is_digit() { return none }
	for at < text.len && (*text)[at].is_digit() { at++ }
	if at < text.len && (*text)[at] == `,` {
		at++
		for at < text.len && (*text)[at].is_digit() { at++ }
	}
	if at >= text.len || (*text)[at] != `}` { return none }
	return at + 1
}
