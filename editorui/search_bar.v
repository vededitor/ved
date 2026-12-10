// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

import editorapp

// On macOS, Find opens Zed's buffer search bar: a second toolbar row, 6
// points below the breadcrumbs and 32 points tall. It selects the match at
// or after the cursor as the query changes, and Enter and Shift+Enter move
// between matches.
const search_bar_height = 38.0
// The replace row adds a second 32-point row, 8 points below the first.
const search_replace_height = 40.0
// An invalid regex adds Zed's error label under the query: 8 points below
// it, less its -4 top margin, a 19.5-point small label.
const search_error_height = 23.5

fn (editor &Editor) search_bar_shown() bool {
	$if macos {
		return editor.prompt == .find
	} $else {
		return false
	}
}

// search_bar_extent is the height the search bar adds to the toolbar.
fn (editor &Editor) search_bar_extent() f64 {
	if !editor.search_bar_shown() { return 0 }
	return search_bar_height + editor.search_query_extra() + editor.search_error_extent()
		+ if editor.search_replace { search_replace_height } else { 0.0 }
}

// search_replace_offset is how far the replace row sits below the query.
fn (editor &Editor) search_replace_offset() f64 {
	return search_replace_height + editor.search_query_extra() + editor.search_error_extent()
}

// Zed's query grows a row at a time, up to 4, inside 5 points of padding
// and its border, past the input's 32-point minimum.
const search_query_row_height = 18.0
const search_query_max_rows = 4

fn search_query_height(rows int) f64 {
	return fmax(32, 10 + search_query_row_height * f64(rows))
}

// search_query_extra is how much taller than one row the query's input is.
fn (editor &Editor) search_query_extra() f64 {
	return search_query_height(editor.search_query_rows) - 32
}

fn (editor &Editor) search_error_extent() f64 {
	message := editor.search_query_error()
	defer { drop_owned(message) }
	return if message.len > 0 { search_error_height } else { 0.0 }
}

// search_text is the search bar's query, for tests.
pub fn (editor &Editor) search_text() string { return editor.search_bar_query() }

// search_match_count is the number of the search bar's matches, for tests.
pub fn (mut editor Editor) search_match_count() int {
	editor.prepare_search_bar_matches()
	return editor.tabs[editor.active_tab].search_highlights.count()
}

// search_query_row_count is how many rows the query's input shows, for
// tests.
pub fn (editor &Editor) search_query_row_count() int { return editor.search_query_rows }

// search_error is the search bar's query error, for tests.
pub fn (editor &Editor) search_error() string { return editor.search_query_error() }

// search_query_error is Zed's message for a regex query that doesn't
// parse, or ''.
fn (editor &Editor) search_query_error() string {
	if !editor.search_bar_shown() || !editor.tabs[editor.active_tab].search_options.regex { return ''.to_owned() }
	query := editor.search_bar_query()
	defer { drop_owned(query) }
	return editorapp.regex_parse_error(&query)
}

// The prompt edits the field with the keyboard; the other one's text waits.
fn (editor &Editor) search_bar_query() string {
	return if editor.search_in_replace { editor.search_bar_other.clone() } else { editor.prompt_text.clone() }
}

fn (editor &Editor) search_bar_replacement() string {
	return if editor.search_in_replace { editor.prompt_text.clone() } else { editor.search_bar_other.clone() }
}

// focus_search_field gives the keyboard to the query or the replacement,
// with the caret at its end.
fn (mut editor Editor) focus_search_field(replace bool) {
	if editor.search_in_replace != replace {
		text := editor.prompt_text
		editor.prompt_text = editor.search_bar_other
		editor.search_bar_other = text
		editor.search_in_replace = replace
	}
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selection_end = 0
	editor.needs_redraw = true
}

// search_seed is the query Find starts with. Zed seeds it from the cursor
// (seed_search_query_from_cursor is "always"), escaped for a regex query,
// or keeps the last query.
fn (editor &Editor) search_seed() string {
	active := editor.active_tab
	// Zed's buffer search takes a selection over several lines; zed.v's
	// prompts on other platforms keep to one.
	seed := editor.cursor_search_seed($if macos { true } $else { false })
	if seed.len == 0 { return editor.tabs[active].search_query.clone() }
	if editor.tabs[active].search_options.regex { return editorapp.regex_escape(seed) }
	return seed
}

// cursor_search_seed is Zed's query suggestion: a one-line selection, or
// else the word at the caret, or ''.
fn (editor &Editor) cursor_search_seed(multiline bool) string {
	document := &editor.tabs[editor.active_tab].document
	selected := document.selected_text()
	defer { drop_owned(selected) }
	if selected.len > 0 {
		return if selected.contains('\n') && !multiline { ''.to_owned() } else { selected.clone() }
	}
	word := editor.surrounding_word(document.cursor)
	text := document.text_range(word.start, word.end)
	defer { drop_owned(text) }
	runes := text.runes()
	defer { drop_owned(runes) }
	if runes.len > 0 && char_rank(runes[0]) == 2 { return text.clone() }
	return ''.to_owned()
}

// open_search_bar opens Find, with the replace row for Replace. As Zed's
// Deploy does, a seeded query sends the keyboard to the replacement.
fn (mut editor Editor) open_search_bar(initial string, replace bool) {
	seeded := initial.len > 0
	editor.begin_prompt(.find, initial)
	editor.search_replace = replace
	editor.search_in_replace = false
	editor.search_bar_other = editor.tabs[editor.active_tab].replacement.clone()
	if replace && seeded { editor.focus_search_field(true) }
	editor.select_closest_search_match()
	if seeded { editor.add_search_history() }
}

const search_history_limit = 50

// add_search_history keeps a query the bar searched for, as Zed's
// SearchHistory does with ReplacePreviousIfContains: a query that extends
// the newest replaces it, so typing a word keeps one entry. A query that
// doesn't parse isn't searched for, and isn't kept.
fn (mut editor Editor) add_search_history() {
	query := editor.search_bar_query()
	if query.len == 0 {
		drop_owned(query)
		return
	}
	message := editor.search_query_error()
	defer { drop_owned(message) }
	if message.len > 0 {
		drop_owned(query)
		return
	}
	editor.search_history_draft = none
	if editor.search_history.len > 0 && query.contains(editor.search_history.last()) {
		editor.search_history[editor.search_history.len - 1] = query
	} else {
		if editor.search_history.len >= search_history_limit { editor.search_history.delete(0) }
		editor.search_history << query
	}
	editor.search_history_selection = editor.search_history.len - 1
}

// search_history_navigates reports whether Up or Down steps through the
// history, as Zed's should_navigate_history decides: always for a query
// of one line, and for one of several only from its start or its end.
fn (editor &Editor) search_history_navigates(up bool) bool {
	if !editor.prompt_text.contains('\n') { return true }
	offset := if editor.prompt_selection_end > 0 { editor.prompt_selection_end } else { editor.prompt_cursor }
	return if up { offset == 0 } else { offset == editor.prompt_text.len }
}

// step_search_history recalls the previous or the next query, keeping what
// was typed as a draft that Down past the newest brings back.
fn (mut editor Editor) step_search_history(up bool) {
	current := editor.prompt_text.clone()
	defer { drop_owned(current) }
	selection := editor.search_history_selection
	mut target := ''
	if up {
		if current.len == 0 && selection >= 0 && selection < editor.search_history.len {
			target = editor.search_history[selection].clone()
		} else {
			if selection < 0 || selection >= editor.search_history.len || editor.search_history[selection] != current {
				editor.search_history_draft = current.clone()
			}
			previous := if selection >= 0 { selection - 1 } else { editor.search_history.len - 1 }
			if previous < 0 || previous >= editor.search_history.len { return }
			editor.search_history_selection = previous
			target = editor.search_history[previous].clone()
		}
	} else {
		if selection >= 0 && selection + 1 < editor.search_history.len {
			editor.search_history_selection = selection + 1
			target = editor.search_history[selection + 1].clone()
		} else if draft := editor.search_history_draft {
			editor.search_history_draft = none
			target = draft.clone()
		} else {
			return
		}
	}
	editor.prompt_text = target
	editor.prompt_cursor = editor.prompt_text.len
	editor.prompt_selection_start = 0
	editor.prompt_selection_end = 0
	editor.select_closest_search_match()
	editor.needs_redraw = true
}

// toggle_search_replace shows the replace row with the keyboard in it, or
// hides it and returns the keyboard to the query.
fn (mut editor Editor) toggle_search_replace() {
	if editor.search_replace {
		editor.focus_search_field(false)
		editor.search_replace = false
	} else {
		editor.search_replace = true
		editor.focus_search_field(true)
	}
	editor.needs_redraw = true
}

// save_search_bar_fields keeps the query for Find Next and the replacement.
fn (mut editor Editor) save_search_bar_fields() {
	active := editor.active_tab
	editor.tabs[active].search_query = editor.search_bar_query()
	editor.tabs[active].replacement = editor.search_bar_replacement()
}

// replace_search_match replaces the active match and selects the next, or
// replaces every match, as Zed's ReplaceNext and ReplaceAll do.
fn (mut editor Editor) replace_search_match(all bool) {
	active := editor.active_tab
	query := editor.search_bar_query()
	replacement := editor.search_bar_replacement()
	defer {
		drop_owned(query)
		drop_owned(replacement)
	}
	options := editor.tabs[active].search_options
	if editor.tabs[active].search_within_on && editor.tabs[active].search_highlights.within().len > 0 {
		editor.replace_search_matches_within(all, &query, &replacement)
		editor.changed()
		return
	}
	if all {
		editor.tabs[active].document.replace_all(&query, &replacement, options) or { editor.report(err.msg()) }
	} else {
		if editor.search_bar_active_index() < 0 { return }
		editor.tabs[active].document.replace_next(&query, &replacement, options) or { editor.report(err.msg()) }
	}
	editor.changed()
}

// replace_search_matches_within replaces the active match, or every match,
// inside the ranges Toggle Search Selection searches, which then cover
// the replacements.
fn (mut editor Editor) replace_search_matches_within(all bool, query &string, replacement &string) {
	index := editor.search_bar_active_index()
	if index < 0 { return }
	active := editor.active_tab
	mut ranges := if all {
		editor.tabs[active].search_highlights.all()
	} else {
		[editor.tabs[active].search_highlights.range(index)]
	}
	defer { drop_owned(ranges) }
	options := editor.tabs[active].search_options
	mut texts := []string{}
	mut lengths := []int{}
	defer {
		drop_owned(texts)
		drop_owned(lengths)
	}
	for range in ranges {
		text := editor.tabs[active].document.replacement_for(range, query, replacement, options)
		lengths << text.len
		texts << text
	}
	editor.tabs[active].document.replace_ranges(&ranges, &texts) or {
		editor.report(err.msg())
		return
	}
	editor.tabs[active].search_highlights.shift_within(&ranges, &lengths)
	if !all {
		// The next match after the replacement becomes active.
		after := ranges[0].start + lengths[0]
		editor.tabs[active].document.select_range(after, after)
		editor.select_closest_search_match()
	}
}

// prepare_search_bar_matches finds the matches of the bar's query.
fn (mut editor Editor) prepare_search_bar_matches() {
	active := editor.active_tab
	query := editor.search_bar_query()
	editor.tabs[active].search_highlights.prepare(&editor.tabs[active].document, &query, editor.tabs[active].search_options)
	drop_owned(query)
}

// search_bar_active_index is the match Zed's bar counts and highlights as
// active: the one at or after the cursor, or -1.
fn (mut editor Editor) search_bar_active_index() int {
	editor.prepare_search_bar_matches()
	active := editor.active_tab
	return editor.tabs[active].search_highlights.active_index(editor.tabs[active].document.cursor)
}

// select_closest_search_match selects the active match after the query
// changes, as Zed's search with select_closest_match does.
fn (mut editor Editor) select_closest_search_match() {
	index := editor.search_bar_active_index()
	if index >= 0 { editor.select_search_match(index) }
}

// select_adjacent_search_match moves from the active match to the next or
// the previous one, wrapping around.
fn (mut editor Editor) select_adjacent_search_match(backwards bool) {
	index := editor.search_bar_active_index()
	if index < 0 { return }
	count := editor.tabs[editor.active_tab].search_highlights.count()
	editor.select_search_match(if backwards { (index + count - 1) % count } else { (index + 1) % count })
}

fn (mut editor Editor) select_search_match(index int) {
	active := editor.active_tab
	found := editor.tabs[active].search_highlights.range(index)
	editor.tabs[active].document.select_range(found.start, found.end)
	editor.changed()
}

// toggle_search_selection turns Zed's Toggle Search Selection (Alt+Cmd+L,
// or the bar's button) on or off: on, the bar searches only within the
// selections then, or the ranges it searched last without one.
fn (mut editor Editor) toggle_search_selection() {
	active := editor.active_tab
	if editor.tabs[active].search_within_on {
		editor.clear_search_selection()
	} else {
		mut ranges := []editorapp.SelectionRange{}
		for selection in editor.tabs[active].document.selections() {
			range := selection.range()
			if range.end > range.start { ranges << range }
		}
		if ranges.len == 0 { ranges = editor.tabs[active].search_within_previous.clone() }
		editor.tabs[active].search_within_on = true
		editor.tabs[active].search_highlights.set_within(ranges)
	}
	editor.needs_redraw = true
}

// clear_search_selection turns Toggle Search Selection off, keeping its
// ranges for the next time, as Zed does when the bar closes.
fn (mut editor Editor) clear_search_selection() {
	active := editor.active_tab
	if !editor.tabs[active].search_within_on { return }
	editor.tabs[active].search_within_previous = editor.tabs[active].search_highlights.within()
	editor.tabs[active].search_within_on = false
	editor.tabs[active].search_highlights.set_within([]editorapp.SelectionRange{})
}

// select_all_search_matches selects every match, the last one newest, and
// gives the editor the keyboard, as Zed's Select All Matches (Alt+Enter or
// the bar's button) does. zed.v closes the bar for the editor, keeping its
// fields.
fn (mut editor Editor) select_all_search_matches() {
	if editor.search_bar_active_index() < 0 { return }
	active := editor.active_tab
	count := editor.tabs[active].search_highlights.count()
	mut all := []editorapp.SelectionState{cap: count}
	for index in 0 .. count {
		found := editor.tabs[active].search_highlights.range(index)
		all << editorapp.SelectionState{ anchor: found.start, cursor: found.end, id: index }
	}
	editor.tabs[active].document.set_selections(&all)
	drop_owned(all)
	editor.cancel_prompt()
	editor.changed()
}

// cycle_search_field moves the keyboard like Zed's Tab and Shift+Tab in the
// bar: from the query to the replacement, when shown, and on to the editor.
// zed.v has no editor focus with the bar open, so leaving the fields closes
// the bar, keeping both texts.
fn (mut editor Editor) cycle_search_field(backwards bool) {
	fields := if editor.search_replace { 2 } else { 1 }
	current := if editor.search_in_replace { 1 } else { 0 }
	next := if backwards { current - 1 } else { current + 1 }
	if next < 0 || next >= fields {
		editor.cancel_prompt()
		return
	}
	editor.focus_search_field(next == 1)
}
