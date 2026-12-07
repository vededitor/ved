// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn submit_save_path(mut editor editorui.Editor, path &string) {
	assert editor.prompt == .save_as
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, path.clone())
	send(mut editor, platform.key_enter, 0, '')
}

fn check_save_all(root &string) ! {
	first := os.join_path(*root, 'save-all-first.txt')
	second := os.join_path(*root, 'save-all-second.txt')
	last := os.join_path(*root, 'save-all-clean.txt')
	existing := os.join_path(*root, 'save-all-existing.txt')
	placeholder := os.join_path(*root, 'save-all-placeholder.txt')
	scratch_one := os.join_path(*root, 'save-all-scratch-one.txt')
	scratch_two := os.join_path(*root, 'save-all-scratch-two.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(last, 'clean')!
	os.write_file(existing, 'keep these bytes')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 320)!, 680, 320)!
	control := platform.mod_control
	shortcut := control | platform.mod_alt
	send(mut editor, `s`, shortcut, '')
	assert editor.status == 'No unsaved files.'
	send(mut editor, 0, 0, 'edited ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch one')
	editor.open_path(second.clone())!
	send(mut editor, 0, 0, 'edited ')
	editor.open_path(placeholder.clone())!
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch two')
	editor.open_path(last.clone())!
	send(mut editor, `a`, control, '')

	open_command_palette(mut editor, 'save all')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .save_as && editor.document().text() == 'scratch one'
	assert os.read_file(first)! == 'edited first' && os.read_file(second)! == 'second'
	submit_save_path(mut editor, &second)
	assert editor.prompt == .save_as && editor.status.contains('already open in another tab')
	submit_save_path(mut editor, &existing)
	assert editor.prompt == .confirm_overwrite
	send(mut editor, `n`, 0, '')
	assert os.read_file(existing)! == 'keep these bytes'
	submit_save_path(mut editor, &scratch_one)
	assert editor.prompt == .save_as && editor.document().text() == 'scratch two'
	assert os.read_file(second)! == 'edited second' && os.read_file(scratch_one)! == 'scratch one'
	submit_save_path(mut editor, &scratch_two)
	assert editor.prompt == .none && editor.status == 'Saved 4 files.'
	assert os.read_file(scratch_two)! == 'scratch two' && !os.exists(placeholder)
	assert editor.document().path == os.real_path(last) && editor.document().selected_text() == 'clean'
	editor.open_path(first.clone())!
	assert !editor.document().is_dirty()
	send(mut editor, `z`, control, '')
	assert editor.document().text() == 'first' && editor.document().is_dirty()
	println('editor integration: Save All writes modified tabs in order, resumes Save As, and restores the active tab')
}

fn check_save_all_cancel(root &string) ! {
	first := os.join_path(*root, 'save-all-cancel-first.txt')
	last := os.join_path(*root, 'save-all-cancel-last.txt')
	scratch := os.join_path(*root, 'save-all-cancel-scratch.txt')
	os.write_file(first, 'first')!
	os.write_file(last, 'last')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 320)!, 680, 320)!
	control := platform.mod_control
	shortcut := control | platform.mod_alt
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch')
	editor.open_path(last.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `s`, shortcut, '')
	assert editor.prompt == .save_as && os.read_file(first)! == 'edit first'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.status == 'Save All canceled. Saved 1 file.'
	assert os.read_file(last)! == 'last' && editor.document().text() == 'scratch'

	// A window close supersedes Save All, and canceling quit keeps both edits.
	send(mut editor, `s`, shortcut, '')
	assert editor.prompt == .save_as
	editor.handle_event(&platform.Event{ kind: .close })!
	assert editor.prompt == .confirm_discard && editor.document().text() == 'scratch'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `s`, control, '')
	submit_save_path(mut editor, &scratch)
	assert editor.running && editor.prompt == .none && os.read_file(last)! == 'last'
	send(mut editor, `s`, shortcut, '')
	assert editor.status == 'Saved 1 file.' && os.read_file(last)! == 'edit last'
	assert editor.document().path == os.real_path(scratch) && os.read_file(scratch)! == 'scratch'
	println('editor integration: canceling Save All or quitting during Save As leaves unsaved tabs available')
}

fn check_save_all_conflict(root &string) ! {
	first := os.join_path(*root, 'save-all-conflict-first.txt')
	changed := os.join_path(*root, 'save-all-conflict-changed.txt')
	last := os.join_path(*root, 'save-all-conflict-last.txt')
	os.write_file(first, 'first')!
	os.write_file(changed, 'changed')!
	os.write_file(last, 'last')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 320)!, 680, 320)!
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(changed.clone())!
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(last.clone())!
	send(mut editor, 0, 0, 'edit ')
	os.write_file(changed, 'external change')!
	send(mut editor, `s`, platform.mod_control | platform.mod_alt, '')
	assert editor.prompt == .none && editor.status.contains('Saved 1 file.')
	assert editor.status.contains('changed on disk')
	assert editor.document().path == os.real_path(changed) && editor.document().text() == 'edit changed'
	assert editor.document().is_dirty()
	assert os.read_file(first)! == 'edit first' && os.read_file(changed)! == 'external change'
	assert os.read_file(last)! == 'last'
	println('editor integration: Save All stops at a disk conflict and focuses the tab with unsaved edits')
}
