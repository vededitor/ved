// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn send_bracket(mut editor editorui.Editor, text string) ! {
	editor.handle_event(&platform.Event{ kind: .key_down, text: text, direct_text: true })!
}

fn check_bracket_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	send_bracket(mut editor, '('.to_owned())!
	assert editor.document().text() == '()' && editor.document().cursor == 1
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == ''
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == '()' && editor.document().cursor == 1
	send_bracket(mut editor, '['.to_owned())!
	assert editor.document().text() == '([])' && editor.document().cursor == 2
	send(mut editor, 0, 0, 'café'.to_owned())
	send_bracket(mut editor, ']'.to_owned())!
	assert editor.document().text() == '([café])' && editor.document().cursor == '([café]'.len
	send_bracket(mut editor, ')'.to_owned())!
	assert editor.document().text() == '([café])' && editor.document().cursor == editor.document().len()
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '([])'

	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	send_bracket(mut editor, '{'.to_owned())!
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	assert editor.document().text() == ''
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '{}' && editor.document().cursor == 1
	send(mut editor, platform.key_backspace, 0, ''.to_owned())
	assert editor.document().text() == ''
	// A later literal closer at the same byte offset belongs to a new edit.
	send_bracket(mut editor, '('.to_owned())!
	send(mut editor, platform.key_delete, 0, ''.to_owned())
	send(mut editor, 0, 0, ')'.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send_bracket(mut editor, ')'.to_owned())!
	assert editor.document().text() == '())'

	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	sample := 'café\n🙂'
	send(mut editor, 0, 0, sample.clone())
	send(mut editor, platform.key_home, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().cursor == 0 && editor.document().anchor == sample.len
	send_bracket(mut editor, '{'.to_owned())!
	assert editor.document().text() == '{' + sample + '}'
	assert editor.document().selected_text() == sample && editor.document().cursor == 1
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == sample
	assert editor.document().cursor == 0 && editor.document().anchor == sample.len
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	send_bracket(mut editor, '['.to_owned())!
	assert editor.document().text() == '[' + sample
	send(mut editor, platform.key_end, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '('.to_owned())
	assert editor.document().text() == '[' + sample + '('
	println('editor integration: bracket typing, nesting, selection wrapping, literal input, and undo passed')
}

fn check_bracket_navigation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	text := '{\n  values[0]\n}'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	editor.frame()!
	modifiers := platform.mod_control | platform.mod_shift
	send(mut editor, `|`, modifiers, ''.to_owned())
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 0 }
	editor.frame()!
	send(mut editor, `\\`, modifiers, ''.to_owned())
	assert editor.document().cursor == 0
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	send(mut editor, `|`, modifiers, ''.to_owned())
	assert editor.status.contains('No matching bracket')
	assert editor.document().text() == text

	revision := editor.document().revision()
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 11 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	assert editor.document().selected_text() == '0'
	open_command_palette(mut editor, 'select enclosing brackets')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == '[0]' && editor.document().cursor < editor.document().anchor
	open_command_palette(mut editor, 'select enclosing brackets')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == text && editor.document().cursor == 0
	open_command_palette(mut editor, 'select enclosing brackets')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status.contains('No larger enclosing bracket pair')
	assert editor.document().selected_text() == text && editor.document().revision() == revision
	println('editor integration: bracket navigation and enclosing selection passed')
}

fn check_remove_enclosing_brackets() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	send(mut editor, 0, 0, '([café])')
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 4 })
	open_command_palette(mut editor, 'Select Enclosing Brackets')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == '[café]'
	open_command_palette(mut editor, 'Remove Enclosing Brackets')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == '(café)'
	assert editor.document().selected_text() == 'café'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == '([café])' && editor.document().selected_text() == '[café]'
	println('editor integration: removing enclosing brackets preserves the contents and undoes as a single edit')
}
