// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn check_soft_wrap(root &string) ! {
	width := 260
	height := 309
	path := os.join_path(*root, 'wrap.rs')
	word := 'x'.repeat(170)
	line := 'let value = "' + word + ' cafe\u0301 👩‍💻";'
	text := line + '\nlast row\n'
	os.write_file(path, text)!
	document := editorapp.open_document(path.clone())!
	window := platform.headless(width, height)!
	mut editor := editorui.new_editor(document, window, width, height)!
	check_wrap_boundaries(mut editor.window)!
	starts := editor.window.wrap_starts(&line, editorui.default_editor_font_size, editor.wrap_width())!
	assert starts.len > 5

	line_height := editor.row_height()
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
	second_y := 112 + line_height * 1.5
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
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 139, wheel_y: 1, wheel_x: 4 })!
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left(), y: 119, button: 1, click_count: 1 })!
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
	next_tab(mut editor)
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

fn check_relative_line_numbers(root &string) ! {
	path := os.join_path(*root, 'relative-lines.txt')
	peer := os.join_path(*root, 'relative-lines-peer.txt')
	text := 'first\n' + 'wrap this line '.repeat(8) + '\nthird\nlast\n'
	os.write_file(path, text)!
	os.write_file(peer, 'peer\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	editor.open_path(peer)!
	editor.open_path(path)!
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	control := platform.mod_control
	send(mut editor, `z`, control | platform.mod_alt, '')
	editor.go_to_location(editorapp.FileLocation{ line: 3, column: 3 })
	send(mut editor, platform.key_home, platform.mod_shift, '')
	assert editor.document().selected_text() == 'th'
	editor.frame()!
	absolute := editor.window.pixel_checksum()!
	revision := editor.document().revision()
	open_command_palette(mut editor, 'Toggle Relative Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Relative line numbers on'
	send(mut editor, platform.key_escape, 0, '')
	editor.frame()!
	relative := editor.window.pixel_checksum()!
	assert relative != absolute && editor.document().selected_text() == 'th'
	assert editor.document().revision() == revision && !editor.document().is_dirty()

	next_tab(mut editor)
	assert editor.document().text() == 'peer\n'
	open_command_palette(mut editor, 'Toggle Relative Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Relative line numbers on'
	next_tab(mut editor)
	editor.frame()!
	assert editor.window.pixel_checksum()! == relative

	send(mut editor, `w`, control, '')
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().selected_text() == 'th'
	editor.frame()!
	assert editor.window.pixel_checksum()! == relative
	open_command_palette(mut editor, 'Toggle Relative Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Relative line numbers off'
	send(mut editor, platform.key_escape, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == absolute
	println('editor integration: relative gutter numbers render across wraps and are restored per tab')
}

fn check_layout_toggles_preserve_viewport() ! {
	width := 480
	height := 359
	for scroll in [
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 8 },
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8 },
	] {
		mut editor := navigation_view_editor(width, height)!
		origin := navigation_view_checksum(mut editor, width, height)!
		editor.handle_event(&scroll)!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		assert scrolled != origin
		for status in ['Line numbers hidden', 'Line numbers shown'] {
			open_command_palette(mut editor, 'Toggle Line Numbers')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.status == status
			editor.frame()!
		}
		assert navigation_view_checksum(mut editor, width, height)! == scrolled
		// Wrapping removes horizontal scrolling, but keeps the top document row.
		if scroll.wheel_y != 0 {
			for status in ['Soft wrap on', 'Soft wrap off'] {
				send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
				assert editor.status == status
				editor.frame()!
			}
			assert navigation_view_checksum(mut editor, width, height)! == scrolled
		}
		assert editor.document().cursor == 0
	}
	println('editor integration: toggling line numbers and soft wrap preserves the reading position')
}

fn check_toggle_line_numbers(root &string) ! {
	check_layout_toggles_preserve_viewport()!
	width := 260
	height := 319
	path := os.join_path(*root, 'hidden-line-numbers.txt')
	peer := os.join_path(*root, 'visible-line-numbers.txt')
	wrapped := 'ab '.repeat(70)
	os.write_file(path, wrapped + '\nlast\n')!
	os.write_file(peer, 'peer\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(width, height)!, width, height)!
	shown := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert shown.len > 1
	control := platform.mod_control
	send(mut editor, `z`, control | platform.mod_alt, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == shown[1]
	open_command_palette(mut editor, 'Toggle Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Line numbers hidden' && editor.document().cursor == shown[1]
	hidden := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	assert hidden.len > 1 && hidden[1] > shown[1]
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == hidden[1] && !editor.document().is_dirty()
	send(mut editor, platform.key_home, control, '')
	editor.frame()!
	click := platform.Event{ kind: .mouse_down, x: 13, y: 119, button: 1 }
	release := platform.Event{ kind: .mouse_up, button: 1 }
	editor.handle_event(&click)!
	assert editor.document().cursor == 0 && !editor.document().has_selection()
	editor.handle_event(&release)!

	editor.open_path(peer)!
	editor.handle_event(&click)!
	assert editor.document().selected_text() == 'peer\n'
	editor.handle_event(&release)!
	editor.open_path(path)!
	send(mut editor, `w`, control, '')
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().text() == wrapped + '\nlast\n'
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == hidden[1]
	open_command_palette(mut editor, 'Toggle Line Numbers')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status == 'Line numbers shown' && editor.document().cursor == hidden[1]
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor == shown[1] && !editor.document().is_dirty()
	println('editor integration: hiding line numbers reflows soft wraps and updates hit testing and tab restoration')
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
