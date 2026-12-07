// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_soft_wrap(root &string) ! {
	width := 260
	height := 270
	path := os.join_path(*root, 'wrap.rs')
	word := 'x'.repeat(170)
	line := 'let value = "' + word + ' cafe\u0301 👩‍💻";'
	text := line + '\nlast row\n'
	os.write_file(path, text)!
	document := editorapp.open_document(path.clone())!
	window := platform.headless(width, height)!
	mut editor := editorui.new_editor(document, window, width, height)!
	check_wrap_boundaries(mut editor.window)!
	starts := editor.window.wrap_starts(&line, 16, width - 74)!
	assert starts.len > 5
	probe := 'Mg'
	line_height := editor.window.measure_text(&probe, 16)!.height + 4
	editor.frame()!
	before := editor.window.pixel_checksum()!
	wrap_key := platform.mod_control | platform.mod_alt
	send(mut editor, `z`, wrap_key, '')
	assert editor.status == 'Soft wrap on'
	send(mut editor, platform.key_escape, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	assert editor.document().text() == text && !editor.document().is_dirty()
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == starts[1]
	assert editor.document().position(editor.document().cursor).row == 0
	send(mut editor, platform.key_end, platform.mod_shift, '')
	assert editor.document().selected_text() == line[starts[1]..starts[2]]
	editor.frame()! // Syntax spans and selection can cross a display break.
	send(mut editor, platform.key_home, 0, '')
	assert editor.document().cursor == starts[1]
	assert !editor.document().has_selection()
	second_y := 48 + line_height * 1.5
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: 122, y: second_y, button: 1, click_count: 2 })!
	assert editor.document().selected_text() == word
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: 40, y: second_y, button: 1, click_count: 1 })!
	assert editor.document().selected_text() == line + '\n'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 100, y: second_y + line_height })!
	assert editor.document().selected_text() == line + '\n'
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 75, wheel_y: 1, wheel_x: 4 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: 64, y: 55, button: 1, click_count: 1 })!
	assert editor.document().cursor == starts[3]
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_page_down, 0, '')
	assert editor.document().cursor > starts[3]
	assert editor.document().position(editor.document().cursor).row == 0
	// Resize across the line's full width and then back to the original width.
	editor.handle_event(&platform.Event{ kind: .resize, width: 2400, height: height })!
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == line.len + 1
	editor.handle_event(&platform.Event{ kind: .resize, width: width, height: height })!
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == starts[1]
	// Wrap state belongs to a tab, and does not create an undo entry.
	send(mut editor, `n`, platform.mod_control, '')
	send(mut editor, `z`, wrap_key, '')
	assert editor.status == 'Soft wrap on'
	send(mut editor, `z`, wrap_key, '')
	assert editor.status == 'Soft wrap off'
	send(mut editor, platform.key_tab, platform.mod_control, '')
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == starts[1]
	send(mut editor, `z`, platform.mod_control, '')
	assert !editor.document().is_dirty() && editor.document().text() == text
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'short\nsecond')
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == 'short\n'.len
	send(mut editor, `z`, platform.mod_control, '')
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == starts[1] && !editor.document().is_dirty()
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(path)! == text
	println('editor integration: soft wrap rendering, movement, mouse selection, scroll, resize and save passed')
}

fn check_wrap_boundaries(mut window platform.Window) ! {
	text := 'word e\u0301👩‍💻中 '.repeat(6)
	stops := window.grapheme_boundaries(&text)!
	starts := window.wrap_starts(&text, 16, 1)!
	assert starts.len > 16 && starts[0] == 0
	for index, start in starts {
		assert start in stops && start < text.len
		assert index == 0 || starts[index - 1] < start
	}
	assert window.wrap_starts(&text, 16, 4096)! == [i32(0)]
	mut rejected := false
	window.wrap_starts(&text, 16, 0) or { rejected = true }
	assert rejected
	assert window.measure_text(&text, 16)!.width > 200
}
