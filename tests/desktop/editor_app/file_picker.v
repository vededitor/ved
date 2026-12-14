// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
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

fn check_navigation_prompt_selections(root &string) ! {
	project := os.join_path(*root, 'navigation-prompts')
	os.mkdir_all(project)!
	path := os.join_path(project, 'sample.v')
	os.write_file(path, '// one one alone one\nfn target() {}\n')!
	mut editor := editorui.new_editor(editorapp.open_document(path.clone())!, platform.headless(640, 359)!, 640, 359)!
	cmd := platform.mod_super
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 4 })
	send(mut editor, `d`, cmd, '')
	send(mut editor, `d`, cmd, '')
	pair := editor.document().selections()
	assert pair.map(it.cursor) == [6, 10]
	for key in [u64(`p`), `o`, `l`] {
		send(mut editor, key, if key == `o` { cmd | platform.mod_shift } else { cmd }, '')
		match key {
			`p` { assert editor.prompt == .file_picker }
			`o` { assert editor.prompt == .file_symbol_picker }
			else { assert editor.prompt == .go_to_line }
		}
		send(mut editor, 0, 0, match key {
			`p` { 'sample' }
			`o` { 'target' }
			else { '2' }
		})
		editor.frame()!
		send(mut editor, platform.key_escape, 0, '')
		assert editor.prompt == .none && editor.document().selections() == pair
	}
	send(mut editor, `d`, cmd, '')
	assert editor.document().selections().map(it.cursor) == [6, 10, 20]
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == pair

	// Committing a location records the entire set as one selection change.
	open_picker(mut editor, 'sample.v:2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selection_count() == 1
	assert editor.document().cursor == editor.document().line_start(1)
	open_command_palette(mut editor, 'Undo Selection')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections() == pair
}

fn check_file_picker(root &string) {
	$if macos {
		check_navigation_prompt_selections(root) or { panic(err) }
	}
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
	window := platform.headless(800, 399) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 800, 399) or { panic(err) }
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
	next_tab(mut editor)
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
	check_file_picker_locations(root) or { panic(err) }
	check_file_picker_direct_paths(root) or { panic(err) }
	check_file_picker_path_prefixes(root) or { panic(err) }
	check_file_picker_quoted_paths(root) or { panic(err) }
	check_file_picker_replacement_link(root) or { panic(err) }
	check_file_picker_unsaved_paths(root) or { panic(err) }
	check_file_picker_recent_paths(root) or { panic(err) }
	check_file_picker_open_and_continue(root) or { panic(err) }
	check_file_picker_marked_results(root) or { panic(err) }
	check_file_picker_direct_marks(root) or { panic(err) }
	check_file_picker_pages(root) or { panic(err) }
	check_file_picker_mark_review(root) or { panic(err) }
	check_file_picker_copy_path(root) or { panic(err) }
	check_folder_file_picker(root) or { panic(err) }
	check_file_picker_enters_folder(root) or { panic(err) }
	check_file_picker_folder_history(root) or { panic(err) }
	check_file_picker_refresh(root) or { panic(err) }
	check_file_picker_refresh_selection(root) or { panic(err) }
	$if macos { check_file_picker_previews(root) or { panic(err) } }
}

fn check_file_picker_locations(root &string) ! {
	project := os.join_path(*root, 'file-picker-locations')
	folder := os.join_path(project, 'archive')
	path := os.join_path(project, 'notes.txt')
	literal := os.join_path(folder, 'notes.txt:4')
	os.mkdir_all(folder)!
	os.write_file(path, 'zero\nα🙂x\nthird\nfourth\n')!
	os.write_file(literal, 'literal filename')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!

	open_picker(mut editor, 'ntxt:2:3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(path)
	assert editor.document().cursor == 'zero\nα🙂'.len && !editor.document().has_selection()
	send(mut editor, `[`, platform.mod_control | platform.mod_alt, '')
	assert editor.document().path.len == 0

	open_picker(mut editor, 'notes.txt:2-3')
	// The first row: Zed's finder rows start 122 points below the window's top.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: $if macos { 200 } $else { 100 }, y: $if macos {
		135 } $else { 191 } })!
	assert editor.prompt == .none && editor.document().selected_text() == 'α🙂x\nthird\n'
	assert editor.document().cursor == editor.document().line_start(1)

	open_picker(mut editor, 'notes.txt:99')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().text().len

	open_picker(mut editor, 'notes.txt:4')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(literal)
	assert editor.document().cursor == 0

	open_picker(mut editor, 'notes.txt:0')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(literal)
	println('editor integration: Find File jumps to Unicode columns, selects ranges by mouse, and prioritizes literal filenames')
}

fn check_file_picker_direct_paths(root &string) ! {
	project := os.join_path(*root, 'direct-path-project')
	loose := os.join_path(*root, 'loose café.txt')
	missing := os.join_path(*root, 'missing-loose.txt')
	os.mkdir_all(project)!
	os.write_file(os.join_path(project, 'inside.txt'), 'project file')!
	os.write_file(loose, 'first\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!

	open_picker(mut editor, '${loose}:2:3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(loose)
	assert editor.document().cursor == 'first\nse'.len
	send(mut editor, 0, 0, '+')

	open_picker(mut editor, 'file://localhost${*root}/loose%20caf%C3%A9.txt#L2-L3')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: $if macos { 200 } $else { 100 }, y: $if macos {
		135 } $else { 191 } })!
	assert editor.prompt == .none && editor.document().is_dirty()
	assert editor.document().path == os.real_path(loose)
	assert editor.document().selected_text() == 'se+cond\nthird\n'

	open_picker(mut editor, 'file://example.test${*root}/loose%20caf%C3%A9.txt')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(loose)
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, missing.clone())
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && !os.exists(missing)
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'inside')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'project file'
	println('editor integration: Find File opens existing absolute paths and local links outside the project')

	open_picker(mut editor, 'file://localhost${missing}#L1')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && !os.exists(missing)
	send(mut editor, platform.key_escape, 0, '')
	editor.open_path(missing.clone())!
	send(mut editor, 0, 0, 'first\nsecond')
	editor.open_path(loose.clone())!
	open_picker(mut editor, 'file://example.test${missing}#L1')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(loose)
	send(mut editor, platform.key_escape, 0, '')
	open_picker(mut editor, '"file://localhost${*root}/missing%2Dloose.txt#L1-L1"')
	send(mut editor, platform.key_f5, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'first\n'
	assert editor.document().is_dirty() && !os.exists(missing)
	println('editor integration: local links select ranges in unsaved tabs and reject unknown or remote targets')
	editor.open_path(loose.clone())!
	open_picker(mut editor, '../missing-loose.txt:2:3')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\nsecond'
	assert editor.document().cursor == 'first\nse'.len && !os.exists(missing)
	editor.open_path(loose.clone())!
	open_picker(mut editor, '"${missing}":1:3')
	os.write_file(missing, 'external')!
	send(mut editor, platform.key_f5, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\nsecond'
	assert editor.document().cursor == 2 && os.read_file(missing)! == 'external'
	println('editor integration: explicit Find File paths reuse unsaved tabs before and after refresh')
}

fn check_file_picker_path_prefixes(root &string) ! {
	project := os.join_path(*root, 'path-prefix-project')
	nested := os.join_path(project, 'nested')
	inside := os.join_path(project, 'relative file.txt')
	outside := os.join_path(*root, 'outside relative.txt')
	literal := os.join_path(project, 'literal.txt:2')
	home := os.join_path(*root, 'picker-home')
	home_file := os.join_path(home, 'home file.txt')
	os.mkdir_all(nested)!
	os.mkdir_all(home)!
	os.write_file(inside, 'header\nsecond\n')!
	os.write_file(os.join_path(nested, 'relative file.txt'), 'from nested')!
	os.write_file(outside, 'first\nsecond\nthird\nlast\n')!
	os.write_file(literal, 'literal suffix')!
	os.write_file(home_file, 'first\nsecond\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	editor.open_path(os.join_path(nested, 'relative file.txt'))!
	enter := platform.key_enter
	control := platform.mod_control

	open_picker(mut editor, './relative file.txt:2:3')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 'header\nse'.len

	open_picker(mut editor, '../outside relative.txt:2-3')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	assert editor.document().selected_text() == 'second\nthird\n'

	open_picker(mut editor, './literal.txt:2')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(literal)
	assert editor.document().cursor == 0

	$if !windows {
		backslash := '${project}/literal\\name.txt'
		os.write_file(backslash, 'backslash in filename')!
		open_picker(mut editor, './literal\\name.txt')
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.document().path == os.real_path(backslash)
		// Recursive cleanup joins path components and treats the literal
		// backslash as a separator. Remove this fixture by its exact path.
		os.rm(backslash)!
	}
	last_path := editor.document().path.clone()
	open_picker(mut editor, '../missing-prefix-file.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == last_path
	assert !os.exists(os.join_path(*root, 'missing-prefix-file.txt'))

	home_variable := $if windows { 'USERPROFILE' } $else { 'HOME' }
	previous_home := os.getenv_opt(home_variable)
	assert os.setenv(home_variable, home, true) == 0
	defer {
		if previous := previous_home {
			os.setenv(home_variable, previous, true)
		} else {
			os.unsetenv(home_variable)
		}
	}
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '~/home file.txt:2:2')
	editor.frame()!
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'no such file')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(home_file)
	assert editor.document().cursor == 'first\ns'.len
	println('editor integration: Find File opens explicit project-relative, parent-relative, and home paths')
}

fn check_file_picker_quoted_paths(root &string) ! {
	project := os.join_path(*root, 'quoted-path-project')
	inside := os.join_path(project, 'relative file.txt')
	outside := os.join_path(*root, 'outside quoted.txt')
	os.mkdir_all(project)!
	os.write_file(inside, 'header\nsecond\nthird\nlast\n')!
	os.write_file(outside, 'first\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	control := platform.mod_control

	open_picker(mut editor, '"${outside}":2:3')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	assert editor.document().cursor == 'first\nse'.len

	open_picker(mut editor, "'relative file.txt:2-3'")
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().selected_text() == 'second\nthird\n'

	open_picker(mut editor, '`file://localhost${*root}/outside%20quoted.txt#L2-L3`')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'no such file')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	assert editor.document().selected_text() == 'second\nthird\n'

	open_picker(mut editor, '"file://example.test${*root}/outside%20quoted.txt"')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(outside)
	send(mut editor, platform.key_escape, 0, '')

	$if !windows {
		literal := os.join_path(project, '"relative file.txt"')
		os.write_file(literal, 'quotes in filename')!
		open_picker(mut editor, '"relative file.txt"')
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.document().path == os.real_path(literal)
	}
	println('editor integration: Find File opens quoted paths and local links while preserving literal filenames')
}

fn check_file_picker_replacement_link(root &string) ! {
	project := os.join_path(*root, 'picker-link-replacement')
	original := os.join_path(project, 'notes.txt')
	destination := os.join_path(*root, 'replacement-target.txt')
	os.mkdir_all(project)!
	os.write_file(original, 'original')!
	os.write_file(destination, 'destination')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	send(mut editor, 0, 0, 'edited ')
	open_picker(mut editor, 'notes.txt:1:3')
	os.rm(original)!
	os.symlink(destination, original)!
	// The already visible result must keep the original path before F5.
	send(mut editor, platform.key_tab, 0, '')
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'edited original'
	assert editor.document().cursor == 2 && editor.document().is_dirty()
	open_picker(mut editor, 'notes.txt:1:3')
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, './notes.txt:1:5')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'destination'
	assert editor.document().path == os.real_path(destination) && editor.document().cursor == 4
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'edited original'
	assert editor.document().cursor == 2 && editor.document().is_dirty()
	assert os.is_link(original) && os.read_file(destination)! == 'destination'
	println('editor integration: Find File keeps an edited tab separate from a replacement link destination')

	// Even an already open destination must not consume a different mark.
	pending := os.join_path(project, 'pending.txt')
	os.write_file(pending, 'pending')!
	open_picker(mut editor, 'pending.txt:1:4')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(pending)!
	os.symlink(destination, pending)!
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('points elsewhere')
	assert editor.document().text() == 'edited original'
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	assert editor.status.contains('pending.txt')
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.status.contains('pending.txt')
	assert editor.document().text() == 'edited original'
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.status.contains('points elsewhere') && editor.document().text() == 'edited original'
	os.rm(pending)!
	os.write_file(pending, 'restored')!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	assert editor.document().cursor == 3 && os.read_file(destination)! == 'destination'
	println('editor integration: redirected marks stay available for retry at the original location')

	another := os.join_path(project, 'another.txt')
	os.write_file(another, 'before')!
	open_picker(mut editor, 'another.txt:1:6')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(another)!
	os.symlink(destination, another)!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 200, y: $if macos { 135 } $else { 191 } })!
	assert editor.prompt == .file_picker && editor.status.contains('points elsewhere')
	assert editor.document().text() == 'restored'
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'destination'
	assert editor.document().cursor == 5
	println('editor integration: unmarking a redirected search result allows opening its new destination')

	// The alias can change while the original resolved file still exists.
	open_picker(mut editor, './another.txt:1:3')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	os.rm(another)!
	os.symlink(pending, another)!
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	assert editor.document().cursor == 2

	open_picker(mut editor, '"./another.txt":1:5')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(another)!
	os.symlink(destination, another)!
	send(mut editor, platform.key_tab, 0, '')
	primary := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, `c`, primary | platform.mod_alt | platform.mod_shift, '')
	assert editor.status.contains('outside the Find File search folder')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'destination'
	assert editor.document().cursor == 4
	println('editor integration: unmarking re-resolves explicit links in review and search with their locations')

	open_picker(mut editor, './another.txt:1:2')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	os.rm(another)!
	os.symlink(pending, another)!
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'destination'
	assert editor.document().cursor == 1
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	assert editor.document().cursor == 1

	// A successful mark can leave the picker open to review a different failure.
	missing := os.join_path(project, 'unavailable.txt')
	os.write_file(missing, 'temporary')!
	open_picker(mut editor, './unavailable.txt')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, './another.txt:1:4')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(missing)!
	os.rm(another)!
	os.symlink(destination, another)!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status.contains('unavailable.txt') && editor.document().text() == 'restored'
	assert editor.document().cursor == 3
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().text() == 'destination' && editor.document().cursor == 3
	send(mut editor, platform.key_enter, 0, '')
	assert editor.status.contains('unavailable.txt')
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: successful opens refresh explicit links after Shift+Enter and partial batches')

	open_picker(mut editor, './pending.txt')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, './another.txt:1:2')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	os.rm(another)!
	os.symlink(pending, another)!
	send(mut editor, platform.key_escape, platform.mod_shift, '')
	assert editor.prompt == .file_picker
	assert editor.document().text() == 'destination' && editor.document().cursor == 3
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	assert editor.document().cursor == 1
	println('editor integration: Shift+Escape clears review and resolves the original query again')
}

fn check_file_picker_unsaved_paths(root &string) ! {
	project := os.join_path(*root, 'picker-unsaved')
	folder := os.join_path(project, 'notes')
	draft := os.join_path(folder, 'proposal.txt')
	os.mkdir_all(folder)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	editor.open_path(draft.clone())!
	send(mut editor, 0, 0, 'title\nproposal')
	editor.open_path(os.join_path(*root, 'prps.txt'))!
	send(mut editor, 0, 0, 'outside')

	open_picker(mut editor, 'prps:2:3')
	finish_file_scan(mut editor)
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'title\nproposal'
	assert editor.document().cursor == 'title\npr'.len && !os.exists(draft)
	open_picker(mut editor, './notes')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'proposal.txt:1:3')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'unmatched/')
	send(mut editor, platform.key_f5, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 2
	assert editor.document().is_dirty() && !os.exists(draft)
	println('editor integration: fuzzy Find File matches named unsaved tabs in scope and keeps their marks')

	removed := os.join_path(folder, 'minutes.txt')
	os.write_file(removed, 'original')!
	editor.open_path(removed.clone())!
	send(mut editor, 0, 0, 'edited ')
	editor.open_path(draft.clone())!
	open_picker(mut editor, 'mnts:1:4')
	finish_file_scan(mut editor)
	os.rm(removed)!
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'edited original'
	assert editor.document().cursor == 3 && editor.document().is_dirty()
	assert !os.exists(removed)

	editor.open_path(draft.clone())!
	open_picker(mut editor, 'mnts:1:2')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'edited original'
	assert editor.document().cursor == 1 && !os.exists(removed)
	println('editor integration: deleted files with open tabs remain searchable after F5 and reopening Find File')

	open_picker(mut editor, './notes/minutes.txt:1:2')
	editor.frame()!
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	editor.frame()!
	missing_row := editor.window.pixel_checksum()!
	os.write_file(removed, 'external')!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! != missing_row
	os.rm(removed)!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == missing_row
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'edited original' && editor.document().cursor == 1
	println('editor integration: F5 updates missing labels on marked paths with locations')

	editor.open_path(draft.clone())!
	open_picker(mut editor, 'minutes.txt:1:4')
	os.mkdir(removed)!
	child := os.join_path(removed, 'agenda.txt')
	os.write_file(child, 'agenda')!
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'edited original'
	assert editor.document().cursor == 3 && editor.document().is_dirty()

	open_picker(mut editor, 'agenda')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(child)
	open_picker(mut editor, 'notes/minutes.txt/')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, './agenda.txt:1:2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'agenda'
	assert editor.document().cursor == 1 && os.is_dir(removed)
	println('editor integration: Find File keeps the edited tab and searches its replacement folder')
}

fn check_file_picker_recent_paths(root &string) ! {
	project := os.join_path(*root, 'file-picker-recency')
	older := os.join_path(project, 'z-history', 'a', 'report.txt')
	newer := os.join_path(project, 'z-history', 'z', 'report.txt')
	missing := os.join_path(project, 'removed.txt')
	outside := os.join_path(*root, 'file-picker-recency-peer.txt')
	browse := os.join_path(project, 'a-browse.txt')
	os.mkdir_all(os.dir(older))!
	os.mkdir_all(os.dir(newer))!
	for index in 0 .. 260 {
		os.write_file(os.join_path(project, 'noise${index:03}.txt'), '')!
	}
	os.write_file(older, 'older')!
	os.write_file(newer, 'newer')!
	os.write_file(missing, 'removed')!
	os.write_file(outside, 'outside')!
	os.write_file(browse, 'browse')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	editor.open_path(older.clone())!
	editor.open_path(newer.clone())!
	send(mut editor, 0, 0, 'unsaved ')
	editor.open_path(missing.clone())!
	send(mut editor, `w`, platform.mod_control, '')
	os.rm(missing)!
	editor.open_path(outside.clone())!

	open_picker(mut editor, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(newer)
	assert editor.document().text() == 'unsaved newer' && editor.document().is_dirty()

	open_picker(mut editor, 'history/report')
	finish_file_scan(mut editor)
	// Zed selects past the open file, and its Create File row ends the list.
	$if !macos {
		for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
	}
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(older)
	$if macos {
		open_picker(mut editor, 'history/report')
		finish_file_scan(mut editor)
		for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, platform.key_f5, 0, '')
		finish_file_scan(mut editor)
		send(mut editor, platform.key_enter, 0, '')
		created := os.join_path(project, 'history', 'report')
		assert editor.prompt == .none && editor.document().path == created
		assert !os.exists(created) && editor.document().text().len == 0
		send(mut editor, `w`, platform.mod_control, '')
	}

	open_picker(mut editor, 'no such file')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	// Without a query, Zed's finder lists only the recently opened files,
	// most recent first: older, which the last step opened, then newer.
	$if macos {
		assert editor.prompt == .none && editor.document().path == os.real_path(newer)
	} $else {
		assert editor.prompt == .none && editor.document().path == os.real_path(browse)
	}
	println('editor integration: Find File shows local recent files first and lists each file once')
}

fn check_file_picker_open_and_continue(root &string) ! {
	project := os.join_path(*root, 'file-picker-open-and-continue')
	os.mkdir_all(project)!
	for name in ['notes-a.txt', 'notes-b.txt', 'notes-c.txt', 'notes-d.txt'] {
		os.write_file(os.join_path(project, name), 'header\n${name}\n')!
	}
	second := os.join_path(project, 'notes-b.txt')
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	shift := platform.mod_shift

	open_picker(mut editor, 'notes:2:2')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'header\nnotes-a.txt\n'
	assert editor.document().cursor == 'header\nn'.len

	os.rm(second)!
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('notes-b.txt')
	assert editor.document().text() == 'header\nnotes-a.txt\n'
	os.write_file(second, 'header\nnotes-b.txt\n')!
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'header\nnotes-b.txt\n'
	assert editor.document().cursor == 'header\nn'.len
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'header\nnotes-c.txt\n'
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'header\nnotes-d.txt\n'

	open_picker(mut editor, '${second}:2:3')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(second)
	assert editor.document().cursor == 'header\nno'.len
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(second)
	send(mut editor, `2`, platform.mod_control, '')
	assert editor.document().text() == 'header\nnotes-a.txt\n'
	send(mut editor, `9`, platform.mod_control, '')
	assert editor.document().text() == 'header\nnotes-d.txt\n'
	println('editor integration: Find File opens successive results, retries stale files, and keeps opened tabs')
}

fn check_file_picker_marked_results(root &string) ! {
	project := os.join_path(*root, 'file-picker-marked')
	os.mkdir_all(project)!
	for name in ['selection-a.txt', 'selection-b.txt', 'selection-c.txt', 'selection-d.txt'] {
		os.write_file(os.join_path(project, name), 'header\n${name}\n')!
	}
	second := os.join_path(project, 'selection-b.txt')
	third := os.join_path(project, 'selection-c.txt')
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	tab := platform.key_tab
	enter := platform.key_enter

	open_picker(mut editor, 'selection:2:2')
	for _ in 0 .. 3 { send(mut editor, tab, 0, '') }
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	os.rm(second)!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.status.contains('selection-b.txt')
	assert editor.status.starts_with('1 file failed to open.')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .file_picker
	assert editor.document().text() == 'header\nselection-c.txt\n'
	assert editor.document().cursor == 'header\ns'.len

	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'no such file')
	os.write_file(second, 'header\nselection-b.txt\n')!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(second)
	assert editor.document().cursor == 'header\ns'.len
	send(mut editor, `2`, platform.mod_control, '')
	assert editor.document().text() == 'header\nselection-a.txt\n'
	send(mut editor, `3`, platform.mod_control, '')
	assert editor.document().text() == 'header\nselection-c.txt\n'

	open_picker(mut editor, 'selection')
	send(mut editor, tab, 0, '')
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, tab, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'header\nselection-c.txt\n'

	open_picker(mut editor, 'selection-a:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, '${third}:1:2')
	editor.frame()!
	send(mut editor, enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(third)
	assert editor.document().cursor == 1
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'selection-d:2-2')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'no such file')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'header\nselection-d.txt\n'
	assert editor.document().selected_text() == 'selection-d.txt\n'
	send(mut editor, `2`, platform.mod_control, '')
	assert editor.document().text() == 'header\nselection-a.txt\n'
	assert editor.document().cursor == 'header\nse'.len
	println('editor integration: Find File retains marks, positions, and failed opens across query changes')

	left := os.join_path(project, 'retry-a.txt')
	right := os.join_path(project, 'retry-b.txt')
	os.write_file(left, 'left')!
	os.write_file(right, 'right')!
	open_picker(mut editor, 'retry:1:3')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, './selection-d.txt')
	send(mut editor, tab, 0, '')
	os.rm(left)!
	os.write_file(right, 'binary\x00data')!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.status.starts_with('2 files failed to open.')
	assert editor.status.contains('retry-a.txt') && editor.document().path.ends_with('selection-d.txt')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_x: -1 })!
	assert editor.status.starts_with('2 files failed to open.')
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_y: -1 })!
	assert editor.status.starts_with('2 files failed to open.')
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_x: 1, wheel_y: 1 })!
	assert editor.status.contains('NUL')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.status.len == 0
	send(mut editor, tab, platform.mod_shift, '')
	assert editor.status.contains('NUL')
	send(mut editor, tab, platform.mod_shift, '')
	send(mut editor, enter, 0, '')
	assert editor.status.starts_with('2 files failed to open.') && editor.status.contains('NUL')
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_y: 1 })!
	assert editor.status.starts_with('2 files failed to open.')
	send(mut editor, platform.key_up, platform.mod_alt, '')
	assert editor.status.contains('NUL')
	send(mut editor, platform.key_down, 0, '')
	assert editor.status.contains('retry-a.txt')
	// Drop the first failure and retry only the second, despite the unrelated query.
	send(mut editor, tab, 0, '')
	assert editor.status.contains('NUL')
	editor.status = ''
	editor.frame()!
	failed_row := editor.window.pixel_checksum()!
	send(mut editor, platform.key_f5, 0, '')
	assert editor.status.len == 0
	editor.frame()!
	assert editor.window.pixel_checksum()! != failed_row
	os.write_file(right, 'returned')!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'returned'
	assert editor.document().cursor == 2 && !os.exists(left)
	println('editor integration: failed batches show only remaining marks for removal and retry')
}

fn check_file_picker_direct_marks(root &string) ! {
	project := os.join_path(*root, 'file-picker-direct-marks')
	indexed := os.join_path(project, 'project-choice.txt')
	outside := os.join_path(*root, 'outside-mark.txt')
	linked := os.join_path(*root, 'linked mark.txt')
	os.mkdir_all(project)!
	os.write_file(indexed, 'project file\n')!
	os.symlink(indexed, os.join_path(project, 'project-link.txt'))!
	os.write_file(outside, 'header\nsecond\nthird\n')!
	os.write_file(linked, 'first\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	tab := platform.key_tab
	enter := platform.key_enter
	control := platform.mod_control

	open_picker(mut editor, 'project-choice:1:2')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${outside}:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'file://localhost${*root}/linked%20mark.txt#L2-L3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${indexed}:1:3')
	editor.frame()!
	send(mut editor, tab, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(linked)
	assert editor.document().selected_text() == 'second\nthird\n'
	send(mut editor, `2`, control, '')
	assert editor.document().path == os.real_path(outside)
	assert editor.document().cursor == 'header\nse'.len

	open_picker(mut editor, indexed.clone())
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'project-link')
	editor.frame()!
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	// A trailing separator keeps Zed's Create File row away.
	send(mut editor, 0, 0, 'no such file/')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(outside)
	send(mut editor, platform.key_escape, 0, '')

	open_picker(mut editor, '${outside}:1:2')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${outside}:1:3')
	send(mut editor, enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().cursor == 2
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'no such file/')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().cursor == 2
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: Find File marks absolute paths and local links, shares marks, and retains locations')

	unusual := os.join_path(project, 'two\nlines:2:3')
	os.write_file(unusual, 'first\nsecond')!
	plain := editorapp.local_file_url(&unusual, none)!
	assert plain.ends_with('/two%0Alines:2:3')
	for suffix in ['', '#L2C0', '#LC3', '#L2C4294967296'] {
		reference := plain + suffix
		target := editorapp.local_file_url_document(&reference)!
		assert target.location == none && target.path == os.real_path(unusual)
	}
	link := editorapp.local_file_url(&unusual, editorapp.FileLocation{ line: 2, column: 3 })!
	open_picker(mut editor, link)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'first\nsecond'
	assert editor.document().cursor == 8
	println('editor integration: Find File links preserve line breaks in filenames and saved columns')
}

fn check_file_picker_pages(root &string) ! {
	project := os.join_path(*root, 'picker-pages')
	os.mkdir_all(project)!
	for index in 0 .. 19 {
		os.write_file(os.join_path(project, 'item-${index:02}.txt'), 'row ${index}')!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 600)!, 760, 600)!
	editor.open_path(project.clone())!
	// At this height the Mac finder also shows a partially clipped row.
	page := $if macos { 13 } $else { 9 }
	open_picker(mut editor, 'item:1:3')
	for _ in 0 .. 19 { send(mut editor, platform.key_tab, 0, '') }
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	send(mut editor, platform.key_page_down, platform.mod_alt, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_page_down, 0, '')
	editor.frame()!
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().text() == 'row 0' && editor.document().cursor == 2
	// Opening the moved mark leaves its successor at the same index.
	send(mut editor, platform.key_page_up, 0, '')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().text() == 'row 1'
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_page_up, platform.mod_alt, '')
	send(mut editor, platform.key_home, 0, '')
	for _ in 0 .. 16 - page { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().text() == 'row 18'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: Find File moves marks by full visible pages and keeps locations')
}

fn check_file_picker_mark_review(root &string) ! {
	project := os.join_path(*root, 'file-picker-mark-review')
	first := os.join_path(project, 'alpha.txt')
	skipped := os.join_path(project, 'skip.txt')
	last := os.join_path(*root, 'review range.txt')
	os.mkdir_all(project)!
	os.write_file(first, 'header\nsecond\n')!
	os.write_file(skipped, 'skip')!
	os.write_file(last, 'first\nsecond\nthird\nlast\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	tab := platform.key_tab
	enter := platform.key_enter
	shift := platform.mod_shift
	control := platform.mod_control

	open_picker(mut editor, 'alpha:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'skip')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${last}:2-3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'no such file')
	send(mut editor, tab, shift, '')
	editor.frame()!
	// A mark outside the search root keeps its range while its path changes.
	available := editor.window.pixel_checksum()!
	send(mut editor, tab, shift, '')
	os.rm(last)!
	send(mut editor, tab, shift, '')
	editor.frame()!
	missing := editor.window.pixel_checksum()!
	assert missing != available
	os.mkdir(last)!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	folder := editor.window.pixel_checksum()!
	assert folder != missing && folder != available
	os.rmdir(last)!
	os.write_file(last, 'first\nsecond\nthird\nlast\n')!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == available
	println('editor integration: mark review distinguishes missing paths and folders and clears restored labels')
	// The second row.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: $if macos { 200 } $else { 100 }, y: $if macos {
		166 } $else { 213 } })!
	send(mut editor, tab, 0, '')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, tab, shift, '')
	// Removing the middle mark leaves the last file selected across Escape.
	send(mut editor, platform.key_up, 0, '')
	editor.frame()!
	before_failure := editor.window.pixel_checksum()!
	os.rm(first)!
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('alpha.txt')
	// Exclude the status bar error when comparing the marked rows.
	editor.status = ''
	editor.frame()!
	after_failure := editor.window.pixel_checksum()!
	assert after_failure != before_failure
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == after_failure
	os.write_file(first, 'header\nsecond\n')!
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(first)
	assert editor.document().cursor == 'header\nse'.len
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(last)
	assert editor.document().selected_text() == 'second\nthird\n'
	send(mut editor, `3`, control, '')
	assert editor.document().path == os.real_path(last)

	open_picker(mut editor, 'alpha')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, shift, '')
	send(mut editor, tab, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)

	// alpha.txt is open, so Zed would select the Create File row for `alpha`.
	open_picker(mut editor, 'alpha.txt')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, shift, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, 'skip')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(skipped)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	println('editor integration: Find File reviews marks, removes entries, and returns to the search')

	open_picker(mut editor, './alpha.txt:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${last}:2-3')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, shift, '')
	send(mut editor, platform.key_up, platform.mod_alt, '')
	send(mut editor, platform.key_down, platform.mod_alt, '')
	send(mut editor, platform.key_down, platform.mod_alt, '')
	editor.frame()!
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_f5, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	assert editor.document().cursor == 'header\nse'.len
	send(mut editor, `3`, control, '')
	assert editor.document().path == os.real_path(last)
	assert editor.document().selected_text() == 'second\nthird\n'
	println('editor integration: reordered marks retain their opening order and locations across Escape and F5')

	open_picker(mut editor, './alpha.txt:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, './skip.txt:1:2')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '${last}:2-3')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, shift, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_home, platform.mod_alt, '')
	send(mut editor, platform.key_home, platform.mod_alt, '')
	// The range moved from last to first. Move the next mark to the end.
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_end, platform.mod_alt, '')
	send(mut editor, platform.key_end, platform.mod_alt, '')
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, enter, shift, '')
	assert editor.document().path == os.real_path(last)
	assert editor.document().selected_text() == 'second\nthird\n'
	send(mut editor, enter, shift, '')
	assert editor.document().path == os.real_path(skipped) && editor.document().cursor == 1
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	assert editor.document().cursor == 'header\nse'.len
	println('editor integration: Home and End select marks and Alt moves them to either end with locations')

	retry := os.join_path(project, 'retry.txt')
	os.write_file(retry, 'initial')!
	open_picker(mut editor, './retry.txt:1:3')
	send(mut editor, tab, 0, '')
	send(mut editor, tab, shift, '')
	os.rm(retry)!
	send(mut editor, enter, shift, '')
	assert editor.status.contains('retry.txt')
	os.write_file(retry, 'restored')!
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'restored'
	assert editor.document().cursor == 2
	editor.frame()!
	restored := editor.window.pixel_checksum()!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	assert editor.window.pixel_checksum()! == restored
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: retrying a marked direct path clears its missing label')
}

fn check_file_picker_copy_path(root &string) ! {
	project := os.join_path(*root, 'copy-path-project')
	os.mkdir_all(project)!
	os.write_file(os.join_path(project, 'local.txt'), 'local')!
	os.write_file(os.join_path(*root, 'copy-outside.txt'), 'outside')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	primary := $if macos { platform.mod_super } $else { platform.mod_control }
	copy_modifiers := primary | platform.mod_alt
	open_picker(mut editor, 'local:1:2')
	send(mut editor, `c`, copy_modifiers, '')
	assert editor.prompt == .file_picker && editor.status.contains('OS clipboard')
	assert editor.document().path.len == 0
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, primary, '')
	send(mut editor, 0, 0, '../copy-outside.txt')
	send(mut editor, `c`, copy_modifiers | platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('outside the Find File search folder')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	send(mut editor, `c`, primary | platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('OS clipboard')
	send(mut editor, `r`, primary | platform.mod_shift, '')
	assert editor.status.contains('outside the Find File search folder') && editor.status.contains('copy-outside.txt')
	send(mut editor, `l`, primary | platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('OS clipboard')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `r`, primary | platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.status.contains('OS clipboard')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'local'
	assert editor.document().cursor == 1
	println('editor integration: Find File copy failures preserve the search and marked results')
}

fn check_folder_file_picker(root &string) ! {
	project := os.join_path(*root, 'folder file picker')
	folder := os.join_path(project, 'lib')
	nested := os.join_path(folder, '資料')
	sibling := os.join_path(project, 'library')
	os.mkdir_all(nested)!
	os.mkdir(sibling)!
	inside := os.join_path(nested, 'inside.txt')
	draft := os.join_path(folder, 'draft.txt')
	outside := os.join_path(sibling, 'outside-only.txt')
	os.write_file(inside, 'header\ninside\n')!
	os.write_file(draft, 'draft')!
	os.write_file(outside, 'outside')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	editor.open_path(outside.clone())!
	menu := platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 79 }
	editor.handle_event(&menu)!
	assert editor.prompt == .project_menu
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'Find File in Folder')
	enter := platform.key_enter
	control := platform.mod_control
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker
	// A trailing separator keeps Zed's Create File row away.
	send(mut editor, 0, 0, 'outside-only/')
	finish_file_scan(mut editor)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(outside)
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, './資料/inside.txt:2:2')
	editor.frame()!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 'header\ni'.len

	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Find File in Folder')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, 'draft/')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(inside)
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, './inside.txt:1:2')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == 1

	editor.handle_event(&menu)!
	assert editor.prompt == .project_menu
	$if macos {
		// Zed's menu has no Find File in Folder; the palette keeps it for
		// the folder the menu selected.
		send(mut editor, platform.key_escape, 0, '')
		open_command_palette(mut editor, 'Find File in Folder')
	} $else {
		for _ in 0 .. 7 { send(mut editor, platform.key_down, 0, '') }
	}
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, 'draft')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(draft)

	open_picker(mut editor, 'outside-only')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	println('editor integration: Find File in Folder scopes filenames and paths to the selected folder or file’s parent')
}

fn check_file_picker_enters_folder(root &string) ! {
	project := os.join_path(*root, 'directory-picker-project')
	source := os.join_path(project, 'src')
	external := os.join_path(*root, 'outside scope')
	inside := os.join_path(project, 'top.txt')
	linked := os.join_path(external, 'leaf.txt')
	os.mkdir_all(source)!
	os.mkdir(external)!
	os.write_file(os.join_path(source, 'nested.txt'), 'nested')!
	os.write_file(inside, 'header\nsecond\n')!
	os.write_file(linked, 'first\nsecond\n')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	control := platform.mod_control
	tab := platform.key_tab

	open_picker(mut editor, './src')
	$if macos {
		send(mut editor, enter, platform.mod_alt, '')
		assert editor.prompt == .file_picker && editor.status.contains('search this folder')
	}
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, 0, 0, './top.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '../')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0

	send(mut editor, 0, 0, 'top:2:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, 0, 0, '"file://localhost${*root}/outside%20scope"')
	editor.frame()!
	send(mut editor, tab, 0, '')
	assert editor.status.contains('search this folder')
	send(mut editor, enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, 0, 0, './leaf.txt:2:2')
	send(mut editor, tab, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(linked)
	assert editor.document().cursor == 'first\ns'.len
	send(mut editor, `2`, control, '')
	assert editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 'header\nse'.len
	println('editor integration: Find File enters folder paths, parent folders, and local folder links while retaining marks')

	open_picker(mut editor, 'src/')
	finish_file_scan(mut editor)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, '..')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, './top.txt:1:2')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 1

	// There is no literal sr folder, so the partial query still matches src/nested.txt.
	open_picker(mut editor, 'sr/')
	finish_file_scan(mut editor)
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'nested'
	println('editor integration: Find File enters exact relative folders and keeps partial folder queries fuzzy')

	open_picker(mut editor, 'src/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'x')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, 0, 0, './nested.txt:1:3')
	send(mut editor, tab, 0, '')
	send(mut editor, `a`, control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, tab, platform.mod_shift, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .file_picker
	editor.frame()!
	// The first press moves to the project. The second stays there.
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, 0, 0, './top.txt:1:4')
	send(mut editor, enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 3
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'nested'
	assert editor.document().cursor == 2
	println('editor integration: Backspace moves up from an empty Find File query and keeps marked locations')
}

fn check_file_picker_folder_history(root &string) ! {
	project := os.join_path(*root, 'picker-history')
	source := os.join_path(project, 'src')
	external := os.join_path(*root, 'history-external')
	os.mkdir_all(source)!
	os.mkdir(external)!
	os.write_file(os.join_path(source, 'inner.txt'), 'inner')!
	os.write_file(os.join_path(project, 'top.txt'), 'top')!
	os.write_file(os.join_path(external, 'outer.txt'), 'outer')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	alt := platform.mod_alt
	shift := platform.mod_shift
	left := platform.key_left
	right := platform.key_right
	open_picker(mut editor, 'src/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, './inner.txt:1:3')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, external.clone())
	send(mut editor, enter, shift, '')
	send(mut editor, left, alt, '')
	send(mut editor, 0, 0, './inner.txt:1:2')
	send(mut editor, enter, shift, '')
	assert editor.document().text() == 'inner' && editor.document().cursor == 1
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, right, alt, '')
	send(mut editor, 0, 0, './outer.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'outer'

	// A new visit after Back replaces the forward branch. Reopening the picker
	// starts at the project and cannot go back into the previous session.
	open_picker(mut editor, '')
	send(mut editor, left, alt, '')
	send(mut editor, 0, 0, './top.txt:1:2')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'src/')
	send(mut editor, enter, shift, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, left, alt, '')
	send(mut editor, 0, 0, external.clone())
	send(mut editor, enter, shift, '')
	send(mut editor, right, alt, '')
	send(mut editor, 0, 0, './outer.txt:1:4')
	send(mut editor, enter, shift, '')
	assert editor.document().text() == 'outer' && editor.document().cursor == 3
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'top' && editor.document().cursor == 1
	println('editor integration: Find File navigates folder history, branches after Back, and preserves marks')

	// A missing folder and one replaced by a file must not block either direction.
	transient := os.join_path(project, 'transient')
	replaced := os.join_path(project, 'replaced')
	os.mkdir(transient)!
	os.mkdir(replaced)!
	open_picker(mut editor, 'transient/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, '../replaced/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, '../src/')
	send(mut editor, enter, 0, '')
	os.rmdir(transient)!
	os.rmdir(replaced)!
	os.write_file(replaced, 'file')!
	send(mut editor, left, alt, '')
	send(mut editor, 0, 0, './top.txt:1:3')
	send(mut editor, enter, shift, '')
	assert editor.document().text() == 'top' && editor.document().cursor == 2
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, right, alt, '')
	send(mut editor, 0, 0, './inner.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'inner'

	// If no destination opens, keep the current position for a retry.
	os.mkdir(transient)!
	open_picker(mut editor, 'transient/')
	send(mut editor, enter, 0, '')
	send(mut editor, left, alt, '')
	os.rmdir(transient)!
	send(mut editor, right, alt, '')
	assert editor.prompt == .file_picker && editor.status.contains('transient')
	os.mkdir(transient)!
	os.write_file(os.join_path(transient, 'restored.txt'), 'restored')!
	send(mut editor, right, alt, '')
	send(mut editor, 0, 0, './restored.txt')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	println('editor integration: Find File skips unavailable history entries and retries restored folders')

	// Return directly from outside the project, keeping the marked location.
	open_picker(mut editor, 'src/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, external.clone())
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, './outer.txt:1:2')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_home, alt, '')
	send(mut editor, 0, 0, './top.txt:1:3')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'top' && editor.document().cursor == 2
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, left, alt, '')
	send(mut editor, 0, 0, './outer.txt:1:5')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'outer' && editor.document().cursor == 1

	// Without a project, opening another file must not change the original default.
	document := editorapp.open_document(os.join_path(project, 'top.txt'))!
	mut standalone := editorui.new_editor(document, platform.headless(760, 420)!, 760, 420)!
	open_picker(mut standalone, external.clone())
	send(mut standalone, enter, 0, '')
	send(mut standalone, 0, 0, './outer.txt')
	send(mut standalone, enter, shift, '')
	assert standalone.document().text() == 'outer'
	send(mut standalone, `a`, platform.mod_control, '')
	send(mut standalone, platform.key_backspace, 0, '')
	send(mut standalone, platform.key_home, alt, '')
	send(mut standalone, 0, 0, './top.txt')
	send(mut standalone, enter, 0, '')
	assert standalone.prompt == .none && standalone.document().text() == 'top'
	println('editor integration: Alt+Home restores the default Find File folder and keeps marked locations')
}

fn check_file_picker_refresh(root &string) ! {
	project := os.join_path(*root, 'picker-refresh')
	source := os.join_path(project, 'src')
	original := os.join_path(source, 'report-old.txt')
	updated := os.join_path(source, 'report-new.txt')
	os.mkdir_all(source)!
	os.write_file(original, 'old')!
	os.write_file(os.join_path(project, 'top.txt'), 'top')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	shift := platform.mod_shift
	refresh := platform.key_f5

	open_picker(mut editor, 'src/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'report:1:3')
	finish_file_scan(mut editor)
	os.mv(original, updated)!
	send(mut editor, refresh, 0, '')
	finish_file_scan(mut editor)
	editor.frame()!
	// Wheel movement must leave both Tab and Enter inactive until Down.
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_x: 1 })!
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_y: 1 })!
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_y: -1 })!
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(updated)
	assert editor.document().cursor == 2
	// Shift+Enter can advance to the macOS Create File row.
	send(mut editor, platform.key_up, 0, '')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, shift, '')
	send(mut editor, refresh, 0, '')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .file_picker
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, platform.key_backspace, 0, '')
	send(mut editor, platform.key_left, platform.mod_alt, '')
	send(mut editor, 0, 0, './top.txt')
	send(mut editor, enter, shift, '')
	assert editor.document().text() == 'top'
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'old' && editor.document().cursor == 2

	open_picker(mut editor, 'src/')
	send(mut editor, enter, 0, '')
	// An explicit position keeps the active file selected on macOS.
	send(mut editor, 0, 0, 'report:1:2')
	finish_file_scan(mut editor)
	away := os.join_path(project, 'away')
	os.mv(source, away)!
	send(mut editor, refresh, 0, '')
	assert editor.prompt == .file_picker && editor.status.contains('src')
	os.mv(away, source)!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(updated)
	assert editor.document().cursor == 1
	// An empty rescan must not select Create File. A later F5 retries
	// the missing path even when another file now ranks ahead of it.
	retry := os.join_path(project, 'retry')
	os.mkdir(retry)!
	target := os.join_path(retry, 'choice-z.txt')
	os.write_file(target, 'initial')!
	open_picker(mut editor, 'retry/')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'choice:1:3')
	os.rm(target)!
	send(mut editor, refresh, 0, '')
	editor.frame()!
	send(mut editor, enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(updated)
	os.write_file(os.join_path(retry, 'choice-a.txt'), 'other')!
	os.write_file(target, 'returned')!
	send(mut editor, refresh, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'returned'
	assert editor.document().cursor == 2
	println('editor integration: Find File refresh keeps queries, marks, history, and results on failure')
	$if macos {
		// The literal filename would normally outrank the path with a location.
		open_picker(mut editor, 'draft:1:3')
		finish_file_scan(mut editor)
		os.write_file(os.join_path(project, 'draft:1:3'), 'literal')!
		os.write_file(os.join_path(project, 'draft'), 'on disk')!
		send(mut editor, refresh, 0, '')
		finish_file_scan(mut editor)
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.document().text() == 'on disk'
		assert editor.document().cursor == 2
		println('editor integration: F5 follows the selected Create File path when the file appears')

		open_picker(mut editor, 'late-report.txt:2:3')
		finish_file_scan(mut editor)
		os.write_file(os.join_path(project, 'late-report.txt'), 'header\nreport')!
		send(mut editor, enter, 0, '')
		assert editor.prompt == .none && editor.document().text() == 'header\nreport'
		assert editor.document().cursor == 'header\nre'.len
		println('editor integration: Create File honors the location when the file appears before Enter')
	}
}

fn check_file_picker_refresh_selection(root &string) ! {
	project := os.join_path(*root, 'picker-refresh-selection')
	os.mkdir_all(project)!
	os.write_file(os.join_path(project, 'item-b.txt'), 'first')!
	os.write_file(os.join_path(project, 'item-c.txt'), 'selected')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 420)!, 760, 420)!
	editor.open_path(project.clone())!
	open_picker(mut editor, 'item:1:3')
	send(mut editor, platform.key_down, 0, '')
	// Move the selected result into a later batch and change its rank.
	for index in 0 .. 530 {
		os.write_file(os.join_path(project, 'a${index}.txt'), '')!
	}
	os.write_file(os.join_path(project, 'item-a.txt'), 'new')!
	// A match in the first batch must not become an implicit target while
	// the previous selection is still in a later batch.
	os.write_file(os.join_path(project, '0-item.txt'), 'partial')!
	send(mut editor, platform.key_f5, 0, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, wheel_y: 1 })!
	copy := $if macos { platform.mod_super } $else { platform.mod_control }
	send(mut editor, `c`, copy | platform.mod_alt, '')
	assert editor.status.contains('Select a result')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'selected' && editor.document().cursor == 2

	// A fresh selection while scanning takes precedence over restoration.
	open_picker(mut editor, 'item:1')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_f5, 0, '')
	send(mut editor, platform.key_up, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'selected'
	println('editor integration: F5 tracks the highlighted path across scan batches until the user moves')

	// The existing filler files put the subfolders in later batches. Literal
	// filenames outrank the original file with a line and column suffix.
	original := os.join_path(project, '0-report.txt')
	os.write_file(original, 'original')!
	open_picker(mut editor, '0-report.txt:1:3')
	finish_file_scan(mut editor)
	for index in 0 .. 50 {
		folder := os.join_path(project, 'reports-${index}')
		os.mkdir(folder)!
		os.write_file(os.join_path(folder, '0-report.txt:1:3'), 'literal')!
	}
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, `c`, copy | platform.mod_alt, '')
	assert editor.status.contains('Select a result')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .file_picker && editor.document().text() == 'selected'

	// With 49 higher-ranked files, F5 can restore the original at row 50.
	os.rm(os.join_path(project, 'reports-0', '0-report.txt:1:3'))!
	send(mut editor, platform.key_f5, 0, '')
	finish_file_scan(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(original)
	assert editor.document().cursor == 2
	println('editor integration: Find File retries a selection displaced by later batches at the result limit')
}

fn check_file_picker_previews(root &string) ! {
	project := os.join_path(*root, 'file-picker-previews')
	os.mkdir_all(project)!
	for name in ['a.txt', 'b.txt', 'c.txt', 'obsolete.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 459)!, 760, 459)!
	editor.open_path(project.clone())!
	enter := platform.key_enter
	alt := platform.mod_alt

	open_picker(mut editor, 'no such file/')
	send(mut editor, enter, alt, '')
	assert editor.prompt == .file_picker && editor.document().path.len == 0
	send(mut editor, platform.key_escape, 0, '')
	for name in ['a.txt', 'b.txt'] {
		open_picker(mut editor, name.clone())
		send(mut editor, enter, alt, '')
		assert editor.prompt == .none && editor.document().text() == name
	}
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'

	// A position keeps Zed from selecting past the open file.
	open_picker(mut editor, 'b.txt:1')
	send(mut editor, enter, 0, '')
	open_picker(mut editor, 'c.txt')
	send(mut editor, enter, alt, '')
	assert editor.document().text() == 'c.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'
	send(mut editor, 0, 0, 'edited ')
	open_picker(mut editor, 'b.txt:1')
	send(mut editor, enter, alt, '')
	assert editor.document().text() == 'edited b.txt' && editor.document().is_dirty()

	open_picker(mut editor, 'obsolete.txt')
	os.rm(os.join_path(project, 'obsolete.txt'))!
	send(mut editor, enter, alt, '')
	assert editor.prompt == .file_picker && editor.status.contains('obsolete.txt')
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().text() == 'c.txt'
	println('editor integration: Find File previews reuse one tab, keep explicitly opened files, and report stale results')
}
