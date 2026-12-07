// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_reload(root &string) ! {
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 320)!, 480, 320)!
	shortcut := platform.mod_control | platform.mod_shift
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.prompt == .none && editor.status.contains('no file')
	path := os.join_path(*root, 'reload.txt')
	os.write_file(path, 'initial')!
	editor.open_path(path.clone())!
	os.write_file(path, 'updated')!
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.prompt == .none && editor.document().text() == 'updated'
	send(mut editor, platform.key_end, 0, ''.to_owned())
	send(mut editor, 0, 0, ' local'.to_owned())
	os.write_file(path, 'binary\x00file')!
	send(mut editor, `s`, platform.mod_control, ''.to_owned())
	assert editor.status.contains('changed on disk')
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.prompt == .confirm_reload
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.prompt == .confirm_reload && editor.document().text() == 'updated local'
	editor.frame()!
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().text() == 'updated local'
	send(mut editor, `r`, shortcut, ''.to_owned())
	send(mut editor, `r`, 0, ''.to_owned())
	assert editor.prompt == .none && editor.status.contains('Binary text')
	assert editor.document().text() == 'updated local' && editor.document().is_dirty()
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'updated' && !editor.document().is_dirty()
	os.rm(path)!
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.status.contains('Cannot open') && editor.document().text() == 'updated'
	os.write_file(path, 'recreated')!
	send(mut editor, `r`, shortcut, ''.to_owned())
	assert editor.document().text() == 'recreated' && !editor.document().is_dirty()
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.document().text() == '' && editor.document().path == ''
	println('editor integration: reload routing, dirty confirmation, cancel, read failures, and tab isolation passed')
}
