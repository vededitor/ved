// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn open_picker(mut editor editorui.Editor, query string) {
	send(mut editor, `p`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, query)
}

fn finish_file_scan(mut editor editorui.Editor) {
	idle := platform.Event{ kind: .none }
	for _ in 0 .. 8 {
		editor.handle_event(&idle) or { panic(err) }
	}
}

fn check_file_picker(root &string) {
	project := os.join_path(*root, 'file-picker')
	first := os.join_path(project, 'z-src', 'a')
	second := os.join_path(project, 'z-src', 'b')
	os.mkdir_all(first) or { panic(err) }
	os.mkdir_all(second) or { panic(err) }
	for index in 0 .. 530 {
		os.write_file(os.join_path(project, 'noise${index:03}.txt'), '') or { panic(err) }
	}
	unicode := os.join_path(first, '東京Config.v')
	duplicate := os.join_path(second, 'shared.txt')
	stale := os.join_path(project, 'z-obsolete.txt')
	os.write_file(unicode, 'config') or { panic(err) }
	os.write_file(os.join_path(first, 'shared.txt'), 'first') or { panic(err) }
	os.write_file(duplicate, 'second') or { panic(err) }
	os.write_file(stale, 'obsolete') or { panic(err) }

	document := editorapp.new_untitled()
	window := platform.headless(800, 360) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 800, 360) or { panic(err) }
	send(mut editor, `p`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .open
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	send(mut editor, 0, 0, 'scratch'.to_owned())
	editor.open_path(project.clone()) or { panic(err) }

	open_picker(mut editor, '東京cfg'.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .file_picker && editor.document().text() == 'scratch'
	finish_file_scan(mut editor)
	editor.frame() or { panic(err) }
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none
	assert editor.document().text() == 'config'
	assert editor.document().path == os.real_path(unicode)
	send(mut editor, 0, 0, 'edited '.to_owned())

	open_picker(mut editor, 'z-src/shared'.to_owned())
	finish_file_scan(mut editor)
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'second'
	assert editor.document().path == os.real_path(duplicate)
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'scratch'

	open_picker(mut editor, 'not a match'.to_owned())
	finish_file_scan(mut editor)
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, '東京cfg'.to_owned())
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'edited config'
	assert editor.document().is_dirty()

	open_picker(mut editor, 'obsolete'.to_owned())
	finish_file_scan(mut editor)
	os.rm(stale) or { panic(err) }
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .file_picker
	assert editor.status.contains('z-obsolete.txt')
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().text() == 'edited config'
	println('editor integration: incremental fuzzy file search, Unicode paths, duplicate names, and stale results passed')
}
