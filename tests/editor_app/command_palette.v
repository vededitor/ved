// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn open_command_palette(mut editor editorui.Editor, query string) {
	send(mut editor, `p`, platform.mod_control | platform.mod_shift, '')
	assert editor.prompt == .command_palette
	if query.len > 0 { send(mut editor, 0, 0, query) }
}

fn check_command_palette(root &string) ! {
	path := os.join_path(*root, 'palette.txt')
	os.write_file(path, 'first\nsecond\n')!
	document := editorapp.open_document(path.clone())!
	mut editor := editorui.new_editor(document, platform.headless(480, 320)!, 480, 320)!
	editor.frame()!
	before := editor.window.pixel_checksum()!
	open_command_palette(mut editor, 'no such command')
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .command_palette && editor.document().text() == 'first\nsecond\n'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && !editor.document().is_dirty()

	open_command_palette(mut editor, 'DELETE_LINE')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'second\n'
	open_command_palette(mut editor, 'undo')
	send(mut editor, platform.key_enter, 0, '')
	assert !editor.document().is_dirty() && editor.document().text() == 'first\nsecond\n'

	open_command_palette(mut editor, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'line endings')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 82, y: 125 })!
	assert editor.prompt == .line_ending
	send(mut editor, platform.key_escape, 0, '')

	open_command_palette(mut editor, 'save as')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, 0, 0, 'local ')
	os.write_file(path, 'external\n')!
	open_command_palette(mut editor, 'reload file')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_reload && editor.document().text() == 'local first\nsecond\n'
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'close tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.running && editor.document().is_dirty()
	send(mut editor, platform.key_escape, 0, '')
	assert os.read_file(path)! == 'external\n'
	println('editor integration: command palette search, keyboard and mouse dispatch, and save safeguards passed')
}
