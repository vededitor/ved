// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_line_comment_keys(root &string) ! {
	path := os.join_path(*root, 'comments.v')
	initial := '  fn café() {}\n  fn second() {}\n'
	os.write_file(path, initial)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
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
