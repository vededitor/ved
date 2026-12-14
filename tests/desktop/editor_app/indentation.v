// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

fn check_editor_indentation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	check_tab_stops(mut editor.window, 16)!
	check_tab_stops(mut editor.window, 19)!
	editor.handle_event(&platform.Event{ kind: .resize, width: 481, height: 320 })!
	check_tab_stops(mut editor.window, 19)!
	send(mut editor, 0, 0, '    first'.to_owned())
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	send(mut editor, 0, 0, 'second'.to_owned())
	assert editor.document().text() == '    first\n    second'

	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_tab, 0, ''.to_owned())
	assert editor.document().text() == '        first\n        second'
	assert editor.document().has_selection()
	send(mut editor, platform.key_tab, platform.mod_shift, ''.to_owned())
	assert editor.document().text() == '    first\n    second'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '        first\n        second'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '    first\n    second'
	send(mut editor, platform.key_end, 0, ''.to_owned())
	// A file indented with spaces gets Zed's soft tab: spaces to the next stop.
	send(mut editor, platform.key_tab, 0, ''.to_owned())
	assert editor.document().text() == '    first\n    second  '
	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	send_bracket(mut editor, '{'.to_owned())!
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == '{\n\t\n}'
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 1, column: 1 }
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '{}' && editor.document().cursor == 1
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	assert editor.document().text() == ''
	println('editor integration: automatic indentation, bracket splitting, Tab, Shift+Tab, and grouped selection undo passed')

	text := ' \t  café\n \t \nlast'
	send(mut editor, 0, 0, text.clone())
	revision := editor.document().revision()
	control := platform.mod_control
	shift := platform.mod_shift
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_home, shift, '')
	assert editor.document().cursor == 4 && editor.document().selected_text() == 'café'
	send(mut editor, platform.key_home, shift, '')
	assert editor.document().cursor == 0 && editor.document().selected_text() == ' \t  café'
	send(mut editor, platform.key_home, 0, '')
	assert editor.document().cursor == 4 && !editor.document().has_selection()
	send(mut editor, platform.key_home, 0, '')
	assert editor.document().cursor == 0
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 3 })
	send(mut editor, platform.key_home, 0, '')
	assert editor.document().cursor == 0
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	send(mut editor, platform.key_home, 0, '')
	assert editor.document().cursor == editor.document().line_start(1)
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: Home and Shift+Home toggle indentation, handle blank lines, and preserve undo history')
}

fn check_indentation_backspace() ! {
	original := ' \t  café\n'
	document := editorapp.new_document(original.clone())!
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 5 })
	send(mut editor, platform.key_backspace, 0, '')
	assert editor.document().text() == ' \tcafé\n' && editor.document().cursor == 2
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original && editor.document().cursor == 4
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, platform.key_backspace, 0, '')
	assert editor.document().text() == 'café\n' && editor.document().cursor == 0
	println('editor integration: Backspace removes leading whitespace to the previous visual tab stop')
}

fn check_line_indentation_commands() ! {
	original := '  café\n\t🙂\nlast'
	mut document := editorapp.new_document(original.clone())!
	document.select_range(document.line_start(2), 2)
	mut editor := editorui.new_editor(document, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	send(mut editor, `]`, control, '')
	assert editor.document().text() == '      café\n\t\t🙂\nlast'
	assert editor.document().cursor == 6 && editor.document().anchor == editor.document().line_start(2)
	open_command_palette(mut editor, 'Outdent Lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == original
	assert editor.document().cursor == 2 && editor.document().anchor == editor.document().line_start(2)
	send(mut editor, `z`, control, '')
	assert editor.document().text() == '      café\n\t\t🙂\nlast'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original

	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	caret := editor.document().cursor
	open_command_palette(mut editor, 'Indent Lines')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == '  café\n\t🙂\n    last'
	assert editor.document().cursor == caret + 4 && !editor.document().has_selection()
	send(mut editor, `[`, control, '')
	assert editor.document().text() == original && editor.document().cursor == caret
	println('editor integration: line indentation shortcuts and palette preserve the caret and backward selections')
}

fn check_tab_stops(mut window platform.Window, size f64) ! {
	tabbed := ' \t\tend'
	spaced := '        end'
	tab_x := window.caret_x(&tabbed, size, 3)!
	space_x := window.caret_x(&spaced, size, 8)!
	assert tab_x >= space_x - 0.1 && tab_x <= space_x + 0.1
}
