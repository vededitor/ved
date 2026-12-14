// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui

fn check_font_size_preserves_viewport() ! {
	width := 480
	height := 359
	zoom := $if macos { platform.mod_super } $else { platform.mod_control }
	for scroll in [
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 8 },
		platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8 },
	] {
		mut editor := navigation_view_editor(width, height)!
		editor.frame()!
		editor.handle_event(&scroll)!
		scrolled := navigation_view_checksum(mut editor, width, height)!
		for key in [`=`, `-`] {
			send(mut editor, u64(key), zoom, '')
			assert navigation_view_checksum(mut editor, width, height)! != scrolled
			send(mut editor, `0`, zoom, '')
			assert navigation_view_checksum(mut editor, width, height)! == scrolled
			assert editor.document().cursor == 0
		}
	}
	// Increasing the font must still reveal a caret at the bottom right.
	mut editor := navigation_view_editor(width, height)!
	send(mut editor, platform.key_end, platform.mod_control, '')
	editor.frame()!
	for _ in 0 .. 4 { send(mut editor, `=`, zoom, '') }
	enlarged := navigation_view_checksum(mut editor, width, height)!
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_right, 0, '')
	assert navigation_view_checksum(mut editor, width, height)! == enlarged
	println('editor integration: font changes preserve manual horizontal and vertical scrolling')
}

fn check_font_size_reset() ! {
	check_font_size_preserves_viewport()!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	text := 'alpha beta '.repeat(16) + '\ntail'
	send(mut editor, 0, 0, text.clone())
	send(mut editor, `z`, control | platform.mod_alt, '')
	send(mut editor, platform.key_home, control, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().selected_text() == 'a'
	editor.frame()!
	baseline := editor.window.pixel_checksum()!
	// On macOS the font size keys take Cmd, as in Zed; Ctrl+- goes back.
	zoom := $if macos { platform.mod_super } $else { control }

	for _ in 0 .. 3 { send(mut editor, `=`, zoom, '') }
	editor.frame()!
	assert editor.window.pixel_checksum()! != baseline
	send(mut editor, `0`, zoom, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline

	for _ in 0 .. 2 { send(mut editor, `-`, zoom, '') }
	editor.frame()!
	assert editor.window.pixel_checksum()! != baseline
	open_command_palette(mut editor, 'reset font size')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline
	assert editor.document().text() == text && editor.document().selected_text() == 'a'
	assert editor.document().is_dirty()
	send(mut editor, `z`, control, '')
	assert editor.document().text() == ''
	println('editor integration: font size reset restores wrapped rendering and preserves selection and undo')
}
