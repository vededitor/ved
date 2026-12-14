// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os

fn submit_save_path(mut editor editorui.Editor, path &string) {
	assert editor.prompt == .save_as
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, path.clone())
	send(mut editor, platform.key_enter, 0, '')
}

fn check_save_viewport(root &string) ! {
	path := os.join_path(*root, 'save-viewport.txt')
	other := os.join_path(*root, 'save-existing.txt')
	text := ('0123456789abcdef'.repeat(16) + '\n').repeat(60)
	os.write_file(path, text.clone())!
	os.write_file(other, 'keep')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	scroll := platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8, wheel_x: 4 }
	send(mut editor, 0, 0, 'added')
	editor.frame()!
	editor.handle_event(&scroll)!
	scrolled := navigation_view_checksum(mut editor, 480, 359)!
	send(mut editor, `s`, control, '')
	assert os.read_file(path)! == 'added' + text && !editor.document().is_dirty()
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled

	send(mut editor, `s`, control | platform.mod_shift, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	open_command_palette(mut editor, 'Save to a Path')
	send(mut editor, platform.key_enter, 0, '')
	editor.frame()!
	submit_save_path(mut editor, &other)
	assert editor.prompt == .confirm_overwrite
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && os.read_file(other)! == 'keep'
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled

	send(mut editor, `l`, control | platform.mod_shift, '')
	send(mut editor, `c`, 0, '')
	assert editor.document().line_ending_label() == 'CRLF'
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	send(mut editor, `s`, control, '')
	assert os.read_file(path)! == 'added' + text.replace('\n', '\r\n')
	assert navigation_view_checksum(mut editor, 480, 359)! == scrolled

	send(mut editor, 0, 0, ' local')
	editor.frame()!
	editor.handle_event(&scroll)!
	before_error := navigation_view_checksum(mut editor, 480, 359)!
	os.write_file(path, 'external')!
	send(mut editor, `s`, control, '')
	assert editor.status.contains('changed on disk') && editor.document().is_dirty()
	assert os.read_file(path)! == 'external'
	assert navigation_view_checksum(mut editor, 480, 359)! == before_error
	println('editor integration: save, canceled save dialogs and disk conflicts preserve manual scrolling')
}

fn check_redirected_overwrite(root &string) ! {
	folder := os.join_path(*root, 'overwrite folder')
	moved := folder + ' moved'
	other := os.join_path(*root, 'other overwrite folder')
	os.mkdir_all(folder)!
	os.mkdir_all(other)!
	path := os.join_path(folder, 'note.txt')
	destination := os.join_path(other, 'note.txt')
	os.write_file(path, 'original')!
	os.write_file(destination, 'other')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	send(mut editor, 0, 0, 'draft')
	send(mut editor, `s`, platform.mod_control | platform.mod_alt, '')
	submit_save_path(mut editor, &path)
	assert editor.prompt == .confirm_overwrite
	os.rename(folder, moved)!
	os.symlink(other, folder)!
	send(mut editor, `y`, 0, '')
	assert editor.prompt == .save_as && editor.document().is_dirty(), editor.status
	assert editor.document().text() == 'draft' && editor.document().path == ''
	assert os.read_file(destination)! == 'other'
	assert os.read_file(os.join_path(moved, 'note.txt'))! == 'original'
	// Choosing the alias explicitly now requires a fresh confirmation.
	submit_save_path(mut editor, &path)
	assert editor.prompt == .confirm_overwrite
	send(mut editor, `y`, 0, '')
	assert editor.prompt == .none && editor.status == 'Saved 1 file.', editor.status
	assert editor.document().path == os.real_path(destination) && !editor.document().is_dirty()
	assert os.read_file(destination)! == 'draft'
}

fn check_changed_overwrite(root &string) ! {
	for change in ['edit', 'replace', 'delete'] {
		path := os.join_path(*root, 'overwrite ' + change + '.txt')
		os.write_file(path, 'before')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
		send(mut editor, 0, 0, 'draft')
		send(mut editor, `s`, platform.mod_control, '')
		submit_save_path(mut editor, &path)
		assert editor.prompt == .confirm_overwrite
		match change {
			'edit' { os.write_file(path, 'external edit')! }
			'replace' {
				// A replacement can have exactly the same contents.
				os.write_file(path + '.tmp', 'before')!
				os.rename(path + '.tmp', path)!
			}
			else { os.rm(path)! }
		}
		send(mut editor, `y`, 0, '')
		assert editor.prompt == .save_as && editor.status.contains('destination changed'), change
		assert editor.document().text() == 'draft' && editor.document().is_dirty()
		if change == 'delete' {
			assert !os.exists(path)
		} else {
			expected := if change == 'edit' { 'external edit' } else { 'before' }
			assert os.read_file(path)! == expected
		}
		// The rejected path stays selected. Enter submits it again.
		send(mut editor, platform.key_enter, 0, '')
		if change != 'delete' {
			assert editor.prompt == .confirm_overwrite
			send(mut editor, `y`, 0, '')
		}
		assert editor.prompt == .none && !editor.document().is_dirty(), editor.status
		assert os.read_file(path)! == 'draft'
	}
}

fn check_save_all(root &string) ! {
	check_changed_overwrite(root)!
	check_redirected_overwrite(root)!
	check_save_viewport(root)!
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
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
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
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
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

fn check_redirected_save_folder(root &string) ! {
	for name in ['existing', 'new'] {
		folder := os.join_path(*root, 'save folder ' + name)
		other := os.join_path(*root, 'save destination ' + name)
		moved := folder + ' moved'
		os.mkdir_all(folder)!
		os.mkdir_all(other)!
		path := os.join_path(folder, 'note.txt')
		if name == 'existing' {
			os.write_file(path, 'original')!
			os.write_file(os.join_path(other, 'note.txt'), 'original')!
		}
		mut editor := editorui.new_editor(editorapp.open_or_new_document(path.clone())!, platform.headless(680, 359)!, 680, 359)!
		send(mut editor, 0, 0, 'edit ')
		os.rename(folder, moved)!
		os.symlink(other, folder)!
		send(mut editor, `s`, platform.mod_control, '')
		assert editor.document().is_dirty() && editor.status.contains('original folder'), editor.status
		if name == 'existing' {
			assert os.read_file(path)! == 'original'
		} else {
			assert !os.exists(path)
		}
		os.rm(folder)!
		os.rename(moved, folder)!
		send(mut editor, `s`, platform.mod_control, '')
		assert !editor.document().is_dirty() && os.read_file(path)! == editor.document().text()
	}
}

fn check_save_all_conflict(root &string) ! {
	check_redirected_save_folder(root)!
	first := os.join_path(*root, 'save-all-conflict-first.txt')
	changed := os.join_path(*root, 'save-all-conflict-changed.txt')
	last := os.join_path(*root, 'save-all-conflict-last.txt')
	os.write_file(first, 'first')!
	os.write_file(changed, 'changed')!
	os.write_file(last, 'last')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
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
