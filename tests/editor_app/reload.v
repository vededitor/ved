// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_reload(root &string) ! {
	check_reload_selections(root)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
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
	next_tab(mut editor)
	assert editor.document().text() == '' && editor.document().path == ''
	println('editor integration: reload routing, dirty confirmation, cancel, read failures, and tab isolation passed')
}

fn check_reload_selections(root &string) ! {
	path := os.join_path(*root, 'reload-selections.txt')
	original := 'one\n文🙂two\nthree'
	os.write_file(path, original.clone())!
	mut doc := editorapp.open_document(path.clone())!
	ranges := [
		editorapp.SelectionState{ id: 1, anchor: doc.len(), cursor: doc.len() },
		editorapp.SelectionState{ id: 2, anchor: 1, cursor: 3 },
		editorapp.SelectionState{ id: 3, anchor: doc.offset_at(1, 2), cursor: doc.line_start(1) },
	]
	doc.set_selections(&ranges)
	before := doc.selections()
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	prefix := '新\n'
	os.write_file(path, prefix + original)!
	send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
	shifted := editor.document().selections()
	assert shifted.len == 3 && editor.document().selected_text() == '文🙂'
	for i, selection in shifted {
		assert selection.anchor == before[i].anchor + prefix.len
		assert selection.cursor == before[i].cursor + prefix.len
	}
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == original && editor.document().selections() == before
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().selections() == shifted && !editor.document().is_dirty()
	os.write_file(path, '新\no')!
	editor.check_disk_changes()
	assert editor.document().selection_count() == 1 && editor.document().cursor == editor.document().len()
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().selections() == shifted
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().selection_count() == 1 && editor.document().text() == '新\no'
	println('editor integration: manual and automatic reload preserve multiple selections through undo and redo')
}

fn check_disk_monitor(root &string) ! {
	first := os.join_path(*root, 'monitor-first.txt')
	second := os.join_path(*root, 'monitor-second.txt')
	os.write_file(first, 'before\n')!
	os.write_file(second, 'draft\n')!
	document := editorapp.open_document(first.clone())!
	mut editor := editorui.new_editor(document, platform.headless(520, 359)!, 520, 359)!
	editor.open_path(second.clone())!
	send(mut editor, 0, 0, 'local ')
	os.write_file(first, 'update\n')!
	os.write_file(second, 'external\n')!
	editor.frame()!
	before := editor.window.pixel_checksum()!
	editor.check_disk_changes()
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	assert editor.document().path == second && editor.document().disk_status() == .changed
	assert editor.document().text() == 'local draft\n'
	next_tab(mut editor)
	assert editor.document().path == first && editor.document().text() == 'update\n'
	assert !editor.document().is_dirty()
	send(mut editor, `f`, platform.mod_control, '')
	os.write_file(first, 'again\n')!
	editor.check_disk_changes()
	assert editor.prompt == .find && editor.document().text() == 'update\n'
	send(mut editor, platform.key_escape, 0, '')
	editor.check_disk_changes()
	assert editor.status.contains('Reloaded') && editor.document().text() == 'again\n'
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'update\n' && editor.document().is_dirty()
	println('editor integration: automatic disk reload, conflict rendering, modal deferral, and undo passed')
}
