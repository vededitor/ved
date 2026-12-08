// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn pointer_x(mut editor editorui.Editor, line &string, start int, end int) !f64 {
	left := editor.window.caret_x(line, 16, start)!
	right := editor.window.caret_x(line, 16, end)!
	return 64 + left + (right - left) * 0.8
}

fn check_mouse_selection() ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	word := 'cafe\u0301'
	word_start := 'left '.len
	word_end := word_start + word.len
	emoji_start := word_end + ':: '.len
	emoji_end := emoji_start + '👩‍💻'.len
	line := 'left ${word}:: 👩‍💻 right'
	text := line + '\nsecond line\n\nlast'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, platform.key_home, platform.mod_control, ''.to_owned())
	editor.frame()!
	probe := 'Mg'
	line_height := editor.window.measure_text(&probe, 16)!.height + 4
	word_x := pointer_x(mut editor, &line, word_end - 'e\u0301'.len, word_end)!
	left_x := pointer_x(mut editor, &line, 1, 2)!
	right_x := pointer_x(mut editor, &line, line.len - 2, line.len - 1)!
	punctuation_x := pointer_x(mut editor, &line, word_end + 1, word_end + 2)!
	emoji_x := pointer_x(mut editor, &line, emoji_start, emoji_end)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: word_x, y: 52 })!
	assert editor.document().selected_text() == word
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left_x, y: 52 })!
	assert editor.document().selected_text() == 'left ${word}' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: right_x, y: 52 })!
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: right_x, y: 52 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left_x, y: 52 })!
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	open_command_palette(mut editor, 'Redo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selected_text() == '${word}:: 👩‍💻 right'
	assert editor.document().revision() == revision
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: punctuation_x, y: 52 })!
	assert editor.document().selected_text() == '::'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: emoji_x, y: 52 })!
	assert editor.document().selected_text() == '👩‍💻'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: 470, y: 52 })!
	assert !editor.document().has_selection() && editor.document().cursor == line.len
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: 77, y: 52 + line_height })!
	assert editor.document().selected_text() == 'second line\n'
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 77, y: 52 })!
	assert editor.document().selected_text() == line + '\nsecond line\n' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 77, y: 52 + line_height * 3 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: 77, y: 52 + line_height * 2 })!
	assert editor.document().selected_text() == '\n'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: left_x, y: 52 })!
	anchor := editor.document().cursor
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, modifiers: platform.mod_shift, x: word_x, y: 52 })!
	assert editor.document().anchor == anchor && editor.document().selected_text().ends_with(word)

	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: 40, y: 52 + line_height })!
	assert editor.document().selected_text() == 'second line\n'
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 52 })!
	assert editor.document().selected_text() == line + '\nsecond line\n' && editor.document().cursor == 0
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 52 + line_height * 3 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: 52 })!
	assert editor.document().selected_text() == 'second line\n\nlast'
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 1, x: 40, y: 52 + line_height * 2 })!
	assert editor.document().selected_text() == '\n'
	assert editor.document().text() == text
	println('editor integration: mouse word and line selection, gutter dragging, Unicode graphemes, and single-step selection undo/redo passed')
}
