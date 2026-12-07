// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn project_click(mut editor editorui.Editor, x f64, y f64) {
	event := platform.Event{ kind: .mouse_down, button: 1, x: x, y: y }
	editor.handle_event(&event) or { panic(err) }
	release := platform.Event{ kind: .mouse_up, button: 1 }
	editor.handle_event(&release) or { panic(err) }
}

fn check_project_browser(root &string) {
	project := os.join_path(*root, 'project')
	source := os.join_path(project, 'src')
	examples := os.join_path(source, 'examples')
	sample := os.join_path(examples, 'sample.v')
	os.mkdir_all(examples) or { panic(err) }
	os.mkdir_all(os.join_path(project, '.git')) or { panic(err) }
	os.symlink(project, os.join_path(project, 'loop')) or { panic(err) }
	os.write_file(os.join_path(project, '.gitignore'), 'build\n') or { panic(err) }
	os.write_file(os.join_path(project, 'z.txt'), 'last\n') or { panic(err) }
	os.write_file(sample, 'abc\nsecond\n') or { panic(err) }
	$if linux {
		os.write_file(os.join_path(project, '\xff.txt'), 'invalid UTF-8 path') or { panic(err) }
	}

	document := editorapp.new_untitled()
	window := platform.headless(800, 300) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 800, 300) or { panic(err) }
	send(mut editor, 0, 0, 'unsaved'.to_owned())
	open_tab(mut editor, &project)
	editor.frame() or { panic(err) }
	assert editor.document().text() == 'unsaved'
	// Source comes before dotfiles. The link to the root and Git metadata
	// would both sort ahead of it if they could be expanded here.
	project_click(mut editor, 34, 50)
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'abc\nsecond\n', editor.status
	assert editor.document().path == os.real_path(sample)

	// The editor's horizontal offset and tab hit targets follow the sidebar.
	prefix := 'ab'
	width := editor.window.caret_x(&prefix, 16, prefix.len) or { panic(err) }
	project_click(mut editor, 236 + 64 + width, 52)
	assert editor.document().cursor == 2
	send(mut editor, 0, 0, '!'.to_owned())
	project_click(mut editor, 250, 16)
	assert editor.document().text() == 'unsaved'
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, 0, 0, 'ignored'.to_owned())
	assert editor.document().text() == 'unsaved'
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'build\n'

	for index in 0 .. 13 {
		name := 'file${index:02}.txt'
		os.write_file(os.join_path(project, name), name) or { panic(err) }
	}
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, platform.key_f5, 0, ''.to_owned())
	wheel := platform.Event{ kind: .scroll, x: 30, y: 60, wheel_y: 1 }
	editor.handle_event(&wheel) or { panic(err) }
	project_click(mut editor, 34, 50)
	assert editor.document().text() == 'file01.txt'
	os.rm(os.join_path(project, 'file02.txt')) or { panic(err) }
	project_click(mut editor, 34, 74)
	assert editor.status.contains('file02.txt')
	assert editor.document().text() == 'file01.txt'

	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'unsaved'
	send(mut editor, platform.key_tab, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'ab!c\nsecond\n'
	editor.frame() or { panic(err) }
	println('editor integration: folder browsing, expansion, refresh, scrolling and tab isolation passed')
}

fn check_project_refresh(root &string) ! {
	project := os.join_path(*root, 'live-project')
	source := os.join_path(project, 'src')
	os.mkdir_all(source)!
	for index in 0 .. 16 {
		name := 'file${index:02}.txt'
		os.write_file(os.join_path(source, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(800, 270)!, 800, 270)!
	editor.open_path(project.clone())!
	project_click(mut editor, 34, 50)
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	editor.frame()!
	before := editor.window.pixel_checksum()!
	os.mkdir(os.join_path(project, 'assets'))!
	os.write_file(os.join_path(source, 'a.txt'), 'added')!
	editor.check_disk_changes()
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'file05.txt', editor.status

	// Insert rows above the viewport after scrolling. The same top file
	// should still be under the first row's mouse target.
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	editor.handle_event(&platform.Event{ kind: .scroll, x: 30, y: 60, wheel_y: 1 })!
	os.mkdir(os.join_path(project, 'alpha'))!
	os.write_file(os.join_path(source, 'b.txt'), 'another')!
	editor.check_disk_changes()
	project_click(mut editor, 34, 50)
	assert editor.document().text() == 'file01.txt', editor.status
	println('editor integration: live project changes preserve the selected path and scroll position')
}
