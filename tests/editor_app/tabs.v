// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn open_tab(mut editor editorui.Editor, path &string) {
	send(mut editor, `o`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .open
	send(mut editor, 0, 0, path.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none, editor.status
}

fn click_tab(mut editor editorui.Editor, x f64) {
	event := platform.Event{ kind: .mouse_down, button: 1, x: x, y: 16 }
	editor.handle_event(&event) or { panic(err) }
}

fn check_document_tabs(root &string) {
	first := os.join_path(*root, 'first.txt')
	second := os.join_path(*root, 'second.txt')
	alias := os.join_path(*root, 'alias.txt')
	os.write_file(first, 'first') or { panic(err) }
	os.write_file(second, 'second') or { panic(err) }
	os.symlink(first, alias) or { panic(err) }
	document := editorapp.open_document(first.clone()) or { panic(err) }
	window := platform.headless(480, 320) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 480, 320) or { panic(err) }

	send(mut editor, 0, 0, 'edited '.to_owned())
	send(mut editor, platform.key_left, platform.mod_shift, ''.to_owned())
	assert editor.document().selected_text() == ' '
	open_tab(mut editor, &second)
	assert editor.document().text() == 'second'
	send(mut editor, 0, 0, 'new '.to_owned())

	scroll := platform.Event{ kind: .scroll, wheel_x: 2 }
	editor.handle_event(&scroll) or { panic(err) }
	editor.frame() or { panic(err) }
	scrolled := editor.window.pixel_checksum() or { panic(err) }
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	editor.frame() or { panic(err) }
	assert editor.window.pixel_checksum() or { panic(err) } == scrolled

	// Save As keeps separately edited documents from targeting the same file.
	send(mut editor, `s`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, 0, 0, alias.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .save_as && editor.status.contains('already open')
	assert os.read_file(first) or { panic(err) } == 'first'
	send(mut editor, platform.key_escape, 0, ''.to_owned())

	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.document().selected_text() == ' '
	assert editor.document().text() == 'edited first'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first'
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'edited first'

	// The real path and its symlink select the same dirty tab.
	click_tab(mut editor, 210)
	assert editor.document().text() == 'new second'
	open_tab(mut editor, &alias)
	assert editor.document().text() == 'edited first'
	send(mut editor, platform.key_tab, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'new second'
	// On case-insensitive filesystems a second spelling can survive real_path.
	alternate_case := os.join_path(*root, 'FIRST.TXT')
	if os.exists(alternate_case) {
		open_tab(mut editor, &alternate_case)
		assert editor.document().text() == 'edited first'
		send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
		assert editor.document().text() == 'new second'
	}

	// The close button on an inactive tab identifies the document it would close.
	click_tab(mut editor, 170)
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edited first'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	click_tab(mut editor, 210)
	send(mut editor, `n`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'scratch'.to_owned())
	send(mut editor, `w`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .confirm_discard
	send(mut editor, `d`, 0, ''.to_owned())
	assert editor.running && editor.document().text() == 'new second'

	// Canceling a later prompt during Quit preserves earlier unsaved buffers.
	send(mut editor, `q`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edited first'
	send(mut editor, `d`, 0, ''.to_owned())
	assert editor.prompt == .confirm_discard && editor.document().text() == 'new second'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.running && editor.document().text() == 'edited first'

	send(mut editor, `q`, platform.mod_control, ''.to_owned())
	send(mut editor, `s`, 0, ''.to_owned())
	assert editor.prompt == .confirm_discard && editor.document().text() == 'new second'
	send(mut editor, `d`, 0, ''.to_owned())
	assert !editor.running
	assert os.read_file(first) or { panic(err) } == 'edited first'
	assert os.read_file(second) or { panic(err) } == 'second'
	println('editor integration: tab state, path aliases, tab close, and multi-document quit passed')
}

fn check_reopen_closed_tabs(root &string) ! {
	first := os.join_path(*root, 'reopen-first.txt')
	second := os.join_path(*root, 'reopen-second.txt')
	third := os.join_path(*root, 'reopen-third.txt')
	alias := os.join_path(*root, 'reopen-alias.txt')
	long_line := 'long '.repeat(32)
	os.write_file(first, 'first')!
	os.write_file(second, long_line + '\néβλ tail\n')!
	os.write_file(third, 'third')!
	os.symlink(second, alias)!
	document := editorapp.open_document(first.clone())!
	mut editor := editorui.new_editor(document, platform.headless(540, 320)!, 540, 320)!
	close_key := platform.mod_control
	reopen_key := platform.mod_control | platform.mod_shift
	editor.open_path(second.clone())!
	editor.open_path(third.clone())!
	editor.open_path(second.clone())!
	send(mut editor, `z`, platform.mod_control | platform.mod_alt, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2, column: 3 })
	send(mut editor, platform.key_left, platform.mod_shift, '')
	assert editor.document().selected_text() == 'β'
	assert editor.document().cursor < editor.document().anchor
	send(mut editor, `w`, close_key, '')
	assert editor.document().text() == 'third'
	updated := 'changed ' + long_line + '\n中界a tail\n'
	os.write_file(second, updated)!
	send(mut editor, `t`, reopen_key, '')
	assert editor.document().text() == updated && !editor.document().is_dirty()
	assert editor.document().selected_text() == '界'
	assert editor.document().cursor < editor.document().anchor
	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_down, 0, '')
	assert editor.document().cursor > 0 && editor.document().position(editor.document().cursor).row == 0
	send(mut editor, platform.key_tab, platform.mod_control, '')
	assert editor.document().text() == 'third'

	// Reopening a path already open through an alias preserves its live edits.
	editor.open_path(second.clone())!
	send(mut editor, `w`, close_key, '')
	editor.open_path(alias)!
	send(mut editor, 0, 0, 'unsaved ')
	editor.open_path(third.clone())!
	send(mut editor, `t`, reopen_key, '')
	assert editor.document().text() == 'unsaved ' + updated
	send(mut editor, `w`, close_key, '')
	assert editor.prompt == .confirm_discard
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `t`, reopen_key, '')
	assert editor.status.contains('No closed file tabs') && editor.document().is_dirty()
	send(mut editor, `w`, close_key, '')
	send(mut editor, `d`, 0, '')
	open_command_palette(mut editor, 'reopen closed tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == updated && !editor.document().is_dirty()

	missing := os.join_path(*root, 'untitled-on-disk.txt')
	editor.open_path(missing.clone())!
	send(mut editor, `w`, close_key, '')
	send(mut editor, `t`, reopen_key, '')
	assert editor.status.contains('No closed file tabs') && !os.exists(missing)
	editor.open_path(third.clone())!
	send(mut editor, `w`, close_key, '')
	editor.open_path(second.clone())!
	send(mut editor, `w`, close_key, '')
	os.rm(second)!
	send(mut editor, `t`, reopen_key, '')
	assert editor.status.contains('reopen-second.txt') && editor.document().text() == 'first'
	send(mut editor, `t`, reopen_key, '')
	assert editor.document().text() == 'third'
	println('editor integration: reopened file tabs, tab order, restored selection and wrap, and discarded edits passed')
}
