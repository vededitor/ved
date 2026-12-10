// SPDX-License-Identifier: GPL-3.0-or-later
module main

import editorapp
import editorplatform as platform
import editorui
import os

fn find_project_text(mut editor editorui.Editor, query string) {
	send(mut editor, `f`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.prompt == .project_search
	send(mut editor, 0, 0, query)
	settle_project_search(mut editor)
}

fn settle_project_search(mut editor editorui.Editor) {
	idle := platform.Event{ kind: .none }
	for _ in 0 .. 10 {
		editor.handle_event(&idle) or { panic(err) }
	}
}

fn check_project_folder_search(root &string) ! {
	project := os.join_path(*root, 'folder search project')
	folder := os.join_path(project, 'lib')
	nested := os.join_path(folder, '資料')
	sibling := os.join_path(project, 'library')
	os.mkdir_all(nested)!
	os.mkdir(sibling)!
	buffer := os.join_path(folder, 'draft.txt')
	disk := os.join_path(nested, 'notes.txt')
	outside := os.join_path(sibling, 'outside.txt')
	os.write_file(buffer, 'saved')!
	os.write_file(disk, 'needle on disk')!
	os.write_file(outside, 'needle outside-only')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(buffer.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' needle unsaved')
	editor.open_path(outside.clone())!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 79 })!
	assert editor.prompt == .project_menu
	// Find in Folder is the seventh entry in both menus: Zed's, which opens
	// without a selection, and zed.v's own.
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
	send(mut editor, 0, 0, 'outside-only')
	settle_project_search(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'needle')
	settle_project_search(mut editor)
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(buffer)
	assert editor.document().is_dirty() && editor.document().selected_text() == 'needle'

	reveal_active_project_file(mut editor)
	$if macos {
		send(mut editor, `f`, platform.mod_super | platform.mod_alt | platform.mod_shift, '')
	} $else {
		open_command_palette(mut editor, 'Find in Folder')
		send(mut editor, platform.key_enter, 0, '')
	}
	assert editor.prompt == .project_search
	settle_project_search(mut editor)
	send(mut editor, platform.key_page_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(disk)
	assert editor.document().selected_text() == 'needle'
	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Find in Folder')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
	settle_project_search(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'found')
	assert editor.prompt == .none && editor.document().text() == 'found on disk'
	println('editor integration: folder search includes nested disk files and unsaved buffers while excluding sibling folders')
}

fn check_project_search_options(root &string) ! {
	project := os.join_path(*root, 'project-search-options')
	os.mkdir_all(project)!
	open_file := os.join_path(project, 'open.txt')
	disk_file := os.join_path(project, 'disk.txt')
	os.write_file(open_file, 'disk content')!
	os.write_file(disk_file, '\xef\xbb\xbfhead\r\nπ STRASSE\r\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(disk_file.clone())!
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `w`, platform.mod_control, '')
	editor.open_path(open_file.clone())!
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'draft Straße Straßen STRASSE'.to_owned())
	toggle := platform.mod_control | platform.mod_shift
	find_project_text(mut editor, 'strasse'.to_owned())
	// With Match Case on, nothing matches and Enter keeps the prompt.
	send(mut editor, `c`, toggle, ''.to_owned())
	editor.frame()!
	settle_project_search(mut editor)
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .project_search
	send(mut editor, `c`, toggle, ''.to_owned())
	send(mut editor, `w`, toggle, ''.to_owned())
	editor.frame()!
	settle_project_search(mut editor)
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().is_dirty()
	assert editor.document().selected_text() == 'Straße'
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().selected_text() == 'STRASSE'

	find_project_text(mut editor, 'strasse'.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none && editor.document().path == os.real_path(disk_file)
	assert editor.document().line_ending_label() == 'CRLF'
	assert editor.document().selected_text() == 'STRASSE'
	assert editor.document().bookmark_rows() == [0]
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 1, column: 2 }
	assert os.read_file(open_file)! == 'disk content'
	println('editor integration: project search options, unsaved buffers, and Unicode disk matches passed')
	$if macos { check_project_search_keeps_preview(root)! }
}

fn check_project_search_keeps_preview(root &string) ! {
	project := os.join_path(*root, 'project search preview')
	os.mkdir_all(project)!
	first := os.join_path(project, 'a.txt')
	second := os.join_path(project, 'b.txt')
	os.write_file(first, 'before needle after\n')!
	os.write_file(second, 'second file\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	editor.open_path(project.clone())!
	click_project_file(mut editor, 0, 1)!
	assert editor.document().path == os.real_path(first) && !editor.document().has_selection()
	find_project_text(mut editor, 'needle')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'needle'

	click_project_file(mut editor, 1, 1)!
	assert editor.document().path == os.real_path(second)
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(first) && editor.document().selected_text() == 'needle'
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().path == os.real_path(second)
	println('editor integration: opening a project search match keeps the existing preview tab')
}

fn check_project_text_search(root &string) ! {
	project := os.join_path(*root, 'text-search')
	source := os.join_path(project, 'src')
	os.mkdir_all(source)!
	os.mkdir_all(os.join_path(project, '.git'))!
	open_file := os.join_path(project, 'open.txt')
	draft := os.join_path(project, 'draft.txt')
	disk := os.join_path(source, 'text.txt')
	outside := os.join_path(*root, 'outside.txt')
	stale := os.join_path(project, 'stale.txt')
	os.write_file(open_file, 'old café')!
	os.write_file(disk, '\xef\xbb\xbffirst\r\nπ café café\r\n')!
	os.write_file(outside, 'outside café')!
	os.write_file(os.join_path(project, '.git', 'metadata'), 'ignored café')!
	os.write_file(os.join_path(project, 'data.bin'), 'binary\x00café')!
	os.write_file(stale, 'unique stale phrase')!
	os.symlink(outside, os.join_path(project, 'outside-link.txt'))!
	os.symlink(disk, os.join_path(project, 'inside-link.txt'))!

	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(open_file.clone())!
	send(mut editor, `a`, platform.mod_control, ''.to_owned())
	send(mut editor, 0, 0, 'unsaved café'.to_owned())
	editor.open_path(draft.clone())!
	send(mut editor, 0, 0, 'draft café'.to_owned())
	editor.open_path(outside.clone())!

	find_project_text(mut editor, 'café'.to_owned())
	editor.frame()!
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().text() == 'unsaved café'
	assert editor.document().selected_text() == 'café'
	assert editor.document().is_dirty()

	find_project_text(mut editor, 'café'.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.document().path == draft
	assert editor.document().selected_text() == 'café'

	find_project_text(mut editor, 'café'.to_owned())
	send(mut editor, platform.key_page_down, 0, ''.to_owned())
	send(mut editor, platform.key_page_down, 0, ''.to_owned())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none, editor.status
	assert editor.document().path == os.real_path(disk)
	assert editor.document().line_ending_label() == 'CRLF'
	assert editor.document().selected_text() == 'café'
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 1, column: 7 }

	find_project_text(mut editor, 'unique stale phrase'.to_owned())
	os.write_file(stale, 'changed on disk')!
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .project_search
	assert editor.status.contains('match changed')
	assert editor.document().path == os.real_path(disk)
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	assert editor.document().selected_text() == 'café'
	assert os.read_file(open_file)! == 'old café'
	assert !os.exists(draft)
	println('editor integration: project text search, unsaved buffers, Unicode positions, and stale matches passed')
}
