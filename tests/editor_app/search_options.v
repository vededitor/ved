// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

const find_step_modifier = $if macos { platform.mod_super } $else { platform.mod_control }

// confirm_find closes Find on its match. The modal prompt selects it with
// Enter; Zed's search bar on macOS selects it while typing, and Enter would
// move on to the next match, so Escape closes it.
fn confirm_find(mut editor editorui.Editor) {
	key := $if macos { platform.key_escape } $else { platform.key_enter }
	send(mut editor, key, 0, ''.to_owned())
}

fn check_search_options() ! {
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

	send(mut editor, platform.key_tab, toggle, ''.to_owned())
	send(mut editor, `h`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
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
	send(mut editor, platform.key_enter, 0, ''.to_owned())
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

// Zed's buffer search bar on macOS selects the closest match as the query
// changes; Enter and Shift+Enter move between matches with the bar open,
// and the editor's shortcuts close it, keeping the query.
fn check_search_bar() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
	send(mut editor, 0, 0, 'cat dog cat dog cat'.to_owned())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'cat'.to_owned())
	assert editor.prompt == .find && editor.document().selected_text() == 'cat' && editor.document().anchor == 0
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .find && editor.document().anchor == 8
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().anchor == 0
	send(mut editor, platform.key_enter, platform.mod_shift, ''.to_owned())
	assert editor.prompt == .find && editor.document().anchor == 16
	editor.frame()!
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().anchor == 16
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().anchor == 0

	send(mut editor, `f`, platform.mod_control, ''.to_owned())
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'dog'.to_owned())
	assert editor.document().selected_text() == 'dog' && editor.document().anchor == 4
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.prompt == .none && editor.document().anchor == 12
	println('editor integration: the macOS search bar selects and steps through matches, and shortcuts close it')
}
