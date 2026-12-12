// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn check_line_endings(root &string) ! {
	check_line_ending_selections(root)!
	path := os.join_path(*root, 'line-endings.txt')
	peer := os.join_path(*root, 'other-endings.txt')
	os.write_file(path, 'café\n🙂\n')!
	os.write_file(peer, 'other\n')!
	document := editorapp.open_document(path.clone())!
	window := platform.headless(480, 359)!
	mut editor := editorui.new_editor(document, window, 480, 359)!
	editor.open_path(peer)!
	next_tab(mut editor)
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, `l`, platform.mod_control | platform.mod_shift, '')
	assert editor.prompt == .line_ending
	send(mut editor, platform.key_escape, 0, '')
	assert !editor.document().is_dirty() && editor.document().line_ending_label() == 'LF'
	$if macos {
		// Zed hides the line ending button by default.
		send(mut editor, `l`, platform.mod_control | platform.mod_shift, '')
	} $else {
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 447, y: 345 })!
	}
	assert editor.prompt == .line_ending
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 300, y: 298 })!
	assert editor.prompt == .none && editor.document().line_ending_label() == 'CRLF'
	assert editor.document().selected_text() == 'café\n🙂\n' && editor.document().is_dirty()
	next_tab(mut editor)
	assert !editor.document().is_dirty() && editor.document().line_ending_label() == 'LF'
	next_tab(mut editor)
	send(mut editor, `w`, platform.mod_control, '')
	assert editor.prompt == .confirm_discard
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(path)! == 'café\r\n🙂\r\n'
	assert !editor.document().is_dirty()
	send(mut editor, `z`, platform.mod_control, '')
	assert editor.document().line_ending_label() == 'LF' && editor.document().is_dirty()
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().line_ending_label() == 'CRLF' && !editor.document().is_dirty()
	println('editor integration: line ending menu, tab isolation, save and undo/redo passed')
}

fn check_line_ending_selections(root &string) ! {
	path := os.join_path(*root, 'multi-endings.txt')
	os.write_file(path, 'café\n🙂abc\nlast')!
	mut doc := editorapp.open_document(path.clone())!
	ranges := [
		editorapp.SelectionState{ id: 1, anchor: 0, cursor: doc.line_end(0) },
		editorapp.SelectionState{ id: 3, anchor: doc.line_end(1), cursor: doc.offset_at(1, 1) },
		editorapp.SelectionState{ id: 2, anchor: doc.len(), cursor: doc.len() },
	]
	doc.set_selections(&ranges)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	shifted := control | platform.mod_shift
	send(mut editor, `l`, shifted, '')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.document().selections() == ranges && !editor.document().is_dirty()
	send(mut editor, `l`, shifted, '')
	send(mut editor, `c`, 0, '')
	assert editor.document().selections() == ranges && editor.document().is_dirty()
	send(mut editor, `s`, control, '')
	assert os.read_file(path)! == 'café\r\n🙂abc\r\nlast'
	assert editor.document().selections() == ranges && !editor.document().is_dirty()
	editor.go_to_location(editorapp.FileLocation{ line: 3 })
	send(mut editor, `z`, control, '')
	assert editor.document().line_ending_label() == 'LF' && editor.document().selections() == ranges
	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	send(mut editor, `z`, shifted, '')
	assert editor.document().line_ending_label() == 'CRLF' && editor.document().selections() == ranges
	assert !editor.document().is_dirty() && editor.document().selected_text() == 'abc'
	println('editor integration: line ending changes, save, undo and redo preserve multiple selections')
}
