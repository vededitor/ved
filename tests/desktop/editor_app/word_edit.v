// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

fn check_word_edit_keys() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	modifier := $if macos { platform.mod_alt } $else { platform.mod_control }
	select_word := modifier | platform.mod_shift
	identifier := 'snake_case42'
	accented := identifier + '::\u00a0cafe\u0301'
	first_line := accented + ' 👩‍💻'
	sample := first_line + '\nβeta'
	send(mut editor, 0, 0, sample.clone())
	send(mut editor, platform.key_delete, modifier, ''.to_owned())
	assert editor.document().text() == sample && editor.document().cursor == sample.len
	send(mut editor, platform.key_left, select_word, ''.to_owned())
	assert editor.document().selected_text() == 'βeta' && editor.document().cursor == first_line.len + 1
	send(mut editor, platform.key_backspace, modifier, ''.to_owned())
	assert editor.document().text() == first_line + '\n'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == sample && editor.document().selected_text() == 'βeta'
	send(mut editor, platform.key_left, modifier, ''.to_owned())
	assert !editor.document().has_selection() && editor.document().cursor == first_line.len + 1
	send(mut editor, platform.key_left, modifier, ''.to_owned())
	assert editor.document().cursor == first_line.len
	send(mut editor, platform.key_left, select_word, ''.to_owned())
	assert editor.document().selected_text() == '👩‍💻'
	send(mut editor, platform.key_left, select_word, ''.to_owned())
	assert editor.document().selected_text() == 'cafe\u0301 👩‍💻'
	send(mut editor, platform.key_home, 0, ''.to_owned())
	send(mut editor, platform.key_backspace, modifier, ''.to_owned())
	assert editor.document().text() == sample && editor.document().cursor == 0
	send(mut editor, platform.key_right, modifier, ''.to_owned())
	assert editor.document().cursor == identifier.len
	send(mut editor, platform.key_right, select_word, ''.to_owned())
	assert editor.document().selected_text() == '::'
	send(mut editor, platform.key_right, select_word, ''.to_owned())
	assert editor.document().selected_text() == '::\u00a0cafe\u0301' && editor.document().cursor == accented.len
	send(mut editor, platform.key_right, modifier, ''.to_owned())
	assert !editor.document().has_selection() && editor.document().cursor == accented.len
	send(mut editor, platform.key_delete, modifier, ''.to_owned())
	assert editor.document().text() == accented + '\nβeta'
	send(mut editor, platform.key_delete, modifier, ''.to_owned())
	assert editor.document().text() == accented + 'βeta'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == accented + '\nβeta'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == sample

	// A location addressed by scalar column can land before a combining mark.
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'ace\u0301 next'.to_owned())
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 4 })
	send(mut editor, platform.key_delete, modifier, ''.to_owned())
	assert editor.document().text() == 'ac next'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'ace\u0301 next' && editor.document().cursor == 3
	send(mut editor, platform.key_backspace, modifier, ''.to_owned())
	assert editor.document().text() == ' next'

	// A leading zero-width no-break space in a line still occupies UTF-8 bytes.
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '\uFEFFβeta'.to_owned())
	send(mut editor, platform.key_left, modifier, ''.to_owned())
	assert editor.document().cursor == '\uFEFF'.len
	send(mut editor, platform.key_delete, modifier, ''.to_owned())
	assert editor.document().text() == '\uFEFF'
	println('editor integration: word movement, selection, deletion, graphemes, and undo passed')
}

fn check_subword_navigation() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	accented := 'cafe\u0301'
	prefix := accented + 'Case__βeta'
	sample := prefix + 'Value\ntail'
	send(mut editor, 0, 0, sample.clone())
	control := platform.mod_control
	modifier := control | platform.mod_alt
	selection_modifier := modifier | platform.mod_shift
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_right, modifier, '')
	assert editor.document().cursor == accented.len
	send(mut editor, platform.key_right, selection_modifier, '')
	assert editor.document().selected_text() == 'Case'
	send(mut editor, platform.key_right, modifier, '')
	assert !editor.document().has_selection() && editor.document().cursor == accented.len + 4
	send(mut editor, platform.key_right, modifier, '')
	assert editor.document().cursor == accented.len + 6
	send(mut editor, platform.key_right, modifier, '')
	assert editor.document().cursor == prefix.len

	open_command_palette(mut editor, 'delete to next subword end')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == prefix + '\ntail'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == sample && editor.document().cursor == prefix.len
	open_command_palette(mut editor, 'delete to previous subword start')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == accented + 'Case__Value\ntail'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == sample && editor.document().cursor == prefix.len

	send(mut editor, platform.key_left, selection_modifier, '')
	assert editor.document().selected_text() == 'βeta'
	send(mut editor, platform.key_left, selection_modifier, '')
	assert editor.document().selected_text() == '__βeta'
	println('editor integration: subword movement, Unicode graphemes, deletion, and undo passed')
}
