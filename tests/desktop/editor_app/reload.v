// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn check_reload_viewport(root &string) ! {
	path := os.join_path(*root, 'reload-viewport.txt')
	mut lines := []string{}
	for row in 1 .. 61 { lines << 'row ${row}' }
	text := lines.join('\n')
	for automatic in [false, true] {
		os.write_file(path, text.clone())!
		mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 9 })!
		original := navigation_view_checksum(mut editor, 480, 359)!
		editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: -1 })!
		editor.frame()!
		os.write_file(path, '追加\nsecond\n' + text)!
		if automatic {
			editor.check_disk_changes()
		} else {
			send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
		}
		assert editor.document().line_count() == 62
		editor.frame()!
		// Follow the current page, even if the reader moved after the reload.
		editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 1 })!
		reloaded := navigation_view_checksum(mut editor, 480, 359)!
		send(mut editor, `z`, platform.mod_control, '')
		assert editor.document().text() == text
		assert navigation_view_checksum(mut editor, 480, 359)! == original
		send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
		assert editor.document().line_count() == 62
		assert navigation_view_checksum(mut editor, 480, 359)! == reloaded
		editor.handle_event(&platform.Event{ kind: .mouse_down, x: 40, y: 119, button: 1 })!
		assert editor.document().selected_text() == 'row 28\n'
	}
	// A hidden tab's top wrapped segment follows deletion of a UTF-8 line.
	peer := os.join_path(*root, 'reload-peer.txt')
	os.write_file(peer, 'peer')!
	wrapped := 'abc 文 '.repeat(120)
	os.write_file(path, '削除\n' + wrapped)!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(260, 309)!, 260, 309)!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	editor.frame()!
	starts := editor.window.wrap_starts(&wrapped, editorui.default_editor_font_size, editor.wrap_width())!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 120, y: 139, wheel_y: 1 })!
	editor.frame()!
	editor.open_path(peer.clone())!
	os.write_file(path, wrapped.clone())!
	editor.check_disk_changes()
	assert editor.document().text() == 'peer'
	next_tab(mut editor)
	assert editor.document().text() == wrapped
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, x: editor.text_left(), y: 119, button: 1 })!
	assert editor.document().cursor == starts[2]
	println('editor integration: reload preserves the top visible text in active and background tabs')
}

fn check_reload(root &string) ! {
	check_reload_viewport(root)!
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

fn check_reload_occurrences(root &string) ! {
	path := os.join_path(*root, 'reload-occurrences.txt')
	cmd := platform.mod_super
	for automatic in [false, true] {
		for count in [1, 2] {
			original := 'one '.repeat(count) + 'alone\n'
			os.write_file(path, original.clone())!
			mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
			// Exhaust Cmd+D before a new whole word appears on disk.
			for _ in 0 .. count + 1 { send(mut editor, `d`, cmd, '') }
			before := editor.document().selections()
			assert before.len == count
			os.write_file(path, original + 'ONE')!
			if automatic {
				editor.check_disk_changes()
			} else {
				send(mut editor, `r`, cmd | platform.mod_shift, '')
			}
			assert editor.document().selections() == before
			send(mut editor, `d`, cmd, '')
			assert editor.document().cursor == original.len + 3
			assert editor.document().selection_count() == count + 1
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == original && editor.document().selections() == before
			send(mut editor, `d`, cmd, '')
			assert editor.document().selections() == before
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			send(mut editor, `l`, cmd | platform.mod_shift, '')
			assert editor.document().selection_count() == count + 1
			assert editor.document().selections().last().cursor == original.len + 3
		}
	}

	// A manually selected range still allows matches inside longer words.
	os.write_file(path, 'one alone\n')!
	mut doc := editorapp.open_document(path.clone())!
	doc.select_range(0, 3)
	mut explicit := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	os.write_file(path, 'one alone\nONE')!
	explicit.check_disk_changes()
	send(mut explicit, `d`, cmd, '')
	assert explicit.document().selections().map(it.cursor) == [3, 9]
}

fn check_reload_selections(root &string) ! {
	$if macos {
		check_reload_occurrences(root)!
	}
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

fn check_redirected_reload(root &string) ! {
	folder := os.join_path(*root, 'reload folder')
	moved := folder + ' moved'
	other := os.join_path(*root, 'reload destination')
	os.mkdir_all(folder)!
	os.mkdir_all(other)!
	path := os.join_path(folder, 'note.txt')
	os.write_file(path, 'original')!
	os.write_file(os.join_path(other, 'note.txt'), 'other')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(520, 359)!, 520, 359)!
	os.rename(folder, moved)!
	os.symlink(other, folder)!
	editor.check_disk_changes()
	assert editor.document().text() == 'original' && editor.document().disk_status() == .unavailable
	send(mut editor, 0, 0, 'local ')
	send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
	assert editor.prompt == .confirm_reload
	send(mut editor, `r`, 0, '')
	assert editor.status.contains('original folder'), editor.status
	assert editor.document().text() == 'local original' && editor.document().is_dirty()
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().text() == 'original' && !editor.document().is_dirty()
	os.rm(folder)!
	os.rename(moved, folder)!
	editor.check_disk_changes()
	assert editor.document().disk_status() == .current
	os.write_file(path, 'restored')!
	editor.check_disk_changes()
	assert editor.document().text() == 'restored'
}

fn check_disk_monitor(root &string) ! {
	check_redirected_reload(root)!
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
