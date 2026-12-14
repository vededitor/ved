// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

const find_step_modifier = $if macos { platform.mod_super } $else { platform.mod_control }

// confirm_find closes Find on its match. The modal prompt selects it with
// Enter; Zed's search bar on macOS selects it while typing, and Enter would
// move on to the next match, so Escape closes it.
fn confirm_replace_query(mut editor editorui.Editor) {
	// The modal Replace confirms its query with Enter; Zed's search bar
	// gives a seeded query's replacement the keyboard at once.
	$if !macos { send(mut editor, platform.key_enter, 0, ''.to_owned()) }
}

fn confirm_find(mut editor editorui.Editor) {
	key := $if macos { platform.key_escape } $else { platform.key_enter }
	send(mut editor, key, 0, ''.to_owned())
}

fn check_replace_all_selections() ! {
	// Only the Kelvin signs need editing. Keep a reversed primary selection
	// and a caret between the changed matches.
	text := 'k K k K'
	mut doc := editorapp.new_document(text.clone())!
	before := [
		editorapp.SelectionState{ anchor: 5, cursor: 2, id: 4 },
		editorapp.SelectionState{ anchor: 6, cursor: 6, id: 1 },
		editorapp.SelectionState{ anchor: 8, cursor: 11, id: 2 },
	]
	doc.set_selections(&before)
	query := 'k'
	options := editorapp.SearchOptions{ ignore_case: true }
	assert doc.replace_all(&query, &query, options)! == 4
	assert doc.text() == 'k k k k'
	after := doc.selections()
	assert after.map(it.anchor) == [3, 4, 6]
	assert after.map(it.cursor) == [2, 4, 7]
	assert doc.cursor == 2 && doc.anchor == 3
	assert doc.replace_all(&query, &query, options)! == 4
	assert doc.undo() && doc.text() == text && doc.selections() == before
	assert doc.redo() && doc.text() == 'k k k k' && doc.selections() == after

	// Deleting adjacent matches merges the resulting carets, but undo
	// must recover both original ranges.
	mut adjacent := editorapp.new_document('kk')!
	adjacent.select_range(0, 1)
	adjacent.add_selection(1, 2)
	ranges := adjacent.selections()
	empty := ''
	assert adjacent.replace_all(&query, &empty)! == 2
	assert adjacent.len() == 0 && adjacent.selection_count() == 1
	assert adjacent.undo() && adjacent.selections() == ranges
	assert adjacent.redo() && adjacent.len() == 0 && adjacent.selection_count() == 1
}

fn check_replace_next_selections() ! {
	mut doc := editorapp.new_document('cat dog cat')!
	before := [
		editorapp.SelectionState{ anchor: 3, cursor: 0, id: 1 },
		editorapp.SelectionState{ anchor: 5, cursor: 5, id: 2 },
	]
	doc.set_selections(&before)
	query := 'cat'
	replacement := '茶'
	assert doc.replace_next(&query, &replacement)!
	assert doc.text() == 'cat dog 茶' && doc.selected_text() == 'cat'
	after := doc.selections()
	assert after.len == 1 && doc.anchor == 0
	// A no-op replacement advances without adding a text transaction.
	assert doc.replace_next(&query, &query)!
	assert doc.undo() && doc.text() == 'cat dog cat' && doc.selections() == before
	assert doc.redo() && doc.text() == 'cat dog 茶' && doc.selections() == after
	assert doc.replace_next(&query, &replacement)!
	assert doc.text() == '茶 dog 茶' && doc.cursor == 3 && !doc.has_selection()
	assert doc.undo() && doc.selections() == after
	assert doc.redo() && doc.cursor == 3 && !doc.has_selection()
}

fn check_search_scope_history() ! {
	mut doc := editorapp.new_document('cat cat cat cat')!
	doc.set_selections(&[
		editorapp.SelectionState{ anchor: 7, cursor: 4, id: 1 },
		editorapp.SelectionState{ anchor: 12, cursor: 15, id: 2 },
	])
	mut highlights := editorapp.SearchHighlights{}
	highlights.search_selection(&doc)
	query := 'cat'
	replacement := 'kittens'
	highlights.prepare(&doc, &query, editorapp.SearchOptions{})
	assert highlights.count() == 2
	doc.replace_match(highlights.range(0), &query, &replacement, editorapp.SearchOptions{}, mut highlights)!
	assert highlights.count() == 1 && highlights.range(0).start == 16
	highlights.clear_selection_scope()
	assert doc.undo()
	doc.select_range(0, 0)
	highlights.search_selection(&doc)
	highlights.prepare(&doc, &query, editorapp.SearchOptions{})
	assert highlights.count() == 2 && highlights.range(0).start == 4 && highlights.range(1).start == 12
	assert doc.redo()
	highlights.prepare(&doc, &replacement, editorapp.SearchOptions{})
	assert highlights.count() == 1 && highlights.range(0).start == 4
	doc.select_range(0, 0)
	doc.insert('茶 ')!
	highlights.prepare(&doc, &query, editorapp.SearchOptions{})
	assert highlights.count() == 1 && highlights.range(0).start == 20
}

fn check_scoped_replace_advance() ! {
	mut doc := editorapp.new_document('cat catcatcat cat')!
	doc.select_range(4, 13)
	mut highlights := editorapp.SearchHighlights{}
	highlights.search_selection(&doc)
	query := 'cat'
	replacement := 'bobcat'
	options := editorapp.SearchOptions{}
	highlights.prepare(&doc, &query, options)
	// The replacement ends in a match immediately before the next one.
	doc.replace_match(highlights.range(0), &query, &replacement, options, mut highlights)!
	assert doc.anchor == 10 && doc.cursor == 13
	doc.replace_match(highlights.range(1), &query, &query, options, mut highlights)!
	assert doc.anchor == 13 && doc.cursor == 16
	// Removing the last match wraps to the first one inside the scope.
	empty := ''
	doc.replace_match(highlights.range(2), &query, &empty, options, mut highlights)!
	assert doc.text() == 'cat bobcatcat cat' && doc.anchor == 7 && doc.cursor == 10
	assert doc.undo() && doc.anchor == 13 && doc.cursor == 16
	assert doc.redo() && doc.anchor == 7 && doc.cursor == 10
}

fn check_unchanged_replacements() ! {
	mut doc := editorapp.new_document('a cat\ncat')!
	doc.select_range(4, 3)
	before := doc.selections()
	ranges := [
		editorapp.SelectionRange{ start: 0, end: 1 },
		editorapp.SelectionRange{ start: 2, end: 5 },
	]
	// A selection inside an unchanged match only moves by the edit before it.
	doc.replace_ranges(&ranges, &['tea', 'cat'])!
	assert doc.text() == 'tea cat\ncat' && doc.anchor == 6 && doc.cursor == 5
	assert doc.undo() && doc.selections() == before
	revision := doc.revision()
	doc.replace_ranges(&ranges, &['a', 'cat'])!
	lf := '\n'
	crlf := '\r\n'
	assert doc.replace_all(&lf, &crlf)! == 1
	assert doc.revision() == revision && doc.selections() == before
	assert doc.redo() && doc.text() == 'tea cat\ncat'
}

fn check_search_options() ! {
	check_unchanged_replacements()!
	check_scoped_replace_advance()!
	check_search_scope_history()!
	check_replace_next_selections()!
	check_replace_all_selections()!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	text := 'cat scatter cat_cat cat'
	toggle := platform.mod_control | platform.mod_shift
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	editor.frame()!
	send(mut editor, `w`, toggle, ''.to_owned())
	editor.frame()!
	$if macos {
		assert editor.prompt == .find && editor.document().selected_text() == 'cat' && editor.document().anchor == 0
	} $else {
		assert editor.prompt == .find && editor.document().cursor == 0 && !editor.document().has_selection()
	}
	confirm_find(mut editor)
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == 0
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == text.len - 3
	send(mut editor, `g`, find_step_modifier | platform.mod_shift, ''.to_owned())
	assert editor.document().anchor == 0

	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'scatter'.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	confirm_find(mut editor)
	assert editor.document().selected_text() == 'cat' && editor.document().anchor == 1

	previous_tab(mut editor)
	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	confirm_replace_query(mut editor)
	send(mut editor, 0, 0, 'dog'.to_owned())
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'dog scatter cat_cat dog'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == text
	println('editor integration: whole-word find, match preview, tab options, and replace passed')
}

fn check_case_insensitive_search() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	text := 'Straße STRASSE Straßen'
	toggle := platform.mod_control | platform.mod_shift
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'strasse'.to_owned())
	editor.frame()!
	// Search is case-insensitive by default, as in Zed.
	send(mut editor, `w`, toggle, ''.to_owned())
	editor.frame()!
	$if macos {
		assert editor.document().selected_text() == 'Straße'
	} $else {
		assert editor.document().cursor == 0 && !editor.document().has_selection()
	}
	confirm_find(mut editor)
	assert editor.document().selected_text() == 'Straße'
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().selected_text() == 'STRASSE'
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().selected_text() == 'Straße'

	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	confirm_replace_query(mut editor)
	send(mut editor, 0, 0, 'road'.to_owned())
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'road road Straßen'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == text
	println('editor integration: Match Case, Unicode fold ranges, Whole Word, and replace passed')
}

fn check_use_selection_for_find() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	line := 'prefix cafe\u0301!'
	text := line + '\nCAFE\u0301 again\ncafe\u0301 again\n' + line + '\n'
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	control := platform.mod_control
	shift := platform.mod_shift
	send(mut editor, `f`, control, '')
	send(mut editor, platform.key_escape, 0, '')
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 13 })
	cursor := editor.document().cursor
	assert cursor == line.len - 1
	send(mut editor, `e`, control, '')
	assert editor.prompt == .none && editor.document().cursor == cursor && !editor.document().has_selection()
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.document().selected_text() == 'CAFE\u0301'
	assert editor.document().anchor == editor.document().line_start(1)
	send(mut editor, `g`, find_step_modifier | shift, '')
	assert editor.document().selected_text() == 'cafe\u0301'
	assert editor.document().anchor == 'prefix '.len

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 12 })
	open_command_palette(mut editor, 'select word')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == 'cafe\u0301'
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
	send(mut editor, platform.key_end, shift, '')
	open_command_palette(mut editor, 'use selection for find')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == line && editor.document().anchor == 0
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.document().selected_text() == line && editor.document().anchor == editor.document().line_start(3)

	send(mut editor, `a`, control, '')
	send(mut editor, `e`, control, '')
	assert editor.status.contains('single line') && editor.document().selected_text() == text
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.document().selected_text() == line && editor.document().anchor == 0
	send(mut editor, platform.key_end, control, '')
	send(mut editor, `e`, control, '')
	assert editor.status.contains('place the caret at a word')
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: word selection and Find query seeding preserve caret, options, and undo history')
}

fn check_selection_occurrence() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	text := 'Straße\nfruit\nSTRASSE\nfruit\nStraße\nfruit\nStraßen\nunique\n'
	control := platform.mod_control
	shift := platform.mod_shift
	occurrence := control | platform.mod_alt
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	send(mut editor, platform.key_home, control, '')
	send(mut editor, `f`, control, '')
	send(mut editor, 0, 0, 'fruit'.to_owned())
	send(mut editor, `w`, control | shift, '')
	confirm_find(mut editor)
	assert editor.document().selected_text() == 'fruit'

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
	send(mut editor, `g`, occurrence, '')
	assert editor.document().selected_text() == 'Straße' && editor.document().anchor == 0
	send(mut editor, `g`, occurrence, '')
	assert editor.document().selected_text() == 'STRASSE' && editor.document().anchor == editor.document().line_start(2)
	send(mut editor, `g`, occurrence | shift, '')
	assert editor.document().anchor == 0
	send(mut editor, `g`, occurrence | shift, '')
	assert editor.document().anchor == editor.document().line_start(4)
	send(mut editor, `g`, occurrence, '')
	assert editor.document().anchor == 0

	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 6 })
	send(mut editor, platform.key_home, shift, '')
	send(mut editor, platform.key_up, shift, '')
	assert editor.document().selected_text() == 'Straße\nfruit' && editor.document().cursor == 0
	open_command_palette(mut editor, 'find next occurrence of selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'STRASSE\nfruit'
	assert editor.document().cursor == editor.document().line_start(2) && editor.document().anchor == editor.document().line_end(3)
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.document().selected_text() == 'fruit' && editor.document().anchor == editor.document().line_start(5)

	editor.go_to_location(editorapp.FileLocation{ line: 8, column: 1 })
	send(mut editor, `g`, occurrence, '')
	send(mut editor, `g`, occurrence, '')
	assert editor.status.contains('No other occurrence') && editor.document().selected_text() == 'unique'
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: selection occurrence navigation wraps, preserves direction, and uses the tab search options')
}
