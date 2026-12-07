// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn check_line_edit_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	send(mut editor, 0, 0, 'first\ncafé\nlast'.to_owned())
	send(mut editor, platform.key_up, 0, ''.to_owned())
	send(mut editor, platform.key_up, platform.mod_alt, ''.to_owned())
	assert editor.document().text() == 'café\nfirst\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 4 }
	send(mut editor, platform.key_down, platform.mod_alt | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'café\ncafé\nfirst\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 4 }
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'café\nfirst\nlast'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first\ncafé\nlast'
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send(mut editor, `j`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first café\nlast' && editor.document().cursor == 'first'.len
	send(mut editor, `k`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'last' && editor.document().cursor == 'last'.len
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first café\nlast' && editor.document().cursor == 'first'.len
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first\ncafé\nlast'

	send(mut editor, platform.key_home, platform.mod_control, '')
	open_command_palette(mut editor, 'sort lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'café\nfirst\nlast'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'first\ncafé\nlast'
	send(mut editor, platform.key_end, platform.mod_control, '')
	send(mut editor, 0, 0, '\nfirst')
	open_command_palette(mut editor, 'remove duplicate lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\ncafé\nlast'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 0, column: 5 }
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'first\ncafé\nlast\nfirst'
	println('editor integration: line editing commands, duplicate removal, caret tracking, and undo passed')
}

fn check_select_line() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(260, 280)!, 260, 280)!
	control := platform.mod_control
	line := 'café '.repeat(18)
	text := line + '\n\nlast'
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	send(mut editor, `z`, control | platform.mod_alt, '')
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor > 0 && editor.document().position(editor.document().cursor).row == 0

	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == line + '\n'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == line + '\n\n'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text

	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	open_command_palette(mut editor, 'select line')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'last'
	assert editor.document().cursor < editor.document().anchor
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == '\nlast'
	send(mut editor, `i`, control, '')
	assert editor.document().selected_text() == text && editor.document().cursor == 0
	assert editor.document().text() == text && editor.document().revision() == revision
	send(mut editor, `z`, control, '')
	assert editor.document().text() == ''
	println('editor integration: Select Line expands across wrapped and blank lines in both directions and preserves undo')
}

fn check_cut_line_without_clipboard() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	control := platform.mod_control
	text := 'first\nsecond'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, control, '')
	revision := editor.document().revision()
	send(mut editor, `x`, control, '')
	assert editor.status.contains('OS clipboard')
	assert editor.document().text() == text && editor.document().revision() == revision
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	println('editor integration: a failed clipboard write preserves the line and caret')
}
