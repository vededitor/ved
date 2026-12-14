// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn send_bracket(mut editor editorui.Editor, text string) ! {
	editor.handle_event(&platform.Event{ kind: .key_down, text: text, direct_text: true })!
}

fn check_bracket_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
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

fn check_quote_wrapping() ! {
	sample := 'café\n👩‍💻'
	mut editor := editorui.new_editor(editorapp.new_document('café\r\n👩‍💻')!, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, platform.key_end, platform.mod_control, '')
	send(mut editor, platform.key_home, platform.mod_control | platform.mod_shift, '')
	for quote in ["'", '"', '`'] {
		editor.handle_event(&platform.Event{ kind: .key_down, text: quote.clone(), direct_text: true })!
		assert editor.document().text() == quote + sample + quote
		assert editor.document().selected_text() == sample
		assert editor.document().cursor == 1 && editor.document().anchor == sample.len + 1
		assert editor.document().line_ending_label() == 'CRLF'
		send(mut editor, `z`, platform.mod_control, '')
		assert editor.document().text() == sample
		assert editor.document().cursor == 0 && editor.document().anchor == sample.len
	}
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().text() == '`' + sample + '`' && editor.document().selected_text() == sample
	send(mut editor, `z`, platform.mod_control, '')
	send(mut editor, 0, 0, '"'.to_owned())
	assert editor.document().text() == '"' && !editor.document().has_selection()
	editor.handle_event(&platform.Event{ kind: .key_down, text: "'", direct_text: true })!
	assert editor.document().text() == "\"'" && editor.document().cursor == 2
	println('editor integration: direct quotes wrap backward Unicode selections with undo, redo, and literal text input')
}

fn check_bracket_navigation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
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

fn check_jump_to_enclosing_bracket(root &string) ! {
	path := os.join_path(*root, 'enclosing-jumps.v')
	text := 'fn demo() {\n  items := [\n    call("fake ]", /* fake ) */ café),\n  ]\n}\n'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 16 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	assert editor.document().has_selection()
	origin := editor.document().cursor
	revision := editor.document().revision()
	call_opening := editor.document().offset_at(2, 8)
	array_opening := editor.document().offset_at(1, 11)
	block_opening := editor.document().offset_at(0, 10)
	for target in [call_opening, array_opening, block_opening] {
		open_command_palette(mut editor, 'Jump to Enclosing Bracket')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().cursor == target && !editor.document().has_selection()
	}
	open_command_palette(mut editor, 'Jump to Enclosing Bracket')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No enclosing bracket at the caret.' && editor.document().cursor == block_opening
	for offset in [array_opening, call_opening, origin] {
		send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
		assert editor.document().cursor == offset
	}
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: enclosing bracket jumps go outward, follow syntax, and record navigation history')
}

fn check_select_delimiters(root &string) ! {
	path := os.join_path(*root, 'delimiters.v')
	content := r'café \"word\" ]'
	quoted := '"' + content + '"'
	array_literal := '[' + quoted + ']'
	text := '(' + array_literal + ')'
	os.write_file(path, text.clone())!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 7 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	revision := editor.document().revision()
	for expected in [content.clone(), quoted.clone(), array_literal.clone()] {
		open_command_palette(mut editor, 'Select Inside Delimiters')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selected_text() == expected
		assert editor.document().cursor < editor.document().anchor
	}
	open_command_palette(mut editor, 'Select Inside Delimiters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No larger delimiter selection.'

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 7 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	for expected in [quoted.clone(), array_literal.clone(), text.clone()] {
		open_command_palette(mut editor, 'Select Around Delimiters')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.document().selected_text() == expected
		assert editor.document().cursor < editor.document().anchor
	}
	open_command_palette(mut editor, 'Select Around Delimiters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'No larger delimiter selection.'
	assert editor.document().text() == text && editor.document().revision() == revision
	println('editor integration: inside and around delimiter selections handle escaped quotes and expand outward with direction intact')
}

fn check_remove_enclosing_brackets() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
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

fn check_remove_enclosing_delimiters() ! {
	literal := '"café ]"'
	text := '(' + literal + ')'
	mut editor := editorui.new_editor(editorapp.new_document(text.clone())!, platform.headless(480, 359)!, 480, 359)!
	open_command_palette(mut editor, 'Remove Enclosing Delimiters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == literal && editor.document().cursor == 0
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == text

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 4 })
	open_command_palette(mut editor, 'Select Around Delimiters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == literal
	open_command_palette(mut editor, 'Remove Enclosing Delimiters')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == '(café ])' && editor.document().selected_text() == 'café ]'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == text && editor.document().selected_text() == literal
	println('editor integration: removing delimiters unwraps quotes or brackets and restores the selection on undo')
}
