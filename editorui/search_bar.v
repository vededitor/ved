// SPDX-License-Identifier: GPL-3.0-or-later
module editorui

// On macOS, Find opens Zed's buffer search bar: a second toolbar row, 6
// points below the breadcrumbs and 32 points tall. It selects the match at
// or after the cursor as the query changes, and Enter and Shift+Enter move
// between matches.
const search_bar_height = 38.0

fn (editor &Editor) search_bar_shown() bool {
	$if macos {
		return editor.prompt == .find
	} $else {
		return false
	}
}

// prepare_search_bar_matches finds the matches of the bar's query.
fn (mut editor Editor) prepare_search_bar_matches() {
	active := editor.active_tab
	query := editor.prompt_text.clone()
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
