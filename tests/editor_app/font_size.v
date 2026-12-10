// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui

fn check_font_size_reset() ! {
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
