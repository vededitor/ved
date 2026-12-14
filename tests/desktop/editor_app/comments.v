// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn check_line_comment_keys(root &string) ! {
	path := os.join_path(*root, 'comments.v')
	initial := '  fn café() {}\n  fn second() {}\n'
	os.write_file(path, initial)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	editor.open_path(path.clone())!
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, `/`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '  // fn café() {}\n  // fn second() {}\n'
	assert editor.document().is_dirty()
	editor.frame()!
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == initial && editor.document().selected_text() == initial
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text().starts_with('  // ')
	send(mut editor, `/`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == initial && !editor.document().is_dirty()
	println('editor integration: line comment shortcut, selection, rendering, and undo/redo passed')
}

fn check_block_comment_palette(root &string) ! {
	path := os.join_path(*root, 'block-comment.rs')
	original := 'let café = 42;'
	os.write_file(path, original)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	editor.open_path(path.clone())!
	send(mut editor, `a`, platform.mod_control, '')
	open_command_palette(mut editor, 'Toggle Block Comment')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == '/* let café = 42; */'
	assert editor.document().selected_text() == original
	editor.frame()!
	open_command_palette(mut editor, 'Toggle Block Comment')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == original && !editor.document().is_dirty()
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == '/* let café = 42; */' && editor.document().selected_text() == original
	println('editor integration: block comment palette, selection, rendering, and undo passed')
}
