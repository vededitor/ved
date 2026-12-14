// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os
import time

fn project_left(width int) f64 {
	$if macos {
		return f64(width) - if width * 2 / 5 < 240 { f64(width * 2 / 5) } else { 240.0 }
	} $else {
		return 0
	}
}

fn project_click(mut editor editorui.Editor, x f64, y f64) {
	event := platform.Event{ kind: .mouse_down, button: 1, x: x, y: y }
	editor.handle_event(&event) or { panic(err) }
	release := platform.Event{ kind: .mouse_up, button: 1 }
	editor.handle_event(&release) or { panic(err) }
}

fn open_selected_project_file(mut editor editorui.Editor) {
	$if macos {
		send(mut editor, ` `, 0, ' ')
		send(mut editor, platform.key_escape, 0, '')
	} $else {
		send(mut editor, platform.key_enter, 0, '')
	}
}

fn check_open_relative_paths(root &string) ! {
	project := os.join_path(*root, 'relative path project')
	source := os.join_path(project, 'src')
	nested := os.join_path(source, 'nested')
	os.mkdir_all(nested)!
	active := os.join_path(nested, 'working.txt')
	sibling := os.join_path(nested, 'mémo notes.txt')
	literal := sibling + ':2'
	parent := os.join_path(source, 'guide.txt')
	root_file := os.join_path(project, 'working.txt')
	working_file := os.join_path(*root, 'working.txt')
	os.write_file(active, 'nested')!
	os.write_file(sibling, 'first\n東京\nlast\n')!
	os.write_file(literal, 'literal colon')!
	os.write_file(parent, 'first\nsecond\nthird\nlast\n')!
	os.write_file(root_file, 'project root')!
	os.write_file(working_file, 'working directory')!

	old_directory := os.getwd()
	os.chdir(*root)!
	defer { os.chdir(old_directory) or { panic(err) } }
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(640, 459)!, 640, 459)!
	relative_working := './working.txt'
	open_tab(mut editor, &relative_working)
	assert editor.document().path == os.real_path(working_file)
	editor.open_path(active.clone())!
	positioned := './mémo notes.txt:2:2'
	open_tab(mut editor, &positioned)
	assert editor.document().path == os.real_path(sibling)
	assert editor.document().cursor == 'first\n東'.len
	with_colon := './mémo notes.txt:2'
	open_tab(mut editor, &with_colon)
	assert editor.document().path == os.real_path(literal)
	assert editor.document().text() == 'literal colon'

	editor.open_path(project.clone())!
	with_range := '..//guide.txt:2-3'
	open_tab(mut editor, &with_range)
	assert editor.document().path == os.real_path(parent)
	assert editor.document().selected_text() == 'second\nthird\n'
	bare := 'working.txt'
	open_tab(mut editor, &bare)
	assert editor.document().path == os.real_path(working_file)
	editor.open_path(active.clone())!
	draft := './draft.txt'
	draft_destination := os.join_path(os.real_path(nested), 'draft.txt')
	open_tab(mut editor, &draft)
	assert editor.document().path == draft_destination && !os.exists(draft_destination)
	open_tab(mut editor, &relative_working)
	assert editor.document().path == os.real_path(active)
	open_tab(mut editor, &draft)
	send(mut editor, 0, 0, 'new draft')
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(draft_destination)! == 'new draft'
	editor.open_path(relative_working.clone())!
	assert editor.document().path == os.real_path(working_file)

	send(mut editor, `n`, platform.mod_control, '')
	open_tab(mut editor, &relative_working)
	assert editor.document().path == os.real_path(root_file)
	editor.open_path(active.clone())!
	active_directory := '.'
	open_tab(mut editor, &active_directory)
	send(mut editor, `n`, platform.mod_control, '')
	open_tab(mut editor, &relative_working)
	assert editor.document().path == os.real_path(active)
	parent_directory := '..'
	open_tab(mut editor, &parent_directory)
	assert editor.document().path == os.real_path(active)
	send(mut editor, `n`, platform.mod_control, '')
	relative_guide := './guide.txt'
	open_tab(mut editor, &relative_guide)
	assert editor.document().path == os.real_path(parent)
	println('editor integration: typed relative paths follow the active file, project, or working directory')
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
	window := platform.headless(800, 339) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 800, 339) or { panic(err) }
	send(mut editor, 0, 0, 'unsaved'.to_owned())
	open_tab(mut editor, &project)
	editor.frame() or { panic(err) }
	assert editor.document().text() == 'unsaved'
	// Source comes before dotfiles. The link to the root and Git metadata
	// would both sort ahead of it if they could be expanded here.
	project_click(mut editor, project_left(editor.window.width) + 34, 79)
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	send(mut editor, platform.key_right, 0, ''.to_owned())
	open_selected_project_file(mut editor)
	assert editor.document().text() == 'abc\nsecond\n', editor.status
	assert editor.document().path == os.real_path(sample)

	// The editor's horizontal offset and tab hit targets follow the sidebar.
	prefix := 'ab'
	width := editor.window.caret_x(&prefix, editorui.default_editor_font_size, prefix.len) or { panic(err) }
	pane_left := $if macos { 0 } $else { 236 }
	project_click(mut editor, int(editor.text_left()) + width, 116)
	assert editor.document().cursor == 2
	send(mut editor, 0, 0, '!'.to_owned())
	project_click(mut editor, pane_left + 14, 51)
	assert editor.document().text() == 'unsaved'
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, 0, 0, 'ignored'.to_owned())
	assert editor.document().text() == 'unsaved'
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_left, 0, ''.to_owned())
	send(mut editor, platform.key_down, 0, ''.to_owned())
	open_selected_project_file(mut editor)
	assert editor.document().text() == 'build\n'

	for index in 0 .. 13 {
		name := 'file${index:02}.txt'
		os.write_file(os.join_path(project, name), name) or { panic(err) }
	}
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, platform.key_f5, 0, ''.to_owned())
	wheel := platform.Event{ kind: .scroll, x: project_left(editor.window.width) + 30, y: 89, wheel_y: 1 }
	editor.handle_event(&wheel) or { panic(err) }
	project_click(mut editor, project_left(editor.window.width) + 34, 79)
	assert editor.document().text() == 'file01.txt'
	os.rm(os.join_path(project, 'file02.txt')) or { panic(err) }
	project_click(mut editor, project_left(editor.window.width) + 34, 103)
	assert editor.status.contains('file02.txt')
	assert editor.document().text() == 'file01.txt'

	send(mut editor, `e`, platform.mod_control | platform.mod_shift, ''.to_owned())
	next_tab(mut editor)
	assert editor.document().text() == 'unsaved'
	next_tab(mut editor)
	assert editor.document().text() == 'ab!c\nsecond\n'
	editor.frame() or { panic(err) }
	println('editor integration: folder browsing, expansion, refresh, scrolling and tab isolation passed')
}

fn check_auto_reveal_project_file(root &string) ! {
	project := os.join_path(*root, 'auto reveal project')
	nested := os.join_path(project, 'src', 'nested')
	os.mkdir_all(nested)!
	init_project_test_repository(&project)!
	first := os.join_path(project, 'a.txt')
	second := os.join_path(project, 'b.txt')
	target := os.join_path(nested, 'target.txt')
	neighbor := os.join_path(nested, 'z-neighbor.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(target, 'target')!
	os.write_file(neighbor, 'neighbor')!
	for index in 0 .. 15 {
		os.write_file(os.join_path(nested, 'file${index:02}.txt'), '')!
	}
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 309)!, 680, 309)!
	editor.open_path(project.clone())!
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(second)
	editor.open_path(target.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' edited')
	assert editor.document().text() == 'target edited'

	shortcut := platform.mod_control | platform.mod_shift
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(neighbor)
	send(mut editor, `e`, shortcut, '')
	send(mut editor, `e`, shortcut, '')
	editor.open_path(target.clone())!
	send(mut editor, `e`, shortcut, '')
	editor.frame()!
	assert editor.document().path == os.real_path(target)
	assert editor.document().text() == 'target edited' && editor.document().is_dirty()
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(neighbor)

	// A named draft joins the tree on its first save.
	new_folder := os.join_path(project, 'new')
	os.mkdir(new_folder)!
	draft := os.join_path(new_folder, 'draft.txt')
	peer := os.join_path(new_folder, 'peer.txt')
	os.write_file(peer, 'peer')!
	editor.open_path(draft.clone())!
	send(mut editor, 0, 0, 'saved draft')
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(draft)! == 'saved draft'
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(peer)
	println('editor integration: project selection follows active tabs, hidden sidebars, and first saves')
}

fn check_project_natural_order(root &string) ! {
	project := os.join_path(*root, 'natural project order')
	os.mkdir_all(project)!
	for name in ['file10.txt', 'file02.txt', 'file2.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	for index, name in ['file2.txt', 'file02.txt', 'file10.txt'] {
		project_click(mut editor, project_left(editor.window.width) + 64, 79 + index * 24)
		assert editor.document().text() == name
	}

	nested := os.join_path(project, 'packages')
	os.mkdir_all(os.join_path(nested, 'group10'))!
	os.mkdir(os.join_path(nested, 'Group2'))!
	for name in ['文10.v', 'sample.Ö', 'README.md', 'fixture.2', '文2.v', 'sample.ä',
		'readme.txt', 'fixture.10', '.env'] {
		os.write_file(os.join_path(nested, name), '')!
	}
	mut tree := editorapp.open_project_tree(project.clone())!
	tree.toggle(0)!
	assert tree.entries.map(it.name) == ['packages', 'Group2', 'group10', '.env', 'fixture.10',
		'fixture.2', 'readme.txt', 'README.md', 'sample.ä', 'sample.Ö', '文2.v', '文10.v',
		'file2.txt', 'file02.txt', 'file10.txt']
	os.write_file(os.join_path(nested, '文3.v'), '')!
	assert tree.check_disk()
	assert tree.entries[10].name == '文2.v'
	assert tree.entries[11].name == '文3.v'
	assert tree.entries[12].name == '文10.v'
	println('editor integration: project rows sort numbered names, folders, stems, and Unicode extensions on open and refresh')
}

fn click_project_file(mut editor editorui.Editor, row int, count int) ! {
	editor.handle_event(&platform.Event{
		kind: .mouse_down
		button: 1
		click_count: count
		x: project_left(editor.window.width) + 64
		y: 79 + row * 24
	})!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
}

fn check_project_preview_tabs(root &string) ! {
	project := os.join_path(*root, 'project preview tabs')
	os.mkdir_all(project)!
	for name in ['a.txt', 'b.txt', 'c.txt', 'd.txt', 'e.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	editor.open_path(project.clone())!
	click_project_file(mut editor, 0, 1)!
	assert editor.document().text() == 'a.txt'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_end, platform.mod_shift, '')
	assert editor.document().selected_text() == 'a.txt'
	click_project_file(mut editor, 1, 1)!
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'
	// Zed's Ctrl+- goes back; Alt+Cmd+[ folds.
	send(mut editor, `-`, platform.mod_control, '')
	assert editor.document().text() == 'a.txt'
	assert editor.document().selected_text() == 'a.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'a.txt'
	send(mut editor, `-`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().text() == 'b.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'

	// An explicit open keeps B, and the edit keeps C when D is previewed.
	click_project_file(mut editor, 1, 2)!
	click_project_file(mut editor, 2, 1)!
	project_click(mut editor, 64, 114)
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, 0, 0, 'edit ')
	assert editor.document().is_dirty()
	click_project_file(mut editor, 3, 1)!
	assert editor.document().text() == 'd.txt'
	// Focus stayed in the sidebar, so the arrow key selects the next row.
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().text() == 'e.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().path == os.real_path(os.join_path(project, 'c.txt'))
	assert editor.document().text() == 'edit c.txt' && editor.document().is_dirty()

	// A previously closed permanent tab restores its state when previewed.
	send(mut editor, `2`, platform.mod_super, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, `w`, platform.mod_super, '')
	click_project_file(mut editor, 1, 1)!
	assert editor.document().text() == 'b.txt' && editor.document().cursor == 1
	println('editor integration: macOS previews reuse a tab, restore history and view state, and keep explicit opens and edits')
	check_reopened_project_preview(root)!
	check_project_keyboard_previews(root)!
}

fn check_project_keyboard_previews(root &string) ! {
	project := os.join_path(*root, 'keyboard preview project')
	nested := os.join_path(project, 'source', '工具')
	os.mkdir_all(nested)!
	first := os.join_path(nested, 'Plan2.md')
	second := os.join_path(nested, 'Plan10.md')
	os.write_file(first, 'second plan')!
	os.write_file(second, 'tenth plan')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	editor.open_path(project.clone())!
	send(mut editor, ` `, 0, ' ')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, ` `, platform.mod_shift, ' ')
	assert editor.document().path.len == 0 && editor.document().text() == ''
	send(mut editor, ` `, 0, ' ')
	assert editor.document().path == os.real_path(first)
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, ` `, 0, ' ')
	assert editor.document().path == os.real_path(second)
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(second)

	open_command_palette(mut editor, 'Close Other Tabs')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'tenth plan'
	send(mut editor, `e`, platform.mod_super | platform.mod_shift, '')
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, ` `, 0, ' ')
	assert editor.document().path == os.real_path(first)
	send(mut editor, `1`, platform.mod_super, '')
	assert editor.document().path == os.real_path(second)
	println('editor integration: Space previews files in a nested Unicode project and Close Other Tabs keeps the surviving preview')
}

fn check_reopened_project_preview(root &string) ! {
	project := os.join_path(*root, 'reopen project preview')
	os.mkdir_all(project)!
	first := os.join_path(project, 'a.txt')
	second := os.join_path(project, 'b.txt')
	os.write_file(first, 'first\nalpha\nlast')!
	os.write_file(second, 'second')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	control := platform.mod_control
	enter := platform.key_enter
	editor.open_path(project.clone())!
	editor.open_path(first + ':2:1')!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, enter, 0, '')
	send(mut editor, `w`, control, '')

	os.write_file(first, 'first\nbravo\nlast')!
	click_project_file(mut editor, 0, 1)!
	assert editor.document().text() == 'first\nbravo\nlast'
	assert editor.document().selected_text() == 'bravo' && editor.document().read_only
	assert editor.document().bookmark_rows() == [1]
	click_project_file(mut editor, 1, 1)!
	assert editor.document().path == os.real_path(second)
	click_project_file(mut editor, 0, 1)!
	assert editor.document().selected_text() == 'bravo' && editor.document().read_only

	open_command_palette(mut editor, 'Reopen Closed Tab')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(first)
	click_project_file(mut editor, 1, 1)!
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(first)
	assert editor.document().selected_text() == 'bravo' && editor.document().bookmark_rows() == [1]
	println('editor integration: previews restore recently closed tab state and Reopen Closed Tab keeps the tab')
}

fn wait_for_project_expansion(mut editor editorui.Editor) ! {
	deadline := time.sys_mono_now() + 5 * time.second
	for editor.status == 'Expanding project folders…' && time.sys_mono_now() < deadline {
		editor.run_step()!
	}
	assert editor.status == '', editor.status
}

fn check_recursive_project_expansion(root &string) ! {
	project := os.join_path(*root, 'recursive project expansion')
	alpha := os.join_path(project, 'alpha')
	beta := os.join_path(project, 'beta')
	nested := os.join_path(alpha, 'chain', '深い')
	os.mkdir_all(nested)!
	os.mkdir_all(os.join_path(beta, 'nested'))!
	alpha_file := os.join_path(nested, 'deep.txt')
	beta_file := os.join_path(beta, 'sibling.txt')
	os.write_file(alpha_file, 'deep')!
	os.write_file(beta_file, 'sibling')!
	os.write_file(os.join_path(alpha, 'shallow.txt'), '')!
	os.write_file(os.join_path(beta, 'nested', 'below.txt'), '')!
	os.symlink(beta, os.join_path(alpha, 'directory-link'))!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	editor.open_path(project.clone())!
	left := project_left(editor.window.width)

	// Expand from the folder's context menu and open its deepest file.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: left + 57, y: 79 })!
	assert editor.prompt == .project_menu
	$if macos {
		// Zed's menu ends with a folder's Expand All and Collapse All.
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, platform.key_up, 0, '')
	} $else {
		for _ in 0 .. 4 { send(mut editor, platform.key_down, 0, '') }
	}
	send(mut editor, platform.key_enter, 0, '')
	wait_for_project_expansion(mut editor)!
	deep_row := $if macos { 127.0 } $else { 151.0 }
	project_click(mut editor, left + 80, deep_row)
	assert editor.document().path == os.real_path(alpha_file)

	// Option-click collapses the same branch without disturbing the open tab.
	editor.handle_event(&platform.Event{
		kind: .mouse_down
		button: 1
		modifiers: platform.mod_alt
		x: left + 58
		y: 79
	})!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	assert editor.document().path == os.real_path(alpha_file)
	project_click(mut editor, left + 80, deep_row)
	assert editor.document().path == os.real_path(alpha_file)

	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, platform.key_right, shortcut, '')
	wait_for_project_expansion(mut editor)!
	send(mut editor, platform.key_end, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(beta_file)
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, platform.key_left, shortcut, '')
	// A collapse issued before the next event-loop step cancels the scan.
	send(mut editor, platform.key_right, shortcut, '')
	send(mut editor, platform.key_left, shortcut, '')
	editor.run_step()!
	project_click(mut editor, left + 80, deep_row)
	assert editor.document().path == os.real_path(beta_file)
	println('editor integration: project menu and shortcuts expand branches recursively and collapse without closing files')
}

fn check_compact_project_folders(root &string) ! {
	project := os.join_path(*root, 'compact folders')
	nested := os.join_path(project, 'alpha', 'beta', 'gamma')
	os.mkdir_all(nested)!
	file := os.join_path(nested, 'notes.txt')
	os.write_file(file, 'notes')!
	os.write_file(os.join_path(project, 'z-other.txt'), 'other')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	editor.frame()!
	x := project_left(editor.window.width) + 20
	project_click(mut editor, x, 79)
	project_click(mut editor, x, 103)
	assert editor.document().path == os.real_path(file)
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' edit')

	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_left, 0, '')
	send(mut editor, platform.key_f2, 0, '')
	assert editor.prompt == .rename_project_entry
	send(mut editor, 0, 0, 'renamed')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && !os.exists(nested)
	updated := os.join_path(project, 'alpha', 'renamed')
	updated_file := os.join_path(updated, 'gamma', 'notes.txt')
	assert editor.document().path == os.real_path(updated_file)
	assert editor.document().text() == 'notes edit' && editor.document().is_dirty()

	// The extra child splits the compact row after the renamed directory.
	peer := os.join_path(updated, 'peer.txt')
	os.write_file(peer, 'peer')!
	editor.check_disk_changes()
	editor.frame()!
	project_click(mut editor, x, 127)
	assert editor.document().path == os.real_path(updated_file)
	os.rm(peer)!
	editor.check_disk_changes()
	project_click(mut editor, x, 103)
	assert editor.document().path == os.real_path(updated_file)
	println('editor integration: macOS compact folders open, rename individual components, and refold after disk changes')
}

fn check_project_folder_folding(root &string) ! {
	project := os.join_path(*root, 'manual folder folding')
	nested := os.join_path(project, 'alpha', '資料', 'gamma')
	os.mkdir_all(nested)!
	file := os.join_path(nested, 'notes.txt')
	peer := os.join_path(project, 'z-other.txt')
	os.write_file(file, 'notes')!
	os.write_file(peer, 'other')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	x := project_left(editor.window.width) + 20
	project_click(mut editor, x, 79)
	project_click(mut editor, x, 103)
	assert editor.document().path == os.real_path(file)
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' edit')
	menu := platform.Event{ kind: .mouse_down, button: 3, x: x, y: 79 }
	editor.handle_event(&menu)!
	assert editor.prompt == .project_menu
	// Unfold Directory follows New File, New Folder, Reveal in Finder, Open
	// in Default App, Open in Terminal and Find in Folder in Zed's menu,
	// which opens without a selection.
	for _ in 0 .. $if macos { 7 } $else { 10 } { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'notes edit'
	editor.open_path(peer.clone())!
	project_click(mut editor, x, 151)
	assert editor.document().path == os.real_path(file) && editor.document().is_dirty()

	editor.handle_event(&menu)!
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_f2, 0, '')
	assert editor.prompt == .rename_project_entry
	send(mut editor, 0, 0, 'renamed')
	send(mut editor, platform.key_enter, 0, '')
	updated := os.join_path(project, 'renamed', '資料', 'gamma', 'notes.txt')
	assert editor.document().path == os.real_path(updated) && editor.document().is_dirty()
	os.write_file(os.join_path(project, 'z-extra.txt'), 'extra')!
	editor.check_disk_changes()
	editor.open_path(peer.clone())!
	project_click(mut editor, x, 151)
	assert editor.document().path == os.real_path(updated)

	project_click(mut editor, x, 79)
	open_command_palette(mut editor, 'Fold Directory')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'notes edit'
	editor.open_path(peer.clone())!
	project_click(mut editor, x, 79)
	project_click(mut editor, x, 79)
	project_click(mut editor, x, 103)
	assert editor.document().path == os.real_path(updated) && editor.document().is_dirty()
	println('editor integration: directory folding preserves edits and survives rename, refresh, and collapse')
}

fn check_project_indent_guides(root &string) ! {
	project := os.join_path(*root, 'sidebar indent guides')
	source := os.join_path(project, 'source')
	nested := os.join_path(source, '工具', 'core')
	os.mkdir_all(nested)!
	os.write_file(os.join_path(source, 'sibling.txt'), 'sibling')!
	for index in 0 .. 12 {
		os.write_file(os.join_path(nested, 'file${index:02}-with-a-long-document-name.txt'), 'file')!
	}
	file := os.join_path(nested, 'file00-with-a-long-document-name.txt')
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	left := project_left(editor.window.width)
	project_click(mut editor, left + 64, 79)
	project_click(mut editor, left + 64, 103)
	project_click(mut editor, left + 64, 127)
	assert editor.document().path == os.real_path(file)
	editor.frame()!
	baseline := editor.window.pixel_checksum()!
	// The selected file emphasizes its parent. Hovering its other guide changes
	// that guide's color without changing the row selection or the tooltip.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 36, y: 127 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != baseline
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 46, y: 127 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline

	editor.handle_event(&platform.Event{ kind: .scroll, x: left + 48, y: 79, wheel_y: 1, wheel_x: 0.25 })!
	editor.frame()!
	editor.handle_event(&platform.Event{
		kind: .mouse_down
		button: 1
		modifiers: platform.mod_alt
		x: left + 56 - 8
		y: 127
	})!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1 })!
	assert editor.document().path == os.real_path(file)
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(os.join_path(source, 'sibling.txt'))
	println('editor integration: macOS indent guides highlight branches and Option-click collapses a scrolled compact folder')
}

fn check_project_sticky_rows(root &string) ! {
	project := os.join_path(*root, 'pinned project parents')
	source := os.join_path(project, 'source')
	nested := os.join_path(source, '工具', 'core')
	os.mkdir_all(nested)!
	os.write_file(os.join_path(source, 'sibling.txt'), '')!
	for index in 0 .. 15 {
		os.write_file(os.join_path(nested, 'file${index:02}.txt'), 'entry ${index}')!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	left := project_left(editor.window.width)
	project_click(mut editor, left + 64, 79)
	project_click(mut editor, left + 64, 103)
	wheel := platform.Event{ kind: .scroll, x: left + 64, y: 129, wheel_y: 1 }
	editor.handle_event(&wheel)!
	editor.frame()!
	// Clicking the second pinned row returns to the expanded compact folder.
	project_click(mut editor, left + 49, 103)
	assert editor.document().path.len == 0
	project_click(mut editor, left + 64, 127)
	assert editor.document().text() == 'entry 0'

	// The row under the context menu is the pinned parent, even if the
	// actual list row at the same position is a file.
	editor.handle_event(&wheel)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: left + 32, y: 103 })!
	assert editor.prompt == .project_menu
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_f2, 0, '')
	assert editor.prompt == .rename_project_entry
	send(mut editor, 0, 0, 'renamed')
	send(mut editor, platform.key_enter, 0, '')
	renamed := os.join_path(source, '工具', 'renamed')
	assert os.is_dir(renamed) && !os.exists(nested)
	assert editor.document().path == os.real_path(os.join_path(renamed, 'file00.txt'))

	// Keyboard reveal must scroll a file clear of the pinned header.
	editor.handle_event(&wheel)!
	reveal_active_project_file(mut editor)
	project_click(mut editor, left + 70, 127)
	assert editor.document().path == os.real_path(os.join_path(renamed, 'file00.txt'))
	println('editor integration: macOS pinned parents follow compact folders, context actions, and keyboard reveal')
}

fn init_project_test_repository(project &string) !bool {
	mut init := os.new_process('/usr/bin/env'.to_owned())
	defer { init.close() }
	init.set_args(['git', '-C', (*project).clone(), 'init', '-q'])
	init.set_redirect_stdio()
	init.wait()
	if init.code == 127 { return false }
	if init.code != 0 { return error(init.stderr_slurp()) }
	return true
}

fn check_auto_reveal_git_ignored_file(root &string) ! {
	project := os.join_path(*root, 'auto reveal Git worktree')
	ignored_folder := os.join_path(project, 'ignored')
	os.mkdir_all(ignored_folder)!
	if !init_project_test_repository(&project)! { return }
	os.write_file(os.join_path(project, '.gitignore'), 'ignored/\n')!
	path := os.join_path(ignored_folder, ':cache[1].txt')
	os.write_file(path, '')!
	canonical_path := os.real_path(path)
	mut tree := editorapp.open_project_tree(os.real_path(project))!
	assert tree.reveal_activated_file(&canonical_path) == none
	assert tree.entries.len == 2 && !tree.entries[0].expanded
	row := tree.reveal_file(&canonical_path)!
	assert tree.entries[row].path == canonical_path
	assert (tree.reveal_activated_file(&canonical_path) or { panic('Expected a visible row') }) == row
	println('editor integration: Git ignored files stay collapsed until explicitly revealed')
}

fn run_project_test_git(root &string, args []string) ! {
	mut process := os.new_process('/usr/bin/env'.to_owned())
	defer { process.close() }
	mut argv := ['git', '-C', root.clone(), '-c', 'user.name=Editor Test', '-c',
		'user.email=editor-test@example.invalid', '-c', 'commit.gpgsign=false', '-c',
		'core.hooksPath=/dev/null']
	argv << args
	process.set_args(argv)
	process.set_redirect_stdio()
	process.wait()
	if process.code != 0 { return error(process.stderr_slurp()) }
}

fn check_project_git_status(root &string) ! {
	repository := os.join_path(*root, 'Git label worktree')
	project := os.join_path(repository, 'project')
	branch := os.join_path(project, 'nested')
	ignored := os.join_path(project, 'ignored')
	os.mkdir_all(branch)!
	os.mkdir_all(ignored)!
	if !init_project_test_repository(&repository)! { return }
	changed := os.join_path(branch, 'written.txt')
	deleted := os.join_path(branch, 'deleted.txt')
	clean := os.join_path(project, 'clean.txt')
	renamed := os.join_path(project, 'renamed.txt')
	rename_source := os.join_path(project, 'original.txt')
	cache_file := os.join_path(ignored, 'cache.txt')
	untracked := os.join_path(project, '注記\nnew.txt')
	os.write_file(os.join_path(repository, '.gitignore'), 'ignored/\n')!
	for path in [changed.clone(), deleted.clone(), clean.clone(), rename_source.clone(), cache_file.clone()] {
		os.write_file(path, 'original')!
	}
	run_project_test_git(&repository, ['add', '.'])!
	run_project_test_git(&repository, ['commit', '-qm', 'fixture'])!
	os.write_file(changed, 'modified')!
	os.write_file(untracked, 'new')!
	os.rm(deleted)!
	run_project_test_git(&repository, ['mv', 'project/original.txt', 'project/renamed.txt'])!
	mut tree := editorapp.open_project_tree(project.clone())!
	deadline := time.sys_mono_now() + 4 * time.second
	mut completed := false
	for time.sys_mono_now() < deadline {
		if tree.poll_git_status(time.sys_mono_now() / 1_000_000, true) {
			completed = true
			break
		}
		time.sleep(10 * time.millisecond)
	}
	assert completed
	assert tree.git_status(&changed) == .modified
	assert tree.git_status(&branch) == .deleted
	assert tree.git_status(&cache_file) == .ignored
	assert tree.git_status(&untracked) == .created
	assert tree.git_status(&clean) == .clean && tree.git_status(&renamed) == .clean

	// The editor applies the worktree result while the folder stays open.
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(740, 459)!, 740, 459)!
	editor.open_path(project.clone())!
	editor.frame()!
	baseline := editor.window.pixel_checksum()!
	wait_until := time.sys_mono_now() + 4 * time.second
	for editor.window.pixel_checksum()! == baseline && time.sys_mono_now() < wait_until {
		editor.run_step()!
	}
	dirty := editor.window.pixel_checksum()!
	assert dirty != baseline
	run_project_test_git(&repository, ['add', '-A'])!
	run_project_test_git(&repository, ['commit', '-qm', 'changes'])!
	clean_deadline := time.sys_mono_now() + 4 * time.second
	for editor.window.pixel_checksum()! == dirty && time.sys_mono_now() < clean_deadline {
		editor.run_step()!
	}
	assert editor.window.pixel_checksum()! != dirty
	assert editor.document().path.len == 0
	println('editor integration: Git status colors appeared in an open subfolder, including changed descendants and ignored paths')
}

fn check_project_resize(root &string) ! {
	width := 800
	height := 339
	project := os.join_path(*root, 'resizable-project')
	os.mkdir_all(project)!
	path := os.join_path(project, 'filename.txt')
	os.write_file(path, 'project file')!
	mut editor := editorui.new_editor(editorapp.new_document('selected text')!, platform.headless(width, height)!, width, height)!
	send(mut editor, `a`, platform.mod_control, '')
	editor.open_path(project.clone())!
	editor.frame()!
	original := editor.window.pixel_checksum()!
	start := $if macos { project_left(width) + 1 } $else { 235.0 }
	end := $if macos { start - 120 } $else { start + 120 }
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: start, y: 119 })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: end, y: 119 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != original
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: end, y: 119 })!
	assert editor.document().selected_text() == 'selected text'
	editor.frame()!
	resized := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: start, y: 119 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == resized

	// The preferred width survives hiding and a temporary window-width limit.
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	editor.handle_event(&platform.Event{ kind: .resize, width: 350, height: height })!
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	editor.handle_event(&platform.Event{ kind: .resize, width: width, height: height })!
	project_click(mut editor, (start + end) / 2, 79)
	assert editor.document().path == os.real_path(path)
	println('editor integration: resizing the sidebar preserves the selection and updates project hit targets')
}

fn check_project_horizontal_scroll(root &string) ! {
	width := 680
	height := 359
	project := os.join_path(*root, 'wide project labels')
	os.mkdir_all(project)!
	long_path := os.join_path(project, 'long-document-name-for-project-sidebar.txt')
	os.write_file(long_path, 'project file')!
	os.write_file(os.join_path(project, 'short.txt'), '')!
	mut editor := editorui.new_editor(editorapp.new_document('selected text')!, platform.headless(width, height)!, width, height)!
	send(mut editor, `a`, platform.mod_control, '')
	editor.open_path(project.clone())!
	editor.frame()!
	left := project_left(width)
	baseline := editor.window.pixel_checksum()!
	right := platform.Event{ kind: .scroll, x: left + 48, y: 79, wheel_x: 1000 }
	back := platform.Event{ kind: .scroll, x: left + 48, y: 79, wheel_x: -1000 }
	editor.handle_event(&right)!
	editor.frame()!
	panned := editor.window.pixel_checksum()!
	assert panned != baseline
	editor.handle_event(&right)!
	editor.frame()!
	assert editor.window.pixel_checksum()! == panned
	editor.handle_event(&back)!
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline

	// Dragging the thumb beyond the track gives the same endpoint as the wheel.
	track_y := f64(height - 35)
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: left + 14, y: track_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 260, y: track_y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: left + 260, y: track_y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == panned
	project_click(mut editor, left + 14, track_y)
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline
	assert editor.document().selected_text() == 'selected text'

	// Widening the sidebar clamps the existing offset when every row fits.
	editor.handle_event(&right)!
	divider := $if macos { left + 1 } $else { 235.0 }
	wider := $if macos { divider - 173 } $else { divider + 173 }
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: divider, y: 119 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: wider, y: 119 })!
	editor.frame()!
	resized := editor.window.pixel_checksum()!
	editor.handle_event(&right)!
	editor.frame()!
	assert editor.window.pixel_checksum()! == resized

	// Removing the widest row invalidates the measured extent after a refresh.
	current_divider := $if macos { 273.0 } $else { 407.0 }
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: current_divider, y: 119 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: divider, y: 119 })!
	editor.handle_event(&right)!
	editor.frame()!
	assert editor.window.pixel_checksum()! != resized
	os.rm(long_path)!
	editor.check_disk_changes()
	editor.frame()!
	shortened := editor.window.pixel_checksum()!
	editor.handle_event(&right)!
	editor.frame()!
	assert editor.window.pixel_checksum()! == shortened
	println('editor integration: project horizontal wheel and thumb scroll clamp after resize and disk changes')
}

fn check_scrolled_compact_project_component(root &string) ! {
	project := os.join_path(*root, 'wide compact folders')
	first := os.join_path(project, 'long-parent-directory-with-nested-project-content')
	middle := os.join_path(first, 'long-folder-for-editor-and-tool-configuration')
	leaf := os.join_path(middle, 'leaf')
	os.mkdir_all(leaf)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	editor.frame()!
	left := project_left(editor.window.width)
	editor.handle_event(&platform.Event{ kind: .scroll, x: left + 48, y: 79, wheel_x: 1000 })!
	label := 'leaf'
	delimiter := '/'
	leaf_width := editor.window.measure_ui_text(&label, 13)!.width
	slash_width := editor.window.measure_ui_text(&delimiter, 13)!.width
	middle_x := f64(editor.window.width) - 12 - leaf_width - slash_width - 6
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: middle_x, y: 79 })!
	assert editor.prompt == .project_menu
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_f2, 0, '')
	assert editor.prompt == .rename_project_entry
	send(mut editor, 0, 0, 'renamed')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && !os.exists(middle)
	assert os.is_dir(os.join_path(first, 'renamed', 'leaf'))
	println('editor integration: scrolled macOS compact folders target the component under the pointer')
}

fn check_project_path_tooltip(root &string) ! {
	project := os.join_path(*root, 'project path tooltips')
	os.mkdir_all(project)!
	name := '01-詳細-project-configuration-for-local-development-instructions.txt'
	os.write_file(os.join_path(project, name), '')!
	os.write_file(os.join_path(project, 'short.txt'), '')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(640, 359)!, 640, 359)!
	editor.open_path(project.clone())!
	editor.frame()!
	idle := editor.window.pixel_checksum()!
	left := project_left(editor.window.width)
	start := i64(1000)
	delay := $if macos { 500 } $else { 1500 }
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 50, y: 79, timestamp_ms: start })!
	editor.frame()!
	// On macOS the row under the pointer takes Zed's hover background at once;
	// the tooltip waits for its delay.
	baseline := editor.window.pixel_checksum()!
	$if !macos { assert baseline == idle }
	// Motion within the row retains its original hover deadline.
	editor.handle_event(&platform.Event{
		kind: .mouse_move
		x: left + 65
		y: 81
		timestamp_ms: start + delay / 2
	})!
	editor.advance_tooltips(start + delay - 1)
	editor.frame()!
	assert editor.window.pixel_checksum()! == baseline
	editor.advance_tooltips(start + delay)
	editor.frame()!
	assert editor.window.pixel_checksum()! != baseline
	editor.handle_event(&platform.Event{ kind: .mouse_leave })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == idle

	// Refocusing must not restore the old row or one crossed in the background.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 50, y: 79, timestamp_ms: start + delay })!
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 50, y: 103, timestamp_ms: start + delay })!
	editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
	editor.advance_tooltips(start + 2 * delay)
	editor.frame()!
	assert editor.window.pixel_checksum()! == idle

	editor.handle_event(&platform.Event{ kind: .mouse_move, x: left + 50, y: 103, timestamp_ms: start + 2 * delay })!
	editor.handle_event(&platform.Event{ kind: .scroll, x: left + 50, y: 103, wheel_x: 100 })!
	editor.frame()!
	panned := editor.window.pixel_checksum()!
	editor.advance_tooltips(start + 3 * delay)
	editor.frame()!
	assert editor.window.pixel_checksum()! == panned
	assert editor.document().path.len == 0 && editor.prompt == .none
	println('editor integration: project path tooltips respect the hover delay, pointer leave, and scrolling')
}

fn check_project_refresh(root &string) ! {
	project := os.join_path(*root, 'live-project')
	source := os.join_path(project, 'src')
	os.mkdir_all(source)!
	for index in 0 .. 16 {
		name := 'file${index:02}.txt'
		os.write_file(os.join_path(source, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(800, 309)!, 800, 309)!
	editor.open_path(project.clone())!
	project_click(mut editor, project_left(editor.window.width) + 34, 79)
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	editor.frame()!
	before := editor.window.pixel_checksum()!
	os.mkdir(os.join_path(project, 'assets'))!
	os.write_file(os.join_path(source, 'a.txt'), 'added')!
	editor.check_disk_changes()
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	open_selected_project_file(mut editor)
	assert editor.document().text() == 'file05.txt', editor.status

	// Insert rows above the viewport after scrolling. The same top file
	// should still be behind the pinned parent header.
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	editor.handle_event(&platform.Event{ kind: .scroll, x: project_left(editor.window.width) + 30, y: 89, wheel_y: 1 })!
	os.mkdir(os.join_path(project, 'alpha'))!
	os.write_file(os.join_path(source, 'b.txt'), 'another')!
	editor.check_disk_changes()
	y := $if macos { 103.0 } $else { 79.0 }
	expected := $if macos { 'file02.txt' } $else { 'file01.txt' }
	project_click(mut editor, project_left(editor.window.width) + 34, y)
	assert editor.document().text() == expected, editor.status
	println('editor integration: live project changes preserve the selected path and scroll position')
}

fn reveal_active_project_file(mut editor editorui.Editor) {
	open_command_palette(mut editor, 'reveal active file in project')
	send(mut editor, platform.key_enter, 0, '')
}

fn check_reveal_active_project_file(root &string) ! {
	project := os.join_path(*root, 'reveal-project')
	keep := os.join_path(project, 'alpha', 'keep.txt')
	nested := os.join_path(project, 'src', 'deep')
	target := os.join_path(nested, 'target.txt')
	neighbor := os.join_path(nested, 'z-neighbor.txt')
	outside := os.join_path(*root, 'reveal-project-other', 'outside.txt')
	os.mkdir_all(os.dir(keep))!
	os.mkdir_all(nested)!
	os.mkdir_all(os.dir(outside))!
	os.write_file(keep, 'keep')!
	os.write_file(target, 'target')!
	os.write_file(neighbor, 'neighbor')!
	os.write_file(outside, 'outside')!
	for index in 0 .. 10 {
		os.write_file(os.join_path(nested, 'file${index:02}.txt'), 'filler')!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 309)!, 680, 309)!
	shortcut := platform.mod_control | platform.mod_shift
	reveal_active_project_file(mut editor)
	assert editor.prompt == .none && editor.status.contains('Open a project folder')
	editor.open_path(project.clone())!
	reveal_active_project_file(mut editor)
	assert editor.prompt == .none && editor.status.contains('Open or save a file')
	// Keep one branch open while hiding the sidebar and opening a deep file.
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, `e`, shortcut, '')
	editor.open_path(target.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' unsaved')
	send(mut editor, platform.key_left, platform.mod_shift, '')
	reveal_active_project_file(mut editor)
	assert editor.prompt == .none && editor.status == ''
	assert editor.document().is_dirty() && editor.document().text() == 'target unsaved'
	assert editor.document().selected_text() == 'd'
	editor.frame()!
	// The selected file is below the first viewport and lands on the last row.
	project_click(mut editor, project_left(editor.window.width) + 55, 246)
	assert editor.document().path == os.real_path(target)
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(neighbor)
	os.rm(neighbor)!
	reveal_active_project_file(mut editor)
	assert editor.status.contains('unavailable on disk')
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(keep)
	editor.open_path(outside.clone())!
	reveal_active_project_file(mut editor)
	assert editor.status.contains('outside the project folder')
	assert editor.document().path == os.real_path(outside)
	metadata := os.join_path(project, '.git', 'config')
	os.mkdir_all(os.dir(metadata))!
	os.write_file(metadata, 'metadata')!
	editor.open_path(metadata.clone())!
	reveal_active_project_file(mut editor)
	assert editor.status.contains('hidden from the project tree')
	assert editor.document().path == os.real_path(metadata)
	println('editor integration: reveal opens the project sidebar, preserves edits and expanded folders, and handles unavailable files')
}

fn check_project_creation(root &string) ! {
	project := os.join_path(*root, 'create-project')
	source := os.join_path(project, 'src')
	os.mkdir_all(source)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	enter := platform.key_enter
	open_command_palette(mut editor, 'new file in project')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status.contains('Open a project folder')
	$if macos {
		empty := os.join_path(*root, 'empty create project')
		os.mkdir(empty)!
		editor.open_path(empty.clone())!
		send(mut editor, `n`, platform.mod_super, '')
		assert editor.prompt == .new_project_file
		editor.frame()!
		send(mut editor, 0, 0, 'canceled.txt')
		send(mut editor, platform.key_escape, 0, '')
		assert editor.prompt == .none && !os.exists(os.join_path(empty, 'canceled.txt'))
	}
	editor.open_path(project.clone())!
	// The selected folder is initially collapsed. Creation reveals its child.
	open_command_palette(mut editor, 'new folder in project')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .new_project_folder
	editor.frame()!
	send(mut editor, 0, 0, 'nästed')
	send(mut editor, enter, 0, '')
	nested := os.join_path(source, 'nästed')
	assert editor.prompt == .none && os.is_dir(nested)

	open_command_palette(mut editor, 'new file in project')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .new_project_file
	send(mut editor, 0, 0, 'new file.v')
	send(mut editor, enter, 0, '')
	path := os.join_path(nested, 'new file.v')
	assert editor.prompt == .none && os.exists(path)
	assert editor.document().path == os.real_path(path)
	assert editor.document().has_saved_file() && !editor.document().is_dirty()
	send(mut editor, 0, 0, 'module main\n')
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(path)! == 'module main\n'

	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	open_command_palette(mut editor, 'new folder in project')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'sibling')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && os.is_dir(os.join_path(nested, 'sibling'))
	open_command_palette(mut editor, 'new file in project')
	send(mut editor, enter, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, '../escaped.txt')
	$if macos { assert editor.status.contains('project-relative path') }
	send(mut editor, enter, 0, '')
	assert editor.prompt == .new_project_file && editor.status.contains('project-relative path')
	assert !os.exists(os.join_path(*root, 'escaped.txt'))
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(path)
	$if macos {
		// Creating on the first component of a compact path puts the file beside its child folder.
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, `n`, platform.mod_super, '')
		assert editor.prompt == .new_project_file
		editor.frame()!
		send(mut editor, 0, 0, 'top.txt')
		send(mut editor, enter, 0, '')
		assert editor.document().path == os.real_path(os.join_path(source, 'top.txt'))
		assert !os.exists(os.join_path(nested, 'top.txt'))
	}
	editor.open_path(path.clone())!
	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'new file in project')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'docs/資料/guide.md')
	send(mut editor, enter, 0, '')
	guide := os.join_path(nested, 'docs', '資料', 'guide.md')
	assert editor.prompt == .none && os.exists(guide)
	assert editor.document().path == os.real_path(guide) && editor.document().text() == ''
	$if macos {
		reveal_active_project_file(mut editor)
		send(mut editor, `n`, platform.mod_super, '')
		send(mut editor, 0, 0, 'guide.md')
		assert editor.status.contains('already exists')
		editor.frame()!
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, '\u3000 ')
		assert editor.status.contains('Enter a file or folder name')
		send(mut editor, enter, 0, '')
		assert editor.prompt == .new_project_file && !os.exists(os.join_path(os.dir(guide), '\u3000 '))
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, '\u3000spaced.md ')
		assert editor.status.contains('leading or trailing spaces')
		editor.frame()!
		send(mut editor, enter, 0, '')
		assert editor.document().path == os.real_path(os.join_path(os.dir(guide), '\u3000spaced.md '))
	}
	println('editor integration: project creation, missing folders, selected folder defaults, save, and cancel passed')
}

fn wait_for_project_duplicate(mut editor editorui.Editor) ! {
	deadline := time.sys_mono_now() + 5_000_000_000
	for editor.project_duplicate_pending() && time.sys_mono_now() < deadline {
		editor.run_step()!
		time.sleep(time.millisecond)
	}
	if editor.project_duplicate_pending() { return error('Timed out waiting for a project copy.') }
}

fn check_project_paste(root &string) ! {
	project := os.join_path(*root, 'project entry paste')
	destination := os.join_path(project, 'target')
	os.mkdir_all(destination)!
	original := os.join_path(project, 'draft.txt')
	os.write_file(original, 'saved copy')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' and unsaved')
	reveal_active_project_file(mut editor)
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, `c`, shortcut, '')
	assert editor.status.contains('Copied')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, `v`, shortcut, '')
	assert editor.project_duplicate_pending()
	wait_for_project_duplicate(mut editor)!
	first := os.join_path(destination, 'draft.txt')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	assert editor.document().text() == 'saved copy' && !editor.document().is_dirty()

	reveal_active_project_file(mut editor)
	send(mut editor, `v`, shortcut, '')
	wait_for_project_duplicate(mut editor)!
	second := os.join_path(destination, 'draft copy.txt')
	assert editor.prompt == .rename_project_entry && editor.document().path == os.real_path(second)
	assert os.read_file(second)! == 'saved copy'
	send(mut editor, platform.key_escape, 0, '')
	editor.open_path(original.clone())!
	assert editor.document().text() == 'saved copy and unsaved' && editor.document().is_dirty()
	assert os.read_file(first)! == 'saved copy'
	println('editor integration: copying and pasting project files preserves saved contents, keeps edits, and offers collision rename')
}

fn check_project_cut_paste(root &string) ! {
	project := os.join_path(*root, 'project entry cut')
	folder := os.join_path(project, 'target')
	os.mkdir_all(folder)!
	original := os.join_path(project, 'draft.txt')
	os.write_file(original, 'saved contents')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' and unsaved')
	reveal_active_project_file(mut editor)
	shortcut := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, `x`, shortcut, '')
	assert editor.status.contains('Cut') && os.exists(original)
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, `v`, shortcut, '')
	moved := os.join_path(folder, 'draft.txt')
	assert editor.prompt == .none && editor.document().path == os.real_path(moved)
	assert !os.exists(original) && os.read_file(moved)! == 'saved contents'
	assert editor.document().text() == 'saved contents and unsaved' && editor.document().is_dirty()
	editor.check_disk_changes()
	assert editor.document().disk_status() == .current

	send(mut editor, `v`, shortcut, '')
	wait_for_project_duplicate(mut editor)!
	duplicate := os.join_path(folder, 'draft copy.txt')
	assert editor.prompt == .rename_project_entry && os.read_file(duplicate)! == 'saved contents'
	send(mut editor, platform.key_escape, 0, '')
	editor.open_path(moved.clone())!
	assert editor.document().text() == 'saved contents and unsaved' && editor.document().is_dirty()
	println('editor integration: project Cut and Paste move the open buffer and subsequent pastes copy from its new path')
}

fn check_project_duplicate(root &string) ! {
	project := os.join_path(*root, 'duplicate-project')
	folder := os.join_path(project, 'assets')
	os.mkdir_all(os.join_path(folder, '資料'))!
	os.write_file(os.join_path(folder, 'index.txt'), 'assets')!
	os.write_file(os.join_path(folder, '資料', 'example.txt'), 'nested copy')!
	original := os.join_path(project, 'plan.txt')
	os.write_file(original, 'saved')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 389)!, 680, 389)!
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' and edited')
	reveal_active_project_file(mut editor)
	$if macos {
		send(mut editor, `d`, platform.mod_super, '')
	} $else {
		open_command_palette(mut editor, 'Duplicate Project Entry')
		send(mut editor, platform.key_enter, 0, '')
	}
	assert editor.project_duplicate_pending() && editor.prompt == .none
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry
	assert editor.document().path == os.real_path(os.join_path(project, 'plan copy.txt'))
	assert editor.document().text() == 'saved' && !editor.document().is_dirty()
	editor.frame()!
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'snapshot.txt')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(os.join_path(project, 'snapshot.txt'))
	send(mut editor, `2`, platform.mod_control, '')
	assert editor.document().path == os.real_path(original)
	assert editor.document().text() == 'saved and edited' && editor.document().is_dirty()
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_f10, platform.mod_shift, '')
	assert editor.prompt == .project_menu
	// Zed's menu opens without a selection; Duplicate follows New File, New
	// Folder, Reveal in Finder, Open in Default App, Open in Terminal, Find in
	// Folder, Cut and Copy.
	duplicate_item := $if macos { 9 } $else { 8 }
	for _ in 0 .. duplicate_item { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry
	assert os.read_file(os.join_path(project, 'assets copy', '資料', 'example.txt'))! == 'nested copy'
	assert editor.document().path == os.real_path(original) && editor.document().is_dirty()
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && os.is_dir(os.join_path(project, 'assets copy'))

	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.project_duplicate_pending() && editor.prompt == .none
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.project_duplicate_progress() == 'Copying 2 project entries…'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' during copy')
	assert editor.project_duplicate_progress() == 'Copying 2 project entries…'
	wait_for_project_duplicate(mut editor)!
	assert editor.project_duplicate_progress() == ''
	assert editor.prompt == .none && editor.document().path == os.real_path(original)
	assert editor.document().text() == 'saved and edited during copy'
	assert os.read_file(os.join_path(project, 'plan copy.txt'))! == 'saved'
	assert os.read_file(os.join_path(project, 'plan copy 1.txt'))! == 'saved'

	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	editor.open_path(os.join_path(project, 'snapshot.txt'))!
	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.project_duplicate_progress() == 'Copying 2 project entries…'
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry
	assert editor.document().path == os.real_path(os.join_path(project, 'snapshot copy.txt'))
	assert os.read_file(os.join_path(project, 'plan copy 2.txt'))! == 'saved'
	println('editor integration: concurrent project duplicates keep editing responsive and offer rename for the latest copy')
}

fn check_project_duplicate_feedback(root &string) ! {
	project := os.join_path(*root, 'duplicate-feedback-project')
	os.mkdir_all(project)!
	missing := os.join_path(project, 'a-missing.txt')
	original := os.join_path(project, 'b-working.txt')
	os.write_file(missing, 'stale sidebar entry')!
	os.write_file(original, 'saved')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(720, 399)!, 720, 399)!
	editor.open_path(project.clone())!
	send(mut editor, platform.key_home, 0, '')
	os.rm(missing)!
	// The sidebar still shows the deleted source until its next disk check.
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_end, 0, '')
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.project_duplicate_progress() == 'Copying 2 project entries…'
	wait_for_project_duplicate(mut editor)!

	copy_path := os.join_path(project, 'b-working copy.txt')
	assert editor.prompt == .rename_project_entry && os.read_file(copy_path)! == 'saved'
	failure := editor.project_copy_failure()
	assert failure.contains('Cannot duplicate') && failure.contains('a-missing.txt')
	assert editor.project_duplicate_progress() == ''
	editor.frame()!
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'renamed.txt')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && os.read_file(os.join_path(project, 'renamed.txt'))! == 'saved'
	assert editor.project_copy_failure() == failure
	println('editor integration: a failed project copy stays visible through a successful copy and its rename')
}

fn check_relocated_project_duplicate(root &string) ! {
	project := os.join_path(*root, 'duplicate-relocation-project')
	folder := os.join_path(project, 'source')
	os.mkdir_all(folder)!
	os.write_file(os.join_path(folder, 'file.txt'), 'saved')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(720, 399)!, 720, 399)!
	editor.open_path(project.clone())!
	send(mut editor, platform.key_right, 0, '')
	send(mut editor, platform.key_down, 0, '')
	open_command_palette(mut editor, 'Duplicate Project Entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.project_duplicate_pending()

	moved := os.join_path(*root, 'duplicate-relocation-project-moved')
	os.rename(folder, moved)!
	wait_for_project_duplicate(mut editor)!
	copy_path := os.real_path(os.join_path(moved, 'file copy.txt'))
	assert editor.prompt == .none && editor.document().path == ''
	assert editor.status == 'Created copy ' + copy_path
	assert editor.project_copy_failure() == '' && os.read_file(copy_path)! == 'saved'
	println('editor integration: a copy published in a relocated folder reports its destination and keeps the active tab')
}

fn check_project_rename(root &string) ! {
	project := os.join_path(*root, 'rename-project')
	os.mkdir_all(os.join_path(project, 'old'))!
	os.mkdir(os.join_path(project, 'taken'))!
	old_file := os.join_path(project, 'old', 'draft.txt')
	notes := os.join_path(project, 'old', 'notes.txt')
	os.write_file(old_file, 'draft')!
	os.write_file(notes, 'notes')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	enter := platform.key_enter
	modifier := platform.mod_control
	shift := modifier | platform.mod_shift
	editor.open_path(project.clone())!
	send(mut editor, platform.key_right, 0, '')
	editor.open_path(notes.clone())!
	send(mut editor, `w`, modifier, '')
	editor.open_path(old_file.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' unsaved')
	send(mut editor, `e`, shift, '')
	send(mut editor, platform.key_home, 0, '')
	open_command_palette(mut editor, 'rename project entry')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .rename_project_entry
	editor.frame()!
	send(mut editor, 0, 0, 'taken')
	$if macos { assert editor.status.contains('already exists') }
	send(mut editor, enter, 0, '')
	assert editor.prompt == .rename_project_entry && editor.status.contains('Cannot rename')
	send(mut editor, platform.key_escape, 0, '')
	assert os.read_file(old_file)! == 'draft'
	send(mut editor, platform.key_f2, 0, '')
	send(mut editor, 0, 0, 'updated')
	send(mut editor, enter, 0, '')
	updated := os.join_path(project, 'updated', 'draft.txt')
	assert editor.prompt == .none && !os.exists(old_file) && os.exists(updated)
	assert editor.document().path == os.real_path(updated)
	assert editor.document().text() == 'draft unsaved' && editor.document().is_dirty()
	$if macos {
		original_folder := os.dir(old_file.clone())
		os.mkdir(original_folder)!
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.status.contains('Cannot rename') && os.exists(updated)
		os.rmdir(original_folder)!
		send(mut editor, `z`, platform.mod_super, '')
		assert os.exists(old_file) && !os.exists(updated)
		assert editor.document().path == os.real_path(old_file) && editor.document().is_dirty()
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert !os.exists(old_file) && editor.document().path == os.real_path(updated)
	}
	send(mut editor, platform.key_down, 0, '')
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(updated)
	send(mut editor, `z`, modifier, '')
	assert editor.document().text() == 'draft'
	send(mut editor, `z`, shift, '')
	send(mut editor, `s`, modifier, '')
	assert os.read_file(updated)! == 'draft unsaved'

	renamed := os.join_path(project, 'updated', 'é renamed.txt')
	editor.open_path(renamed.clone())!
	send(mut editor, `e`, shift, '')
	send(mut editor, platform.key_f2, 0, '')
	send(mut editor, `a`, modifier, '')
	send(mut editor, 0, 0, 'é renamed.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .rename_project_entry && editor.status.contains('An open tab')
	assert os.exists(updated) && !os.exists(renamed)
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `w`, modifier, '')
	send(mut editor, `e`, shift, '')
	$if macos {
		send(mut editor, enter, 0, '')
		send(mut editor, 0, 0, 'é renamed')
	} $else {
		send(mut editor, platform.key_f2, 0, '')
		send(mut editor, 0, 0, 'é renamed.txt')
	}
	send(mut editor, enter, 0, '')
	assert !os.exists(updated) && os.read_file(renamed)! == 'draft unsaved'
	assert editor.document().path == os.real_path(renamed)
	send(mut editor, `t`, shift, '')
	assert editor.document().path == os.real_path(os.join_path(project, 'updated', 'notes.txt'))
	println('editor integration: project renames preserve open edits, undo and redo, and closed-tab paths')
}

fn check_project_move(root &string) ! {
	project := os.join_path(*root, 'move-project')
	source := os.join_path(project, 'a', 'nested')
	os.mkdir_all(source)!
	destination := os.join_path(project, 'z', 'inside')
	os.mkdir_all(destination)!
	draft := os.join_path(source, 'draft.txt')
	closed := os.join_path(source, 'closed.txt')
	os.write_file(draft, 'draft')!
	os.write_file(closed, 'closed')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	for _ in 0 .. 3 { send(mut editor, platform.key_right, 0, '') }
	send(mut editor, platform.key_up, 0, '')
	editor.open_path(closed.clone())!
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 3 })
	open_command_palette(mut editor, 'Save Location')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, `w`, platform.mod_control, '')
	editor.open_path(draft.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' unsaved')
	shortcut := platform.mod_control | platform.mod_shift
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_home, 0, '')
	$if macos { send(mut editor, platform.key_left, 0, '') }
	open_command_palette(mut editor, 'move project entry')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .move_project_entry
	editor.frame()!
	send(mut editor, 0, 0, 'a/nested/cycle')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .move_project_entry && editor.status.contains('outside the folder')
	send(mut editor, platform.key_escape, 0, '')
	assert os.exists(draft) && editor.document().is_dirty()

	new_draft := os.join_path(destination, 'moved', 'nested', 'draft.txt')
	alias := os.is_dir(os.join_path(project, 'Z'))
	relative := if alias { 'Z/inside/moved' } else { 'z/inside/moved' }
	editor.open_path(new_draft.clone())!
	send(mut editor, `e`, shortcut, '')
	open_command_palette(mut editor, 'move project entry')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, relative.clone())
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .move_project_entry && editor.status.contains('An open tab')
	assert os.exists(draft) && !os.exists(new_draft)
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `w`, platform.mod_control, '')
	send(mut editor, `e`, shortcut, '')
	send(mut editor, platform.key_home, 0, '')
	$if macos { send(mut editor, platform.key_left, 0, '') }

	send(mut editor, platform.key_f10, platform.mod_shift, '')
	$if macos {
		// Zed's menu has no Move…; the palette keeps it.
		assert editor.prompt == .project_menu
		send(mut editor, platform.key_escape, 0, '')
		open_command_palette(mut editor, 'Move Project Entry')
	} $else {
		for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
	}
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .move_project_entry
	send(mut editor, 0, 0, relative)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(new_draft)
	assert !os.exists(draft) && editor.document().text() == 'draft unsaved'
	assert editor.document().is_dirty()
	$if macos {
		send(mut editor, `z`, platform.mod_super, '')
		assert !os.exists(new_draft) && editor.document().path == os.real_path(draft)
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert !os.exists(draft) && editor.document().path == os.real_path(new_draft)
		assert editor.document().text() == 'draft unsaved' && editor.document().is_dirty()
	}
	for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
	open_selected_project_file(mut editor)
	assert editor.document().path == os.real_path(new_draft) && editor.document().is_dirty()
	send(mut editor, `s`, platform.mod_control, '')
	assert os.read_file(new_draft)! == 'draft unsaved'
	history := platform.mod_control | platform.mod_alt
	send(mut editor, `[`, history, '')
	assert editor.document().path.len == 0
	send(mut editor, `[`, history, '')
	assert editor.document().path == os.real_path(os.join_path(destination, 'moved', 'nested', 'closed.txt'))
	assert editor.document().cursor == 2
	send(mut editor, `t`, shortcut, '')
	assert editor.status == '' && editor.document().path == os.real_path(os.join_path(destination, 'moved', 'nested', 'closed.txt'))
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'inside/moved/nested/draft')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(new_draft)
	println('editor integration: moves follow the project destination, retain open and closed tabs, and preserve expanded branches')
}

fn check_project_menu(root &string) ! {
	project := os.join_path(*root, 'menu-project')
	os.mkdir_all(os.join_path(project, 'a'))!
	second := os.join_path(project, 'b')
	os.mkdir(second)!
	target := os.join_path(second, 'target.txt')
	os.write_file(target, 'contents')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 339)!, 680, 339)!
	send(mut editor, 0, 0, 'unsaved')
	editor.open_path(project.clone())!
	enter := platform.key_enter
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 103 })!
	assert editor.prompt == .project_menu && editor.document().text() == 'unsaved'
	editor.frame()!
	// Zed's menu doesn't fit right of the pointer, so it opens to its left,
	// and it is pushed up to end at the window's bottom.
	menu_x := project_left(editor.window.width) + $if macos { 20 } $else { 45 }
	project_click(mut editor, menu_x, $if macos { 125 } $else { 86 })
	assert editor.prompt == .new_project_folder
	send(mut editor, 0, 0, 'child')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && os.is_dir(os.join_path(second, 'child'))
	assert !os.exists(os.join_path(project, 'a', 'child'))

	file_click := platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 149 }
	editor.handle_event(&file_click)!
	project_click(mut editor, $if macos { 100 } $else { 330 }, 159)
	assert editor.prompt == .none && editor.document().text() == 'unsaved'
	editor.handle_event(&file_click)!
	$if macos {
		// A file's menu ends with Rename, Trash and Delete.
		send(mut editor, platform.key_end, 0, '')
		for _ in 0 .. 2 { send(mut editor, platform.key_up, 0, '') }
	} $else {
		for _ in 0 .. 2 { send(mut editor, platform.key_down, 0, '') }
	}
	send(mut editor, enter, 0, '')
	assert editor.prompt == .rename_project_entry
	name := $if macos { 'renamed' } $else { 'renamed.txt' }
	send(mut editor, 0, 0, name)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && !os.exists(target)
	assert os.read_file(os.join_path(second, 'renamed.txt'))! == 'contents'

	// A click near the lower edge opens a root menu within the window.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 299 })!
	editor.frame()!
	// Zed's menu flips above and left of the pointer, its New File row first.
	project_click(mut editor, menu_x, $if macos { 58 } $else { 226 })
	assert editor.prompt == .new_project_file
	send(mut editor, 0, 0, 'root.txt')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(os.join_path(project, 'root.txt'))
	assert os.exists(editor.document().path) && !os.exists(os.join_path(second, 'root.txt'))
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	send(mut editor, platform.key_f10, platform.mod_shift, '')
	assert editor.prompt == .project_menu
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_menu, 0, '')
	assert editor.prompt == .project_menu
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	assert editor.prompt == .none
	println('editor integration: sidebar context menu targets clicked entries and the project root, supports keyboard input, and dismisses safely')
}

fn check_context_menu_scrolling(root &string) ! {
	project := os.join_path(*root, 'short context menu')
	folder := os.join_path(project, 'assets')
	os.mkdir_all(folder)!
	os.write_file(os.join_path(folder, 'notes.txt'), 'notes')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 279)!, 680, 279)!
	editor.open_path(project.clone())!
	x := project_left(editor.window.width) + 34
	menu := platform.Event{ kind: .mouse_down, button: 3, x: x, y: 79 }
	editor.handle_event(&menu)!
	assert editor.prompt == .project_menu
	editor.frame()!
	initial := editor.window.pixel_checksum()!
	// Zed's menu opens left of the pointer; the old one opened to its right.
	outside_x := $if macos { x + 12 } $else { 340 }
	inside_x := $if macos { x - 40 } $else { x + 12 }
	editor.handle_event(&platform.Event{ kind: .scroll, x: outside_x, y: 109, wheel_y: 8 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == initial
	editor.handle_event(&platform.Event{ kind: .scroll, x: inside_x, y: 109, wheel_y: 3 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != initial
	duplicate_y := $if macos { 235 } $else { 111 }
	project_click(mut editor, inside_x, duplicate_y)
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry
	assert os.read_file(os.join_path(project, 'assets copy', 'notes.txt'))! == 'notes'
	send(mut editor, platform.key_escape, 0, '')

	editor.handle_event(&menu)!
	// Zed's menu opens without a selection; Home selects its first entry.
	$if macos { send(mut editor, platform.key_home, 0, '') }
	editor.frame()!
	first_page := editor.window.pixel_checksum()!
	send(mut editor, platform.key_end, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != first_page
	send(mut editor, platform.key_home, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == first_page
	send(mut editor, platform.key_end, 0, '')
	// Zed's menu ends with Expand All and Collapse All; Copy Relative Path
	// shows near the top once End scrolls to them.
	last_y := $if macos { 124 } $else { 251 }
	project_click(mut editor, inside_x, last_y)
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	println('editor integration: short context menus scroll by wheel and keyboard and clicks activate the visible rows')
}

fn check_copy_project_paths(root &string) ! {
	project := os.join_path(*root, 'copy-path-project')
	other_project := os.join_path(*root, 'copy-path-project-other')
	outside := os.join_path(other_project, 'outside.txt')
	os.mkdir_all(os.join_path(project, 'src'))!
	os.mkdir_all(other_project)!
	os.write_file(outside, 'selected text')!
	mut selected := editorapp.open_document(outside.clone())!
	ranges := [
		editorapp.SelectionState{ anchor: 9, cursor: 13, id: 1 },
		editorapp.SelectionState{ anchor: 8, cursor: 0, id: 2 },
	]
	selected.set_selections(&ranges)
	name := 'outside.txt'
	assert selected.caret_location_label(&name) == 'outside.txt:1:1\noutside.txt:1:14'
	assert selected.file_location_label(&name) == 'outside.txt:1\noutside.txt:1'
	links := selected.caret_location_url()!
	assert links.contains('/outside.txt#L1\nfile://') && links.ends_with('/outside.txt#L1C14')
	assert selected.cursor == 0 && selected.anchor == 8 && selected.selection_count() == 2
	println('editor integration: caret copies use the moving ends of forward and backward selections')
	multiline := os.join_path(other_project, 'ranges.txt')
	os.write_file(multiline, 'one\ntwo\nthree\nfour\nfive\nsix')!
	mut lines := editorapp.open_document(multiline.clone())!
	line_ranges := [
		editorapp.SelectionState{ anchor: lines.line_start(3), cursor: lines.line_start(5), id: 1 },
		editorapp.SelectionState{ anchor: lines.line_start(2), cursor: 1, id: 2 },
	]
	lines.set_selections(&line_ranges)
	label := 'ranges.txt'
	assert lines.file_location_label(&label) == 'ranges.txt:1-2\nranges.txt:4-5'
	line_links := lines.file_location_url()!
	assert line_links.contains('/ranges.txt#L1-L2\nfile://') && line_links.ends_with('/ranges.txt#L4-L5')
	assert lines.cursor == 1 && lines.anchor == lines.line_start(2) && lines.selection_count() == 2
	println('editor integration: copied ranges exclude column-zero endpoints in both directions')
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(680, 359)!, 680, 359)!
	enter := platform.key_enter
	open_command_palette(mut editor, 'copy path')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status.contains('Open or save a file')
	for command in ['copy file location', 'Copy Caret Location'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.status == 'Open or save a file to copy its location.'
	}
	for command in ['Copy Local File Link', 'Copy Local Link to Caret'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.status == 'Open or save a file to copy its link.'
	}
	for command in ['Copy File Name', 'Copy File Name Without Extension'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.status == 'Open or save a file to copy its name.'
	}
	editor.open_path(outside.clone())!
	send(mut editor, `a`, platform.mod_control, '')
	open_command_palette(mut editor, 'copy relative path')
	send(mut editor, enter, 0, '')
	assert editor.status.contains('Open a project folder')
	editor.open_path(project.clone())!
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'copy relative path')
	send(mut editor, enter, 0, '')
	assert editor.status.contains('outside the project folder')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 79 })!
	send(mut editor, platform.key_end, 0, '')
	// A folder's Copy Relative Path precedes Rename, Trash, Delete, Expand
	// All and Collapse All in Zed's menu.
	$if macos { for _ in 0 .. 5 { send(mut editor, platform.key_up, 0, '') } }
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	open_command_palette(mut editor, 'copy file location')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status.contains('OS clipboard')
	for command in ['Copy Local File Link', 'Copy Local Link to Caret'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.status.contains('OS clipboard')
	}
	for command in ['Copy File Name', 'Copy File Name Without Extension'] {
		open_command_palette(mut editor, command.clone())
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.status.contains('OS clipboard')
	}
	assert editor.document().path == os.real_path(outside)
	assert editor.document().selected_text() == 'selected text' && !editor.document().is_dirty()
	println('editor integration: path copy handles missing projects and files outside the project, and keeps editor selection')
}
