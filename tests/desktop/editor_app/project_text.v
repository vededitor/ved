// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os
import time

fn find_project_text(mut editor editorui.Editor, query string) {
	send(mut editor, `f`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.prompt == .project_search
	send(mut editor, 0, 0, query)
	settle_project_search(mut editor)
}

// open_project_match opens the selected match: Enter in the list on Linux,
// Alt+Enter, Zed's Open Excerpts, in the macOS search tab.
fn open_project_match(mut editor editorui.Editor) {
	$if macos {
		send(mut editor, platform.key_enter, platform.mod_alt, '')
	} $else {
		send(mut editor, platform.key_enter, 0, '')
	}
}

// select_project_match_in selects the nth match, from zero, in a
// project-relative path. The macOS search tab lists files in path order.
fn select_project_match_in(mut editor editorui.Editor, path string, nth int) {
	$if macos {
		paths := editor.project_match_paths()
		mut seen := 0
		for index, match_path in paths {
			if match_path == path {
				if seen == nth {
					editor.select_project_match(index)
					return
				}
				seen++
			}
		}
		assert false, 'no match ${nth} in ${path}: ${paths}'
	}
}

fn settle_project_search(mut editor editorui.Editor) {
	idle := platform.Event{ kind: .none }
	for _ in 0 .. 10 {
		editor.handle_event(&idle) or { panic(err) }
	}
}

fn search_first_project_folder(mut editor editorui.Editor) ! {
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: project_left(editor.window.width) + 34, y: 79 })!
	assert editor.prompt == .project_menu
	// Find in Folder is the seventh entry in both menus: Zed's, which opens
	// without a selection, and zed.v's own.
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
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
	search_first_project_folder(mut editor)!
	send(mut editor, 0, 0, 'outside-only')
	settle_project_search(mut editor)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'needle')
	settle_project_search(mut editor)
	editor.frame()!
	open_project_match(mut editor)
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
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().path == os.real_path(disk)
	assert editor.document().selected_text() == 'needle'
	reveal_active_project_file(mut editor)
	open_command_palette(mut editor, 'Find in Folder')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .project_search
	settle_project_search(mut editor)
	open_project_match(mut editor)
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
	select_project_match_in(mut editor, 'open.txt', 0)
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().is_dirty()
	assert editor.document().selected_text() == 'Straße'
	send(mut editor, `g`, find_step_modifier, ''.to_owned())
	assert editor.document().selected_text() == 'STRASSE'

	find_project_text(mut editor, 'strasse'.to_owned())
	$if macos {
		select_project_match_in(mut editor, 'disk.txt', 0)
	} $else {
		send(mut editor, platform.key_down, 0, ''.to_owned())
		send(mut editor, platform.key_down, 0, ''.to_owned())
	}
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().path == os.real_path(disk_file)
	assert editor.document().line_ending_label() == 'CRLF'
	assert editor.document().selected_text() == 'STRASSE'
	assert editor.document().bookmark_rows() == [0]
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 1, column: 2 }
	assert os.read_file(open_file)! == 'disk content'
	println('editor integration: project search options, unsaved buffers, and Unicode disk matches passed')
	$if macos {
		check_project_search_keeps_preview(root)!
		check_project_search_tab(root)!
	}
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
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().selected_text() == 'needle'

	click_project_file(mut editor, 1, 1)!
	assert editor.document().path == os.real_path(second)
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(first) && editor.document().selected_text() == 'needle'
	// On macOS the search tab follows the file it was opened from.
	send(mut editor, $if macos { `4` } $else { `3` }, platform.mod_super, '')
	assert editor.document().path == os.real_path(second)
	println('editor integration: opening a project search match keeps the existing preview tab')
}

fn check_project_search_sticky_header(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'sticky search header')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'a.txt'), 'cat\n'.repeat(24))!
		os.write_file(os.join_path(project, 'b.txt'), 'cat\n'.repeat(12))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		editor.frame()!
		x, line_y := editor.search_tab_line_point(1)!
		y := line_y - 1.5 * editor.row_height()
		wheel := platform.Event{ kind: .scroll, x: x, y: line_y, wheel_y: 2 }
		editor.handle_event(&wheel)!
		editor.frame()!
		// Collapse the pinned file, then expand it at the same point.
		for pass in 0 .. 2 {
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
			editor.frame()!
			if pass == 0 { assert editor.folded_search_files() == ['a.txt'] }
		}
		assert editor.folded_search_files().len == 0
		assert editor.cursor_position_label() == '1:4 (3 characters)'
		editor.handle_event(&wheel)!
		editor.frame()!
		// Open File on the pinned header targets the selection, not the
		// match scrolled underneath the button.
		open_x := project_left(editor.window.width) - 60
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: open_x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: open_x, y: y })!
		assert editor.prompt == .none && os.file_name(editor.document().path) == 'a.txt'
		assert editor.document().anchor == 0 && editor.document().selected_text() == 'cat'
	}
}

fn check_project_search_context(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'expand search context')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'notes.txt'), '1\n2\n3\ncat\n5\n6\n7\n8\n9\n10\n11\n12\n13\n14\ncat\n16\n17')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 740)!, 760, 740)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		editor.frame()!
		assert editor.search_tab_lines() == [2, 3, 4, 5, 6, 0, 13, 14, 15, 16, 17]
		_, y := editor.search_tab_line_point(0)!
		click := fn (mut editor editorui.Editor, top f64) ! {
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 18, y: top })!
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 18, y: top })!
			editor.frame()!
		}
		// The divider reveals both ends of a six-line gap, leaving two hidden.
		click(mut editor, y + 5 * editor.row_height())!
		assert editor.search_tab_lines() == [2, 3, 4, 5, 6, 7, 8, 0, 11, 12, 13, 14, 15, 16, 17]
		click(mut editor, y + 6 * editor.row_height())!
		assert editor.search_tab_lines() == [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]
		click(mut editor, y)!
		assert editor.search_tab_lines() == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]
		assert editor.cursor_position_label() == '4:4 (3 characters)'
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_left, 0, '')
		assert editor.search_tab_lines().len == 0
		send(mut editor, platform.key_right, 0, '')
		assert editor.search_tab_lines().len == 17
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.search_tab_lines() == [2, 3, 4, 5, 6, 0, 13, 14, 15, 16, 17]
		click(mut editor, y + 5 * editor.row_height())!
		click(mut editor, y + 7 * editor.row_height())!
		assert editor.search_tab_lines() == [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17]
	}
}

fn check_project_literal_replacement(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'literal project replacement')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		os.write_file(path, 'a.b\nπ\naxb\nπ\na.b\nπ')!
		services := platform.HostServices{
			set_title: fn (_ string) {}
			set_clipboard: fn (_ string) bool { return true }
			clipboard_text: fn () ?string { return 'one\r\ntwo\r\n三\r\nfour'.to_owned() }
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.hosted(760, 740, services)!, 760, 740)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'a.b\nπ')
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		editor.frame()!
		_, before := editor.search_tab_line_point(0)!
		send(mut editor, `v`, platform.mod_super, '')
		reply := editor.window.poll(0)!
		assert reply.kind == .clipboard
		editor.handle_event(&reply)!
		send(mut editor, platform.key_enter, platform.mod_control, '')
		send(mut editor, 0, 0, 'five')
		editor.frame()!
		_, after := editor.search_tab_line_point(0)!
		assert after - before == 50 && editor.search_query_row_count() == 2
		assert !editor.search_tab_unsaved()
		// The first line has scrolled out. Click the end of the second
		// visible line (三), then move up to edit the line above it.
		button_x, center := editor.search_tab_match_case_point()
		y := center + 40 + 14 + 16
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: button_x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: button_x, y: y })!
		send(mut editor, 0, 0, '!')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, 0, 0, '?')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert editor.search_tab_unsaved()
		send(mut editor, `s`, platform.mod_super, '')
		block := 'one\ntwo?\n三!\nfour\nfive'
		assert os.read_file(path)! == block + '\naxb\nπ\n' + block
	}
}

fn check_project_search_multiline_replacement(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'multiline project replacement')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'notes.txt'), 'a cat!\n2\n3\n4\n5\n6\ncat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 740)!, 760, 740)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
		settle_project_search(mut editor)
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, r'x\ny\nz\nπ')
		send(mut editor, platform.key_enter, 0, '')
		editor.frame()!
		assert editor.search_tab_lines() == [1, 2, 3, 4, 5, 6, 0, 8, 9, 10]
		assert editor.cursor_position_label() == '10:4 (3 characters)'
		x, y := editor.search_tab_line_point(0)!
		middle := y + editor.row_height()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: middle })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: middle })!
		assert editor.cursor_position_label() == '4:2 (4 lines, 7 characters)'
		last := y + 3 * editor.row_height()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: x, y: last })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: last })!
		assert editor.prompt == .none
		assert editor.document().selected_text() == 'x\ny\nz\nπ'
		assert editor.cursor_position_label() == '4:2 (4 lines, 7 characters)'
	}
}

fn check_project_search_click(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search result clicks')
		os.mkdir_all(project)!
		prefix := 'π cat\t資料     '
		os.write_file(os.join_path(project, 'notes.txt'), prefix + 'cat    cat\ncontext')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		editor.frame()!
		click := fn (mut editor editorui.Editor, offset int) ! {
			x, y := editor.search_tab_line_point(offset)!
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		}
		click(mut editor, prefix.len + 1)!
		assert editor.cursor_position_label() == '1:17 (3 characters)'
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		editor.frame()!
		click(mut editor, prefix.len + 4)!
		assert editor.cursor_position_label() == '1:17 (3 characters)'
		// A double-click on a context line must not open the old selection.
		x, y := editor.search_tab_line_point(prefix.len + 8)!
		context_y := y + editor.row_height()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: x, y: context_y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: context_y })!
		assert editor.prompt == .project_search
		click(mut editor, prefix.len + 6)!
		assert editor.prompt == .project_search && editor.cursor_position_label() == '1:24 (3 characters)'
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		assert editor.prompt == .none
		assert editor.document().text() == prefix + 'dog    cat\ncontext'
		assert editor.document().anchor == prefix.len + 7 && editor.document().selected_text() == 'cat'
	}
}

fn check_project_search_pages(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search result pages')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'a.txt'), 'cat\n'.repeat(60))!
		os.write_file(os.join_path(project, 'b.txt'), 'cat cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		editor.frame()!
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_page_down, 0, '')
		row := editor.cursor_position_label().all_before(':').int()
		assert row > 2 && row < 60, row.str()
		send(mut editor, platform.key_page_up, 0, '')
		send(mut editor, platform.key_page_up, 0, '')
		assert editor.cursor_position_label() == '1:4 (3 characters)'
		// Two extra toolbar rows reduce the space available for paging.
		send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, platform.key_escape, 0, '')
		editor.frame()!
		send(mut editor, platform.key_page_down, 0, '')
		shorter := editor.cursor_position_label().all_before(':').int()
		assert shorter > 1 && shorter < row, shorter.str()
		send(mut editor, platform.key_home, 0, '')
		// A folded file occupies only its header, even with sixty matches.
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, platform.key_page_down, 0, '')
		send(mut editor, platform.key_page_down, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
		assert editor.folded_search_files() == ['a.txt']
		send(mut editor, platform.key_page_up, 0, '')
		send(mut editor, platform.key_right, 0, '')
		assert editor.cursor_position_label() == '1:4 (3 characters)'
	}
}

fn check_project_search_fold_navigation(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'fold navigation')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'a.txt'), 'cat cat cat')!
		os.write_file(os.join_path(project, 'b.txt'), 'cat cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_end, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, platform.key_home, 0, '')
		assert editor.cursor_position_label() == '1:4 (3 characters)'
		send(mut editor, platform.key_left, 0, '')
		// Jump between folded headers, then expand to check the occurrence.
		send(mut editor, platform.key_down, platform.mod_super, '')
		assert editor.cursor_position_label() == '1:8 (7 characters)'
		assert editor.folded_search_files() == ['b.txt', 'a.txt']
		send(mut editor, platform.key_right, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
		send(mut editor, platform.key_up, platform.mod_super, '')
		assert editor.cursor_position_label() == '1:12 (11 characters)'
		send(mut editor, platform.key_right, 0, '')
		assert editor.cursor_position_label() == '1:4 (3 characters)'
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, platform.key_down, 0, '')
		assert editor.cursor_position_label() == '1:4 (3 characters)'
		send(mut editor, platform.key_down, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
		// Move back to the folded header and wrap past its hidden matches.
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_up, 0, '')
		assert editor.cursor_position_label() == '1:12 (11 characters)'
		send(mut editor, platform.key_up, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
		assert editor.folded_search_files() == ['a.txt']
		open_project_match(mut editor)
		assert os.file_name(editor.document().path) == 'b.txt' && editor.document().anchor == 4
		// A lone folded header stays put, but Cmd+G can still step inside it.
		os.rm(os.join_path(project, 'a.txt'))!
		find_project_text(mut editor, 'cat')
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_left, 0, '')
		send(mut editor, platform.key_down, 0, '')
		send(mut editor, `g`, platform.mod_super, '')
		send(mut editor, platform.key_right, 0, '')
		assert editor.cursor_position_label() == '1:8 (3 characters)'
	}
}

fn check_project_search_pending_folds(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'collapse pending search')
		os.mkdir_all(project)!
		// More than one batch of 32 candidates, with two matches per file.
		for i in 0 .. 40 {
			os.write_file(os.join_path(project, 'file${i}.txt'), 'needle needle')!
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(os.join_path(project, 'file0.txt'))!
		find_project_text(mut editor, 'needle')
		toggle := platform.mod_super | platform.mod_shift
		send(mut editor, platform.key_f5, 0, '')
		editor.handle_event(&platform.Event{ kind: .none })!
		assert editor.project_match_paths().len > 0 && editor.project_match_paths().len < 80
		send(mut editor, platform.key_enter, toggle, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 80
		assert editor.folded_search_files().len == 40
		send(mut editor, platform.key_enter, toggle, '')
		send(mut editor, platform.key_f5, 0, '')
		// Collapse and expand before any results arrive.
		send(mut editor, platform.key_enter, toggle, '')
		send(mut editor, platform.key_enter, toggle, '')
		settle_project_search(mut editor)
		assert editor.folded_search_files().len == 0
		// An explicit expansion survives Collapse All's remaining batches.
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, platform.key_enter, toggle, '')
		editor.handle_event(&platform.Event{ kind: .none })!
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_right, 0, '')
		settle_project_search(mut editor)
		assert editor.folded_search_files().len == 39
		assert 'file0.txt' !in editor.folded_search_files()
	}
}

// check_project_search_tab follows Zed's project search on macOS: a tab
// titled with the query, files in path order, Enter giving the read-only
// results the keyboard, Escape returning it to the query, and the editor's
// shortcuts working from the tab.
fn check_project_search_tab(root &string) ! {
	// The accessors are macOS-only.
	$if macos {
		project := os.join_path(*root, 'project search tab')
		source := os.join_path(project, 'src')
		os.mkdir_all(source)!
		main_file := os.join_path(source, 'main.rs')
		readme := os.join_path(project, 'README.md')
		os.write_file(main_file, 'use std::env;\n\nfn main() {\n    let words = 1;\n}\n')!
		os.write_file(readme, '# Words\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(main_file.clone())!
		find_project_text(mut editor, 'words')
		editor.frame()!
		assert (editor.search_tab_title() or { '' }) == 'words'
		assert editor.project_match_paths() == ['README.md', 'src/main.rs']
		// The status bar shows the selected match as Zed's results editor selects it.
		assert editor.cursor_position_label() == '1:8 (5 characters)'
		send(mut editor, platform.key_left, 0, '')
		assert editor.folded_search_files().len == 0
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		for _ in 0 .. 2 { send(mut editor, platform.key_left, 0, '') }
		assert editor.folded_search_files() == ['README.md']
		assert editor.cursor_position_label() == '2:1 (8 characters)'
		for _ in 0 .. 2 { send(mut editor, platform.key_right, 0, '') }
		assert editor.folded_search_files().len == 0
		assert editor.cursor_position_label() == '1:8 (5 characters)'
		send(mut editor, 0, 0, 'x')
		assert (editor.search_tab_title() or { '' }) == 'words' && editor.project_match_paths().len == 2
		send(mut editor, platform.key_down, 0, '')
		assert editor.cursor_position_label() == '4:14 (5 characters)'
		send(mut editor, platform.key_down, 0, '')
		assert editor.cursor_position_label() == '1:8 (5 characters)'
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, 0, 0, '!')
		settle_project_search(mut editor)
		assert (editor.search_tab_title() or { '' }) == 'words!' && editor.project_match_paths().len == 0
		editor.frame()!
		send(mut editor, platform.key_backspace, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 2
		// Cmd+Shift+Enter folds every file under its header and unfolds them;
		// Zed's fold selects the selected match's whole file.
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		assert editor.folded_search_files() == ['README.md', 'src/main.rs']
		editor.frame()!
		assert editor.cursor_position_label() == '2:1 (8 characters)'
		// F5 keeps the selected file folded, drops obsolete folds and
		// leaves newly matching files expanded.
		original := os.read_file(main_file)!
		added := os.join_path(project, 'Added.md')
		os.write_file(main_file, 'no match')!
		os.write_file(added, 'words')!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		editor.frame()!
		assert editor.project_match_paths() == ['Added.md', 'README.md']
		assert editor.folded_search_files() == ['README.md']
		assert editor.cursor_position_label() == '2:1 (8 characters)'
		os.rm(added)!
		os.write_file(main_file, original)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.folded_search_files() == ['README.md']
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		assert editor.folded_search_files().len == 0
		assert editor.cursor_position_label() == '1:8 (5 characters)'
		// Cmd+Shift+F returns to the tab, and Cmd+W closes it.
		send(mut editor, `1`, platform.mod_super, '')
		assert editor.search_tab_title() == none
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		assert (editor.search_tab_title() or { '' }) == 'words' && editor.project_match_paths().len == 2
		send(mut editor, `w`, platform.mod_super, '')
		assert editor.search_tab_title() == none && editor.document().path == os.real_path(main_file)
		assert editor.prompt == .none
		println('editor integration: the macOS project search tab lists files in path order and keeps read-only results')
		check_project_search_pending_folds(root)!
		check_project_search_fold_navigation(root)!
		check_project_search_pages(root)!
		check_project_search_click(root)!
		check_project_search_context(root)!
		check_project_search_multiline_replacement(root)!
		check_project_literal_replacement(root)!
		check_project_search_sticky_header(root)!
		check_project_search_filters(root)!
		check_project_search_regex(root)!
	}
}

// check_project_search_filters follows Zed's filter row: Cmd+Shift+J shows
// it, Tab moves between the query, include and exclude fields, and the
// globs narrow the files searched.
fn check_project_search_filters(root &string) ! {
	$if macos {
		assert editorui.path_glob_matches('src/main.rs', 'src/**/*.rs')
		assert editorui.path_glob_matches('src/lib/util.rs', 'src/**/*.rs')
		// Retry the same suffix at several folder boundaries and filename offsets.
		assert editorui.path_glob_matches('src/a/b/test-one.rs', 'src/**/test-*.?s')
		assert !editorui.path_glob_matches('src/a/b/test-one.md', 'src/**/test-*.?s')
		assert !editorui.path_glob_matches('src/contest-one.rs', 'src/**/test-*.?s')
		assert editorui.path_glob_matches('src/lib/util.rs', 'vendor/*, src')
		assert !editorui.path_glob_matches('README.md', 'src/**/*.rs')
		// Like globset's, `*` crosses path separators.
		assert editorui.path_glob_matches('Cargo.lock', '*.lock') && editorui.path_glob_matches('src/Cargo.lock', '*.lock')
		project := os.join_path(*root, 'project search filters')
		os.mkdir_all(os.join_path(project, 'src'))!
		os.write_file(os.join_path(project, 'src', 'main.rs'), 'fn main() { needle(); }\n')!
		os.write_file(os.join_path(project, 'notes.md'), 'needle\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		assert editor.project_match_paths() == ['notes.md', 'src/main.rs']
		send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
		assert editor.project_search_filters_shown()
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, 0, 0, 'src')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['src/main.rs']
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, 0, 0, '*.rs')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		editor.frame()!
		added := os.join_path(project, 'src', 'new.md')
		os.write_file(added, 'needle\n')!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['src/new.md']
		os.rm(added)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		// Hiding the row searches without the filters again.
		send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		assert !editor.project_search_filters_shown() && editor.project_match_paths().len == 2
		editor.frame()!
	}
	println('editor integration: the project search filter row narrows the search with include and exclude globs')
}

fn check_project_search_refresh(root &string) ! {
	project := os.join_path(*root, 'refresh project search')
	os.mkdir_all(project)!
	before := os.join_path(project, 'before.txt')
	after := os.join_path(project, 'new', 'after.txt')
	os.write_file(before, 'needle')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	os.mkdir_all(os.dir(after))!
	os.rename(before, after)!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().path == os.real_path(after), editor.status
	assert editor.document().selected_text() == 'needle'
	// The search prompt pauses normal disk polling, even for an open tab.
	find_project_text(mut editor, 'needle')
	os.write_file(after, 'updated needle')!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().text() == 'updated needle' && editor.document().selected_text() == 'needle'
	send(mut editor, 0, 0, 'draft')
	find_project_text(mut editor, 'draft')
	os.write_file(after, 'external edit')!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().text() == 'updated draft' && editor.document().selected_text() == 'draft'
	assert editor.document().is_dirty() && editor.document().disk_status() == .changed
}

fn check_open_project_match_retry_selection(root &string) ! {
	for added in [false, true] {
		project := os.join_path(*root, 'open retry selection ${added}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'source.txt')
		os.write_file(path, 'cat original\ncat other\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		find_project_text(mut editor, 'cat')
		// Open the default result without moving the selection. The disk
		// edit moves its unique line behind a new first match.
		tail := if added { 'cat other\n' } else { '' }
		os.write_file(path, 'new cat\ncat original\n' + tail)!
		open_project_match(mut editor)
		assert editor.prompt == .project_search && editor.status.contains('match changed'), editor.status
		settle_project_search(mut editor)
		open_project_match(mut editor)
		assert editor.document().selected_text() == 'cat'
		assert editor.document().position(editor.document().anchor).row == 1
	}
}

fn check_open_project_match_disk_changes(root &string) ! {
	project := os.join_path(*root, 'open changed result')
	os.mkdir_all(project)!
	path := os.join_path(project, 'note.txt')
	os.write_file(path, 'needle')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	editor.open_path(path.clone())!
	find_project_text(mut editor, 'needle')
	os.write_file(path, 'needle with tail')!
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().text() == 'needle with tail'
	assert editor.document().selected_text() == 'needle'
	find_project_text(mut editor, 'needle')
	os.write_file(path, 'moved needle')!
	open_project_match(mut editor)
	assert editor.prompt == .project_search && editor.status.contains('match changed'), editor.status
	// Retry without F5 after the reloaded tab supplies the new range.
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().text() == 'moved needle' && editor.document().selected_text() == 'needle'
	send(mut editor, 0, 0, 'draft')
	find_project_text(mut editor, 'draft')
	os.write_file(path, 'external edit')!
	open_project_match(mut editor)
	assert editor.document().text() == 'moved draft' && editor.document().selected_text() == 'draft'
	assert editor.document().is_dirty() && editor.document().disk_status() == .changed
}

fn check_project_refresh_selection(root &string) ! {
	project := os.join_path(*root, 'refresh selected match')
	os.mkdir_all(project)!
	path := os.join_path(project, 'notes.txt')
	os.write_file(path, 'needle then needle')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, platform.key_down, 0, '')
	// A new file sorts ahead of both matches. Neither the old list index
	// nor the file alone identifies the second occurrence.
	os.write_file(os.join_path(project, 'added.txt'), 'needle')!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().path == os.real_path(path)
	assert editor.document().anchor == 'needle then '.len && editor.document().selected_text() == 'needle'
	// A choice made while scanning wins. Open tabs are searched before
	// the disk candidates, which span more than one batch here.
	os.rm(os.join_path(project, 'added.txt'))!
	for i in 0 .. 40 {
		os.write_file(os.join_path(project, 'empty${i}.txt'), '')!
	}
	find_project_text(mut editor, 'needle')
	send(mut editor, platform.key_f5, 0, '')
	editor.handle_event(&platform.Event{ kind: .none })!
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, platform.key_down, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.prompt == .none && editor.document().anchor == 'needle then '.len
}

fn check_project_refresh_rename(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'rename during refresh')
		os.mkdir_all(os.join_path(project, 'src'))!
		os.write_file(os.join_path(project, 'src', 'notes.txt'), 'needle then needle')!
		os.write_file(os.join_path(project, 'src', 'other.txt'), 'needle')!
		os.write_file(os.join_path(project, 'a.txt'), 'needle')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		assert editor.folded_search_files() == ['a.txt', 'src/notes.txt', 'src/other.txt']
		select_project_match_in(mut editor, 'src/notes.txt', 1)
		send(mut editor, platform.key_f5, 0, '')
		// Rename the parent before the first idle event repopulates results.
		assert editor.project_match_paths().len == 0
		send(mut editor, `1`, platform.mod_super, '')
		send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, platform.key_f2, 0, '')
		assert editor.prompt == .rename_project_entry
		send(mut editor, 0, 0, 'dst')
		send(mut editor, platform.key_enter, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['a.txt', 'dst/notes.txt', 'dst/notes.txt', 'dst/other.txt']
		assert editor.folded_search_files() == ['a.txt', 'dst/notes.txt', 'dst/other.txt']
		editor.focus_document()
		send(mut editor, `2`, platform.mod_super, '')
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(os.join_path(project, 'dst', 'notes.txt'))
		assert editor.document().anchor == 'needle then '.len
	}
}

fn check_project_refresh_rename_save(root &string, route string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'rename during pending save ' + route)
		folder := route != 'file'
		before := if folder { os.join_path(project, 'src') } else { project.clone() }
		after := if folder { os.join_path(project, 'moved') } else { project.clone() }
		os.mkdir_all(before)!
		first := os.join_path(before, 'first.txt')
		moved := os.join_path(after, if folder { 'first.txt' } else { 'moved.txt' })
		last := os.join_path(before, 'last.txt')
		os.write_file(first, 'cat')!
		os.write_file(last, 'cat')!
		mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		editor.focus_document()
		send(mut editor, 0, 0, 'draft ')
		assert editor.document().text() == 'draft cat', editor.document().text()
		find_project_text(mut editor, 'cat')
		select_project_match_in(mut editor, if folder { 'src/last.txt' } else { 'last.txt' }, 0)
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, `1`, cmd, '')
		send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, platform.key_f2, 0, '')
		assert editor.prompt == .rename_project_entry
		send(mut editor, 0, 0, 'moved')
		send(mut editor, platform.key_enter, 0, '')
		assert os.exists(moved) && !os.exists(first), editor.status
		// Replay the move before any idle event can repopulate the results.
		if folder {
			send(mut editor, `z`, cmd, '')
			assert os.exists(first) && !os.exists(moved), editor.status
			if route == 'redo folder' {
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert os.exists(moved) && !os.exists(first), editor.status
			}
		}
		current := if route == 'undo folder' { first.clone() } else { moved.clone() }
		obsolete := if route == 'undo folder' { moved.clone() } else { first.clone() }
		preview := if route == 'redo folder' { os.join_path(after, 'last.txt') } else { last.clone() }
		editor.focus_document()
		assert editor.document().path == os.real_path(current), editor.document().path
		assert editor.document().text() == 'draft cat', editor.document().text()
		send(mut editor, `2`, cmd, '')
		assert editor.project_match_paths().len == 0
		os.write_file(current.clone(), 'external')!
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains(current), editor.status
		assert os.read_file(current)! == 'external' && os.read_file(preview)! == 'cat'
		os.write_file(current.clone(), 'cat')!
		send(mut editor, `s`, cmd, '')
		assert editor.status == 'Saved 2 files.' && !os.exists(obsolete), editor.status
		assert os.read_file(current)! == 'draft cat' && os.read_file(preview)! == 'dog'
	}
}

fn check_project_refresh_moved_match(root &string) ! {
	project := os.join_path(*root, 'refresh moved match')
	os.mkdir_all(project)!
	path := os.join_path(project, 'notes.txt')
	first := 'needle first\n'
	line := 'needle then needle\n'
	os.write_file(path, first + line)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_down, 0, '')
	// Another occurrence now occupies the exact old byte offset.
	inserted := 'needle plus needle\n'
	os.write_file(path, first + inserted + line)!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().anchor == first.len + inserted.len + 'needle then '.len
	assert editor.document().selected_text() == 'needle'
	// Two copies of the original line make the context ambiguous.
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	for _ in 0 .. 4 { send(mut editor, platform.key_down, 0, '') }
	os.write_file(path, first + line + inserted + line)!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().anchor == first.len + line.len + 'needle plus '.len
	assert editor.document().selected_text() == 'needle'
}

fn check_project_refresh_existing_duplicates(root &string) ! {
	for mode in ['unchanged', 'changed', 'indent', 'spacing', 'collision', 'indent collision',
		'case split', 'case extra', 'case extra collision', 'spacing extra', 'spacing extra collision',
		'uppercase extra', 'uppercase extra collision', 'uppercase spacing extra'] {
		project := os.join_path(*root, 'refresh existing duplicates ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		first := 'needle first\n'
		line := 'needle repeated\n'
		os.write_file(path, first + line + line)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		send(mut editor, platform.key_down, 0, '')
		// A heading shifts every offset. If the selected line changed,
		// the remaining copy cannot identify the old selection by itself.
		indent := if mode in ['indent', 'indent collision'] { '\t  ' } else { '' }
		// Shift the first copy onto the selected second copy's old offset.
		heading := if mode.ends_with('collision') {
			'x'.repeat(line.len - indent.len - 1) + '\n'
		} else { 'π\n' }
		formatted := if mode == 'spacing' { 'needle \t repeated\n' } else { indent + line }
		last := if mode.starts_with('uppercase extra') {
			'NEEDLE REPEATED\n'
		} else if mode.starts_with('case ') || mode == 'uppercase spacing extra' {
			'NEEDLE  REPEATED\n'
		} else if mode.starts_with('spacing extra') {
			'needle  repeated\n'
		} else if mode == 'changed' { 'needle changed\n' } else { formatted.clone() }
		// An extra copy changes the group size but leaves the selected
		// match at the same file ordinal, even if its offset is occupied.
		extra := if mode.starts_with('case extra') {
			'Needle Repeated\n'
		} else if mode.contains('extra') { line.clone() } else { '' }
		os.write_file(path, heading + first + formatted + last + extra)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		expected := if mode == 'changed' { heading.len } else {
			heading.len + first.len + formatted.len + indent.len
		}
		assert editor.document().anchor == expected, project
	}
}

fn check_project_refresh_duplicate_order(root &string) ! {
	for mode in ['insert', 'remove', 'extra copy', 'indent', 'spacing', 'extra variant', 'exact',
		'case', 'case spacing', 'extra case'] {
		project := os.join_path(*root, 'refresh duplicate order ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		first := 'needle first\n'
		line := 'needle repeated\n'
		os.write_file(path, first + line + line)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		send(mut editor, platform.key_down, 0, '')
		// An unrelated match changes the file ordinal but leaves the
		// second copy identifiable. A third copy makes the order ambiguous.
		prefix := match mode {
			'remove' { 'π\n' }
			'extra case' { first + 'needle inserted\n' } // Preserve the old offset as a fallback.
			else { first + 'needle added\n' }
		}
		indent := if mode == 'indent' { '\t' } else { '' }
		copy := match mode {
			'spacing', 'extra variant' { 'needle  repeated\n' }
			'case', 'extra case' { 'NEEDLE REPEATED\n' }
			'case spacing' { 'NEEDLE  REPEATED\n' }
			else { indent + line }
		}
		extra := match mode {
			'extra copy', 'extra case' { line.clone() }
			'extra variant', 'exact' { 'needle\trepeated\n' }
			else { '' }
		}
		os.write_file(path, prefix + copy + copy + extra)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		expected := if mode in ['extra copy', 'extra variant', 'extra case'] {
			prefix.len
		} else { prefix.len + copy.len + indent.len }
		assert editor.document().anchor == expected, project
	}
}

fn check_project_refresh_case_copy_order(root &string) ! {
	for mode in ['removed', 'added', 'unchanged'] {
		project := os.join_path(*root, 'refresh case copy order ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		line := 'needle repeated\n'
		variant := 'needle\trepeated\n'
		before := if mode == 'added' { '' } else { variant.clone() }
		os.write_file(path, line + line + before)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		// The first copy now has the old file ordinal. Both copies keep
		// their spacing, regardless of changes to the tab-separated line.
		prefix := 'needle added\n'
		upper := 'NEEDLE REPEATED\n'
		after := if mode == 'removed' { '' } else { variant.clone() }
		os.write_file(path, prefix + upper + upper + after)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		assert editor.document().anchor == prefix.len + upper.len, project
		assert editor.document().selected_text() == 'NEEDLE'
	}
}

fn check_project_refresh_duplicate_variants(root &string) ! {
	for mode in ['before', 'after', 'removed', 'distinct', 'indent', 'merge', 'distinct removed',
		'case before', 'case distinct', 'case removed'] {
		project := os.join_path(*root, 'refresh duplicate variants ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		line := 'needle repeated\n'
		variant := 'needle\trepeated\n'
		before := match mode {
			'before', 'case before' { variant + line + line }
			'distinct', 'merge', 'distinct removed', 'case distinct' { variant + line + 'needle   repeated\n' }
			'indent' { line + '\t' + line + '    ' + line }
			else { line + line + variant }
		}
		os.write_file(path, before)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		// Select the last copy when the tab variant precedes two exact copies.
		selected := if mode.ends_with('before') { 2 } else { 1 }
		for _ in 0 .. selected { send(mut editor, platform.key_down, 0, '') }
		// Keep the original offset available when a case change loses a copy.
		prefix := if mode == 'case removed' { 'needle inserted\n' } else { 'needle added\n' }
		formatted := if mode.starts_with('case ') {
			'NEEDLE  REPEATED\n'
		} else if mode == 'merge' { line.clone() } else { 'needle  repeated\n' }
		count := if mode.ends_with('removed') { 2 } else { 3 }
		os.write_file(path, prefix + formatted.repeat(count))!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		// If a copy disappeared, fall back to the old offset or file ordinal.
		index := if count == 2 { 0 } else { selected }
		assert editor.document().anchor == prefix.len + index * formatted.len, project
	}
}

fn check_project_refresh_case_variants(root &string) ! {
	for mode in ['merge', 'spacing', 'removed', 'preserved'] {
		project := os.join_path(*root, 'refresh case variants ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		first := if mode == 'spacing' { 'STRASSE  then STRASSE\n' } else { 'STRASSE then STRASSE\n' }
		second := 'Straße then Straße\n'
		os.write_file(path, first + second)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'strasse')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		// Select the second word on the second line.
		for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
		prefix := 'strasse plus strasse\n'
		line := 'strasse then strasse\n'
		updated := match mode {
			'removed' { line.clone() }
			'preserved' { second + first }
			else { line + line }
		}
		os.write_file(path, prefix + updated)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		// An exact surviving line takes priority. Losing a copy keeps the old offset.
		expected := if mode in ['merge', 'spacing'] { line.len } else { 0 }
		assert editor.document().anchor == prefix.len + expected + 'strasse then '.len, project
		assert editor.document().selected_text() == if mode == 'preserved' { 'Straße' } else { 'strasse' }
	}
}

fn check_project_refresh_case_change(root &string) ! {
	for mode in ['expand', 'contract', 'format', 'duplicate before', 'duplicate after', 'exact'] {
		reverse := mode == 'contract'
		project := os.join_path(*root, 'refresh case ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		first := 'strasse first\n'
		before := if reverse { 'STRASSE' } else { 'Straße' }
		after := if reverse { 'Straße' } else { 'STRASSE' }
		variant := 'STRASSE   then STRASSE\n'
		extra := if mode == 'duplicate before' { variant.clone() } else { '' }
		os.write_file(path, first + before + ' then ' + before + '\n' + extra)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'strasse')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		send(mut editor, platform.key_down, 0, '')
		// Unicode case folding changes the second match's source column.
		inserted := 'strasse plus strasse\n'
		formatted := mode in ['format', 'duplicate before', 'duplicate after']
		prefix := if formatted { '\t' + after + '  then\t ' } else { after + ' then ' }
		tail := if mode in ['duplicate after', 'exact'] { variant.clone() } else { '' }
		os.write_file(path, first + inserted + prefix + after + '\n' + tail)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		if mode.starts_with('duplicate') {
			assert editor.document().anchor == first.len + 'strasse plus '.len, project
		} else {
			assert editor.document().anchor == first.len + inserted.len + prefix.len, project
			assert editor.document().selected_text() == after
		}
	}
}

fn check_project_refresh_case_ellipsis(root &string) ! {
	for mode in ['leading', 'trailing', 'clipped'] {
		project := os.join_path(*root, 'refresh ellipsis ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		first := 'needle first\n'
		prefix := if mode == 'leading' { '…' } else { '' }
		// The clipped previews hide different suffixes. Case folding alone
		// must not identify them as the same complete line.
		suffix := if mode == 'clipped' { 'π'.repeat(90) + 'A' } else if mode == 'trailing' {
			'…'
		} else { '' }
		os.write_file(path, first + prefix + 'needle' + suffix)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		inserted := prefix + 'needle other\n'
		os.write_file(path, first + inserted + prefix + 'NEEDLE' + suffix.replace('A', 'B'))!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		expected := if mode == 'clipped' { first.len } else { first.len + inserted.len + prefix.len }
		assert editor.document().anchor == expected, project
	}
}

fn check_project_refresh_clipped_case(root &string) ! {
	for mode in ['right', 'left', 'extra matches', 'format', 'format extra matches', 'duplicate before', 'duplicate after'] {
		left := mode == 'left'
		extra := mode.ends_with('extra matches')
		formatted := mode.starts_with('format') || mode.starts_with('duplicate')
		project := os.join_path(*root, 'refresh clipped case ${mode}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		prefix := if left { 'A' + 'π'.repeat(40) } else { '' }
		suffix := if left { '\n' } else { 'π'.repeat(90) + 'A\n' }
		before := if extra { 'ß s then s' } else { 'Straße then Straße' }
		after := if formatted {
			if extra { '\tSS  S then\t' } else { '\tSTRASSE  then\t' }
		} else if extra { 'SS S then ' } else { 'STRASSE then ' }
		word := if extra { 'S' } else { 'STRASSE' }
		line := prefix + before + suffix
		variant := 'strasse   then strasse' + suffix
		os.write_file(path, if mode == 'duplicate before' { line + variant } else { line.clone() })!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, word.to_lower())
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		// The old preview survives on a different line. Only the hidden
		// label distinguishes the lines after Unicode case folding.
		other := line.replace('A', 'B')
		tail := if mode == 'duplicate after' { variant.clone() } else { '' }
		os.write_file(path, other + prefix + after + word + suffix + tail)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		if mode.starts_with('duplicate') {
			// Formatting alone cannot disambiguate these lines. Keep the old preview.
			assert editor.document().anchor == 'Straße then '.len, project
			continue
		}
		assert editor.document().anchor == other.len + prefix.len + after.len, project
		assert editor.document().selected_text() == word
	}
}

fn check_project_refresh_clipped_lines(root &string, reindent bool) ! {
	for left in [false, true] {
		project := os.join_path(*root, 'clipped search lines ${left} ${reindent}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		// The match columns and visible excerpts are identical. Only
		// the text outside the preview distinguishes these lines.
		common := if left { 'π'.repeat(40) + 'needle' } else { 'needle' + 'π'.repeat(90) }
		first := if left { 'A' + common + '\n' } else { common + 'A\n' }
		second := first.replace('A', 'B')
		os.write_file(path, first + second)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		// With reindentation, the wrong line is the only preview
		// that still matches at the original column.
		indent := if reindent { '    ' } else { '' }
		os.write_file(path, indent + second + first)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		assert editor.document().selected_text() == 'needle'
		assert editor.document().position(editor.document().anchor).row == 0
	}
}

fn check_project_refresh_repeated_multiline_case(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'refresh repeated multiline case')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		line := 'needle\nπ Straße\n'
		os.write_file(path, line + line)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		send(mut editor, platform.key_enter, platform.mod_control, '')
		send(mut editor, 0, 0, 'π')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 2
		editor.select_project_match(1)
		// The inserted result shares the first line with the two copies.
		prefix := 'needle\nπ added\n'
		moved := 'NEEDLE\nΠ   STRASSE\n'
		os.write_file(path, prefix + moved + moved)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		assert editor.document().anchor == prefix.len + moved.len, project
		assert editor.document().selected_text() == 'NEEDLE\nΠ'
	}
}

fn check_project_refresh_multiline_match(root &string, reindent bool) ! {
	$if macos {
		for mode in ['literal', 'regex', 'continuation', 'spacing', 'literal case', 'spacing case'] {
			regex := !mode.starts_with('literal')
			spacing := mode.starts_with('spacing')
			project := os.join_path(*root, 'multiline refresh ${mode} ${reindent}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			// Results start at the same column on identical lines.
			// Only the middle of the regex or the final line's suffix differs.
			first := if spacing {
				'needle\nA word\nπ\n'
			} else if regex { 'needle\nA\nπ\n' } else { 'needle\nπ A\n' }
			second := first.replace('A', 'B')
			prefix := if mode == 'continuation' || spacing { first.replace('A', 'C') } else { '' }
			os.write_file(path, prefix + first + second)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			if regex {
				find_project_text(mut editor, if spacing {
					r'needle\n *[ABC] +word\n *π'
				} else if mode == 'continuation' {
					r'needle\n *[ABC]\n *π'
				} else { r'needle\n[AB]\nπ' })
				send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
			} else {
				find_project_text(mut editor, 'needle')
				send(mut editor, platform.key_enter, platform.mod_control, '')
				send(mut editor, 0, 0, 'π')
			}
			settle_project_search(mut editor)
			count := if prefix.len > 0 { 3 } else { 2 }
			assert editor.project_match_paths().len == count
			editor.select_project_match(count - 1)
			indent := if reindent { '\t' } else { '' }
			moved := if mode == 'literal case' {
				'NEEDLE\nΠ b\n'
			} else if mode == 'spacing case' {
				'NEEDLE\n  b   WORD\n    π\n'
			} else if spacing {
				'needle\n  B   word\n    π\n'
			} else if mode == 'continuation' { 'needle\n  B\n    π\n' } else { second.clone() }
			os.write_file(path, prefix + indent + moved + first)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().anchor == prefix.len + indent.len, editor.status
			assert editor.document().selected_text() == if regex { moved.trim_right('\n') } else { moved.all_before(' ') }
		}
	}
}

fn check_project_refresh_trailing_whitespace(root &string) ! {
	$if macos {
		for mode in ['short', 'clipped', 'multiline', 'clip', 'unclip'] {
			project := os.join_path(*root, 'refresh trailing whitespace ${mode}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			line := match mode {
				'clipped' { 'needle' + 'π'.repeat(90) }
				// With the two-byte label, only trailing whitespace extends
				// past the preview's 160-byte limit.
				'clip', 'unclip' { 'needle' + 'π'.repeat(76) }
				'multiline' { 'needle\nπ' }
				else { 'needle' }
			}
			first := line + ' A\n'
			selected := line + ' B'
			last := line + ' C\n'
			before := if mode == 'clip' { '\n' } else { ' \t\n' }
			after := if mode == 'clip' { ' \t\n' } else { '\n' }
			os.write_file(path, first + selected + before + last)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			if mode == 'multiline' {
				send(mut editor, platform.key_enter, platform.mod_control, '')
				send(mut editor, 0, 0, 'π')
				settle_project_search(mut editor)
			}
			assert editor.project_match_paths().len == 3
			editor.select_project_match(1)
			os.write_file(path, first + last + selected + after)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().anchor == first.len + last.len, mode
		}
	}
}

fn check_project_refresh_whitespace_twins(root &string) ! {
	$if macos {
		// Each pair swaps two results with identical trimmed previews.
		for scenario in ['trim', 'reindent', 'tabs'] {
			project := os.join_path(*root, 'refresh whitespace twins ${scenario}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			first := 'needle first\n'
			before := match scenario {
				'trim' { '  needle \nneedle \n' }
				'reindent' { 'needle  \nneedle\n' }
				else { '\tneedle\n needle\n' }
			}
			after := match scenario {
				'trim' { 'needle\n  needle\n' }
				'reindent' { '\tneedle\n\tneedle  \n' }
				else { ' needle\n\tneedle\n' }
			}
			os.write_file(path, first + before)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			editor.select_project_match(1)
			os.write_file(path, first + after)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().selected_text() == 'needle'
			assert editor.document().position(editor.document().anchor).row == 2, project
		}
	}
}

fn check_capped_refresh_excerpt(root &string) ! {
	$if macos {
		for route in ['partial', 'complete', 'rename', 'undo', 'rescan', 'reindent'] {
			partial := route in ['partial', 'rename', 'undo']
			capped_rescan := route in ['rescan', 'reindent']
			project := os.join_path(*root, 'capped excerpt ${route}')
			os.mkdir_all(project.clone())!
			mut path := os.join_path(project, 'a.txt')
			// In a partial file the duplicate is beyond even the extra probe.
			// A cap reached in another file leaves this excerpt unique.
			prefix := 'needle first\n'
			os.write_file(path, if partial {
				prefix + 'needle original\n' + 'needle filler\n'.repeat(100) + 'needle original\n'
			} else {
				prefix + 'needle original\n'
			})!
			os.write_file(os.join_path(project, 'b.txt'), 'needle\n'.repeat(101))!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			assert editor.project_match_paths().len == 100
			select_project_match_in(mut editor, 'a.txt', 1)
			if route in ['rename', 'undo'] {
				// Refresh before an idle event can retry the partially scanned file.
				send(mut editor, `1`, platform.mod_super, '')
				send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
				send(mut editor, platform.key_home, 0, '')
				send(mut editor, platform.key_f2, 0, '')
				assert editor.prompt == .rename_project_entry
				send(mut editor, 0, 0, 'aa')
				send(mut editor, platform.key_enter, 0, '')
				assert editor.project_match_paths()[1] == 'aa.txt'
				if route == 'undo' {
					send(mut editor, `z`, platform.mod_super, '')
					assert editor.project_match_paths()[1] == 'a.txt'
				} else {
					path = os.join_path(project, 'aa.txt')
				}
				editor.focus_document()
				send(mut editor, `2`, platform.mod_super, '')
			}
			changed := 'needle changed\n'
			// On a newly capped scan the only visible copy can be misleading.
			indent := if route == 'reindent' { '    ' } else { '' }
			tail := if capped_rescan { 'needle filler\n'.repeat(100) + 'needle original\n' } else { '' }
			os.write_file(path, prefix + changed + indent + 'needle original\n' + tail)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().path == os.real_path(path)
			expected := if partial || capped_rescan { prefix.len } else { prefix.len + changed.len }
			assert editor.document().anchor == expected, route
		}
	}
}

fn check_capped_refresh_offset_collision(root &string) ! {
	$if macos {
		for capped in [false, true] {
			project := os.join_path(*root, 'capped offset collision ${capped}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			first := 'needle first\n'
			tail := 'needle filler\n'.repeat(100)
			compact := 'π needle selected\n'
			// Compacting the gap moves the next line's match onto the old
			// byte offset without changing the order of any occurrences.
			wide := 'π' + ' '.repeat(compact.len - 'π'.len) + 'needle selected\n'
			os.write_file(path, first + wide + tail)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			assert editor.project_match_paths().len == 100
			editor.select_project_match(1)
			os.write_file(path, first + compact + if capped { tail } else { 'needle filler\n' })!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == if capped { 100 } else { 3 }
			open_project_match(mut editor)
			assert editor.document().anchor == first.len + 'π '.len
		}
	}
}

fn check_capped_refresh_spacing(root &string) ! {
	$if macos {
		for mode in ['both', 'before', 'after', 'inserted'] {
			project := os.join_path(*root, 'capped spacing ${mode}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			first := 'needle first\n'
			tail := 'needle filler\n'.repeat(100)
			before := if mode in ['before', 'both'] { tail.clone() } else { '' }
			after := if mode == 'before' { '' } else { tail }
			os.write_file(path, first + 'π needle selected\n' + before)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			assert editor.project_match_paths().len == if before.len > 0 { 100 } else { 2 }
			editor.select_project_match(1)
			// A capped rescan can hide duplicates. A different occurrence
			// must not displace the result at the original offset.
			inserted := if mode == 'inserted' { 'π needle other\n' } else { '' }
			os.write_file(path, first + inserted + 'π\t  needle selected\n' + after)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == if after.len > 0 { 100 } else { 2 }
			open_project_match(mut editor)
			prefix := if mode == 'inserted' { 'π ' } else { 'π\t  ' }
			assert editor.document().anchor == first.len + prefix.len, mode
		}
	}
}

fn check_project_refresh_clipped_spacing(root &string) ! {
	$if macos {
		for left in [false, true] {
			project := os.join_path(*root, 'refresh clipped spacing ${left}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			prefix := if left { 'A' + 'π'.repeat(40) } else { 'π' }
			suffix := if left { '\n' } else { 'π'.repeat(90) + 'A\n' }
			line := prefix + ' needle then needle' + suffix
			os.write_file(path, line)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'needle')
			editor.select_project_match(1)
			// Only the label outside the preview distinguishes the new line
			// at the original offset from the selected line before formatting.
			other := line.replace('A', 'B')
			moved := prefix + '\t  needle  then   '
			os.write_file(path, other + moved + 'needle' + suffix)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().anchor == other.len + moved.len, project
		}
	}
}

fn check_project_refresh_spacing(root &string) ! {
	$if macos {
		for mode in ['unique', 'duplicate before', 'duplicate after'] {
			project := os.join_path(*root, 'refresh spacing ${mode}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			first := 'needle first\n'
			line := 'π needle then needle\n'
			extra := 'π  needle then needle\n'
			before := if mode == 'duplicate before' { extra } else { '' }
			after := if mode == 'duplicate after' { extra } else { '' }
			os.write_file(path, first + line + before)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, ' *needle')
			send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
			settle_project_search(mut editor)
			editor.select_project_match(2)
			// The second occurrence in the unrelated line takes the old offset.
			other := 'π needle plus needle\n'
			os.write_file(path, first + other + 'π\t   needle then   needle\n' + after)!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			expected := if mode != 'unique' { first.len + 'π needle plus'.len } else {
				first.len + other.len + 'π\t   needle then'.len
			}
			assert editor.document().anchor == expected, project
		}
	}
}

fn check_project_refresh_regex_indent(root &string) ! {
	$if macos {
		for mode in ['indent', 'outdent', 'indent case', 'outdent case'] {
			deepen := mode.starts_with('indent')
			word := if mode.ends_with('case') { 'NEEDLE' } else { 'needle' }
			project := os.join_path(*root, 'refresh regex indent ${mode}')
			os.mkdir_all(project)!
			path := os.join_path(project, 'notes.txt')
			before := if deepen { '' } else { '    ' }
			after := if deepen { '    ' } else { '' }
			first := 'needle first\n'
			line := 'needle then needle\n'
			os.write_file(path, first + before + line)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, ' *needle')
			send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 3
			editor.select_project_match(1)
			os.write_file(path, first + before + 'needle other\n' + after + word + ' then needle\n')!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			open_project_match(mut editor)
			assert editor.document().position(editor.document().anchor).row == 2, project
			assert editor.document().selected_text() == after + word
		}
	}
}

fn check_project_refresh_leading_space(root &string) ! {
	for deepen in [false, true] {
		project := os.join_path(*root, 'refresh leading space ${deepen}')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		before := if deepen { ' ' } else { '\t  ' }
		after := if deepen { '\t  ' } else { ' ' }
		old_eol := if deepen { '\r\n' } else { '\n' }
		new_eol := if deepen { '\n' } else { '\r\n' }
		os.write_file(path, 'π needle first' + old_eol + before + 'needle selected')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, ' needle')
		$if macos { send(mut editor, platform.key_enter, 0, '') }
		send(mut editor, platform.key_down, 0, '')
		// A different match now occupies the selected match's old offset.
		os.write_file(path, 'π needle first' + new_eol + before + 'needle other' + new_eol
			+ after + 'needle selected')!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		open_project_match(mut editor)
		assert editor.document().selected_text() == ' needle'
		assert editor.document().position(editor.document().anchor).row == 2
	}
}

fn check_project_refresh_indentation(root &string, capped bool, width int) ! {
	project := os.join_path(*root, 'refresh indentation ${capped} ${width}')
	os.mkdir_all(project)!
	path := os.join_path(project, 'notes.txt')
	tail := if capped { 'needle filler\n'.repeat(100) } else { '' }
	first := 'needle first\n'
	prefix := 'π'.repeat(width) + ' needle '
	line := prefix + 'then needle\n'
	os.write_file(path, first + '\t' + line + tail)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
	editor.open_path(project.clone())!
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_down, 0, '')
	os.write_file(path, first + '    ' + line + tail)!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().anchor == first.len + '    '.len + prefix.len + 'then '.len
	assert editor.document().selected_text() == 'needle'
	// Two differently indented copies are ambiguous. Keep the old offset.
	find_project_text(mut editor, 'needle')
	$if macos {
		send(mut editor, platform.key_enter, 0, '')
	}
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_down, 0, '')
	os.write_file(path, first + '    ' + prefix + 'plus needle\n' + line + '\t' + line + tail)!
	send(mut editor, platform.key_f5, 0, '')
	settle_project_search(mut editor)
	open_project_match(mut editor)
	assert editor.document().anchor == first.len + '    '.len + prefix.len + 'plus '.len
	assert editor.document().selected_text() == 'needle'
}

fn check_project_multiline_query(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'literal multiline project query')
		os.mkdir_all(project)!
		path := os.join_path(project, 'notes.txt')
		os.write_file(path, 'a.b\r\nπ\r\naxb\r\nπ\r\na.b\r\nπ')!
		services := platform.HostServices{
			set_title: fn (_ string) {}
			set_clipboard: fn (_ string) bool { return true }
			clipboard_text: fn () ?string { return 'a.b\r\nπ\r\naxb\r\nπ\r\na.b'.to_owned() }
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.hosted(760, 610, services)!, 760, 610)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		send(mut editor, platform.key_home, platform.mod_control, '')
		send(mut editor, platform.key_down, platform.mod_shift, '')
		send(mut editor, platform.key_end, platform.mod_shift, '')
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		editor.frame()!
		query, message := editor.search_tab_query()
		assert query == 'a.b\nπ' && message == '' && !editor.search_tab_options().regex
		assert editor.search_query_row_count() == 2 && editor.project_match_paths().len == 2
		send(mut editor, 0, 0, 'a.b')
		send(mut editor, platform.key_enter, platform.mod_control, '')
		send(mut editor, 0, 0, 'π')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, 0, 0, 'z')
		edited, _ := editor.search_tab_query()
		assert edited == 'az.b\nπ'
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, `v`, platform.mod_super, '')
		reply := editor.window.poll(0)!
		assert reply.kind == .clipboard
		editor.handle_event(&reply)!
		settle_project_search(mut editor)
		editor.frame()!
		assert editor.search_query_row_count() == 4 && editor.project_match_paths().len == 1
		open_project_match(mut editor)
		assert editor.document().selected_text() == 'a.b\nπ\naxb\nπ\na.b'
		send(mut editor, `f`, platform.mod_super, '')
		send(mut editor, 0, 0, 'axb\nπ')
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		editor.frame()!
		transferred, _ := editor.search_tab_query()
		assert transferred == 'axb\nπ' && editor.project_match_paths().len == 1
		assert editor.search_query_row_count() == 2
		// Click beyond the end of the second row, before the option buttons.
		button_x, center := editor.search_tab_match_case_point()
		x := button_x - 42
		y := center + 16
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		send(mut editor, 0, 0, '!')
		clicked, _ := editor.search_tab_query()
		assert clicked == 'axb\nπ!'
		// Extend backwards from the second line to the end of the first.
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, modifiers: platform.mod_shift, x: x, y: center - 5 })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, modifiers: platform.mod_shift, x: x, y: center - 5 })!
		editor.frame()!
		send(mut editor, 0, 0, '?')
		shortened, _ := editor.search_tab_query()
		assert shortened == 'axb?'
		// Dragging back across the query must leave the results alone.
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: center })!
		editor.handle_event(&platform.Event{ kind: .mouse_move, x: 42, y: center })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 42, y: center })!
		send(mut editor, 0, 0, 'π')
		dragged, _ := editor.search_tab_query()
		assert dragged == 'π'
		send(mut editor, 0, 0, '\nsecond')
		editor.frame()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 3, x: x, y: center - 5 })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: center - 5 })!
		send(mut editor, platform.key_delete, 0, '')
		remaining, _ := editor.search_tab_query()
		assert remaining == 'second'
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, platform.key_backspace, platform.mod_super, '')
		send(mut editor, 0, 0, 'a.b\nπ extra')
		send(mut editor, platform.key_backspace, platform.mod_alt, '')
		send(mut editor, platform.key_backspace, 0, '')
		settle_project_search(mut editor)
		trimmed, _ := editor.search_tab_query()
		assert trimmed == 'a.b\nπ' && editor.project_match_paths().len == 2
		// Field boundaries keep focus in the query even with results available.
		send(mut editor, platform.key_down, platform.mod_super, '')
		send(mut editor, platform.key_up, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'a.b\nxyz')
		send(mut editor, platform.key_up, platform.mod_shift, '')
		editor.frame()!
		send(mut editor, 0, 0, '\nπ')
		settle_project_search(mut editor)
		updated, _ := editor.search_tab_query()
		assert updated == 'a.b\nπ' && editor.project_match_paths().len == 2
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'abc\nextra def')
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, platform.key_delete, platform.mod_alt, '')
		send(mut editor, platform.key_delete, 0, '')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_down, platform.mod_shift, '')
		send(mut editor, 0, 0, 'π')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(path)! == 'πdef\r\naxb\r\nπ\r\nπdef'
	}
}

fn check_resumed_match(query string, replacement string, suffix string, expected bool, options editorapp.SearchOptions) ! {
	path := 'note.txt'
	document := editorapp.new_document(replacement + suffix)!
	resume_at := replacement.len
	mut results := [editorapp.ProjectTextMatch{
		path: path.clone()
		range: editorapp.SelectionRange{ start: 0, end: resume_at }
		replacement: replacement
	}]
	document.search_project_buffer(&path, &query, 2, mut results, options)
	if !expected {
		assert results.len == 1, query
		return
	}
	assert results.len == 2, query
	resumed := results[1].clone()
	assert resumed.range == editorapp.SelectionRange{ start: resume_at, end: document.len() }
	assert document.project_match_is_current(&resumed, &query, options)
}

fn check_project_search_resume_boundary() ! {
	// Replacing the first aa in aaaa with a leaves the next match at byte 1.
	check_resumed_match('aa', 'a', 'aa', true)!
	check_resumed_match('(a)a', 'a', 'aa', true, regex: true)!
	check_resumed_match('aa$', 'a', 'aa', true, regex: true)!
	// The Kelvin sign folds to a single ASCII byte.
	check_resumed_match('KK', 'K', 'kk', true, ignore_case: true)!
	// The preceding replacement remains part of the line and word.
	check_resumed_match('^aa', 'a', 'aa', false, regex: true)!
	check_resumed_match('aa', 'a', 'aa', false, whole_word: true)!
	check_resumed_match('aa', 'a', 'aa', false, regex: true, whole_word: true)!
}

fn check_project_search_newlines(root &string) ! {
	project := os.join_path(*root, 'newline regex')
	os.mkdir_all(project)!
	path := os.join_path(project, 'notes.txt')
	os.write_file(path, 'π\r\nCat\r\ndog\r\ncat\\ndog\r\ncat\r\ndog')!
	query := r'(cat)\n(dog)'
	options := editorapp.SearchOptions{ regex: true, ignore_case: true }
	relative := 'notes.txt'
	mut results := []editorapp.ProjectTextMatch{}
	// Resume after the first multiline match, keeping original line numbers.
	editorapp.search_project_file(&path, &relative, &query, 1, mut results, options)
	assert results.len == 1
	editorapp.search_project_file(&path, &relative, &query, 10, mut results, options)
	assert results.len == 2
	assert results[0].location.line == 2 && results[0].line_breaks == 1
	assert results[1].location.line == 5 && results[1].line_breaks == 1
	mut document := editorapp.open_document(path.clone())!
	for result in results {
		assert document.project_match_is_current(&result, &query, options)
	}
	literal := r'cat\\ndog'
	assert document.matches(&literal, options).len == 1
	newline := r'\n'
	mut breaks := []editorapp.ProjectTextMatch{}
	editorapp.search_project_file(&path, &relative, &newline, 1, mut breaks, editorapp.SearchOptions{ regex: true })
	assert breaks.len == 1 && breaks[0].location.line == 1 && breaks[0].location.column == 2
	first_break := breaks[0].clone()
	assert document.project_match_is_current(&first_break, &newline, options)
	replacement := r'$2 $1'
	assert document.replace_all(&query, &replacement, options)! == 2
	assert document.text() == 'π\ndog Cat\ncat\\ndog\ndog cat'
	$if macos {
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 610)!, 760, 610)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, query.clone())
		send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
		settle_project_search(mut editor)
		editor.frame()!
		assert editor.project_match_paths().len == 2
		assert editor.cursor_position_label() == '3:4 (2 lines, 7 characters)'
		open_project_match(mut editor)
		assert editor.document().selected_text() == 'Cat\ndog'
	}
}

fn check_project_text_search(root &string) ! {
	check_project_search_resume_boundary()!
	check_project_search_newlines(root)!
	check_project_multiline_query(root)!
	check_capped_refresh_offset_collision(root)!
	check_capped_refresh_spacing(root)!
	check_project_refresh_clipped_spacing(root)!
	check_project_refresh_spacing(root)!
	check_project_refresh_regex_indent(root)!
	check_project_refresh_leading_space(root)!
	// Exercise an unclipped line, a cut inside the indentation, and
	// a preview with the entire indentation outside its visible text.
	for width in [1, 25, 48] {
		check_project_refresh_indentation(root, false, width)!
		check_project_refresh_indentation(root, true, width)!
	}
	check_project_refresh_moved_match(root)!
	check_project_refresh_existing_duplicates(root)!
	check_project_refresh_duplicate_order(root)!
	check_project_refresh_repeated_multiline_case(root)!
	check_project_refresh_case_copy_order(root)!
	check_project_refresh_duplicate_variants(root)!
	check_project_refresh_case_variants(root)!
	check_project_refresh_case_change(root)!
	check_project_refresh_case_ellipsis(root)!
	check_project_refresh_clipped_case(root)!
	for reindent in [false, true] {
		check_project_refresh_clipped_lines(root, reindent)!
		check_project_refresh_multiline_match(root, reindent)!
	}
	check_project_refresh_trailing_whitespace(root)!
	check_project_refresh_whitespace_twins(root)!
	check_capped_refresh_excerpt(root)!
	check_project_refresh_selection(root)!
	check_project_refresh_rename(root)!
	for route in ['file', 'undo folder', 'redo folder'] {
		check_project_refresh_rename_save(root, route)!
	}
	check_open_project_match_disk_changes(root)!
	check_open_project_match_retry_selection(root)!
	check_project_search_refresh(root)!
	check_project_stale_link(root)!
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
	select_project_match_in(mut editor, 'open.txt', 0)
	open_project_match(mut editor)
	assert editor.document().text() == 'unsaved café'
	assert editor.document().selected_text() == 'café'
	assert editor.document().is_dirty()

	find_project_text(mut editor, 'café'.to_owned())
	$if macos {
		select_project_match_in(mut editor, 'draft.txt', 0)
	} $else {
		send(mut editor, platform.key_down, 0, ''.to_owned())
	}
	open_project_match(mut editor)
	assert editor.document().path == draft
	assert editor.document().selected_text() == 'café'

	find_project_text(mut editor, 'café'.to_owned())
	$if macos {
		select_project_match_in(mut editor, 'src/text.txt', 1)
	} $else {
		send(mut editor, platform.key_page_down, 0, ''.to_owned())
		send(mut editor, platform.key_page_down, 0, ''.to_owned())
	}
	open_project_match(mut editor)
	assert editor.prompt == .none, editor.status
	assert editor.document().path == os.real_path(disk)
	assert editor.document().line_ending_label() == 'CRLF'
	assert editor.document().selected_text() == 'café'
	assert editor.document().position(editor.document().anchor) == editorapp.Position{ row: 1, column: 7 }

	find_project_text(mut editor, 'unique stale phrase'.to_owned())
	os.write_file(stale, 'changed on disk')!
	open_project_match(mut editor)
	assert editor.prompt == .project_search
	assert editor.status.contains('match changed')
	$if macos {
		// The search tab stays open; Go Back returns to the file.
		send(mut editor, `-`, platform.mod_control, ''.to_owned())
	} $else {
		assert editor.document().path == os.real_path(disk)
		send(mut editor, platform.key_escape, 0, ''.to_owned())
	}
	assert editor.document().path == os.real_path(disk)
	assert editor.document().selected_text() == 'café'
	assert os.read_file(open_file)! == 'old café'
	assert !os.exists(draft)
	println('editor integration: project text search, unsaved buffers, Unicode positions, and stale matches passed')
}

// check_project_search_regex follows Zed's project search with a regex:
// Cmd+Shift+F seeds the word at the caret, a bracket wraps the selected
// query, and a query that doesn't parse shows its error and keeps the last
// results.
fn check_project_search_regex(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project search regex')
		os.mkdir_all(project)!
		source := os.join_path(project, 'main.rs')
		os.write_file(source, 'fn main() { let a1 = 1; let b22 = 2; }\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, platform.key_right, 0, '')
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		mut query, mut query_error := editor.search_tab_query()
		assert query == 'main' && query_error == '' && editor.project_match_paths().len == 1
		send(mut editor, `x`, platform.mod_super | platform.mod_alt, '')
		send(mut editor, 0, 0, '(')
		send(mut editor, 0, 0, '[a-z]\\d+')
		settle_project_search(mut editor)
		query, query_error = editor.search_tab_query()
		assert query == '([a-z]\\d+)' && query_error == ''
		assert editor.project_match_paths().len == 2 && (editor.search_tab_title() or { '' }) == query
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, 0, 0, '(')
		settle_project_search(mut editor)
		query, query_error = editor.search_tab_query()
		assert query_error == 'Parsing error at position 11: Opening parenthesis without closing parenthesis', query_error
		// The last search's results and title stay.
		assert editor.project_match_paths().len == 2 && (editor.search_tab_title() or { '' }) == '([a-z]\\d+)'
		// Neither replacement command may edit the previous query's matches.
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, '<\$1>')
		editor.frame()!
		send(mut editor, platform.key_enter, 0, '')
		assert !editor.search_tab_unsaved()
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert !editor.search_tab_unsaved() && editor.project_match_paths().len == 2
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, platform.key_backspace, 0, '')
		settle_project_search(mut editor)
		_, query_error = editor.search_tab_query()
		assert query_error == ''
		// After correction, Replace All expands the retained replacement.
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert editor.project_match_paths() == ['main.rs', 'main.rs']
		editor.frame()!
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(source)! == 'fn main() { let <a1> = 1; let <b22> = 2; }\n'
	}
	println('editor integration: project search seeds the word at the caret and reports regex errors, keeping the last results')
	check_project_search_landing(root)!
}

// check_project_search_landing clicks the landing page's buttons, which run
// Toggle Filters and toggle the search options as Zed's do.
fn check_project_search_landing(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project search landing')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'notes.txt'), 'Needle needle\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		editor.frame()!
		click := fn (mut editor editorui.Editor, index int) ! {
			x, y := editor.search_landing_button_point(index)!
			editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
			editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		}
		assert editor.search_tab_options().ignore_case && !editor.search_tab_options().regex
		click(mut editor, 2)!
		assert editor.search_tab_options().regex
		click(mut editor, 3)!
		assert !editor.search_tab_options().ignore_case
		click(mut editor, 4)!
		assert editor.search_tab_options().whole_word
		click(mut editor, 0)!
		assert editor.project_search_filters_shown()
		editor.frame()!
	}
	println('editor integration: the project search landing page buttons toggle the filters and the search options')
	check_project_search_replace(root)!
}

// Deleting adjacent matches leaves distinct results at the same offset.
fn check_adjacent_project_replacements(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'adjacent project replacements')
		os.mkdir_all(project)!
		path := os.join_path(project, 'words.txt')
		os.write_file(path, 'catcat! cat\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 3
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, platform.key_enter, cmd, '')
		for word in ['dog', '茶', 'fox'] {
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, word.clone())
			send(mut editor, platform.key_enter, 0, '')
		}
		send(mut editor, `s`, cmd, '')
		saved := os.read_file(path)!
		assert saved == 'dog茶! fox\n'
		// Replace All can also refill both empty results in one transaction.
		send(mut editor, `a`, cmd, '')
		send(mut editor, platform.key_backspace, 0, '')
		send(mut editor, platform.key_enter, cmd, '')
		send(mut editor, 0, 0, 'x')
		send(mut editor, platform.key_enter, cmd, '')
		for word in ['first', 'second'] {
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, word.clone())
			send(mut editor, platform.key_enter, 0, '')
		}
		send(mut editor, `s`, cmd, '')
		refilled := os.read_file(path)!
		assert refilled == 'firstsecond! x\n'
	}
}

// Check all files before replacing any of them, including when an edit
// in a file tab invalidates a result in the background search tab.
fn check_stale_project_replacements(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'stale project replacements')
		os.mkdir_all(project)!
		first := os.join_path(project, 'a.txt')
		last := os.join_path(project, 'b.txt')
		os.write_file(first, 'cat')!
		os.write_file(last, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(last.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['a.txt', 'b.txt']
		cmd := platform.mod_super
		send(mut editor, `2`, cmd, '')
		send(mut editor, platform.key_home, cmd, '')
		send(mut editor, 0, 0, 'new ')
		assert editor.document().text() == 'new cat'
		send(mut editor, `9`, cmd, '')
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		status := editor.status.clone()
		send(mut editor, `2`, cmd, '')
		assert editor.document().text() == 'new cat'
		assert status.contains('match changed'), status
		// Restoring the original text makes the match usable again.
		send(mut editor, `z`, cmd, '')
		send(mut editor, `9`, cmd, '')
		select_project_match_in(mut editor, 'b.txt', 0)
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `2`, cmd, '')
		assert editor.document().text() == 'dog'
		// Undo in the file tab invalidates the replacement shown in search.
		send(mut editor, `z`, cmd, '')
		send(mut editor, `9`, cmd, '')
		send(mut editor, platform.key_enter, cmd, '')
		assert editor.status.contains('match changed')
		editor.open_path(first.clone())!
		assert editor.document().text() == 'cat' && !editor.document().is_dirty()
	}
}

fn check_project_replace_next_retry_selection(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for tab in [false, true] {
			project := os.join_path(*root, 'replace next retry selection ${tab}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			os.write_file(source, 'cat original\n')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if tab { editor.open_path(source.clone())! }
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			// No arrow key or click chose the original first result. A new
			// occurrence now occupies its exact range.
			os.write_file(source, 'cat added\ncat original\n')!
			send(mut editor, platform.key_enter, 0, '')
			assert !editor.search_tab_unsaved()
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 2
			send(mut editor, platform.key_enter, 0, '')
			assert editor.search_tab_unsaved(), editor.status
			send(mut editor, `s`, cmd, '')
			assert os.read_file(source)! == 'cat added\ndog original\n'
		}
	}
}

fn check_project_replace_next_moved_match(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['preview', 'tab', 'ordinal', 'count'] {
			project := os.join_path(*root, 'replace next moved match ${route}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			os.write_file(source, if route == 'ordinal' { 'xxx cat cat' } else { 'cat cat' })!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route == 'tab' { editor.open_path(source.clone())! }
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'kitten')
			editor.frame()!
			if route in ['ordinal', 'count'] {
				// The selected range remains valid but the surrounding
				// occurrences no longer correspond to the recorded rows.
				os.write_file(source, if route == 'ordinal' { 'cat cat xxx' } else { 'cat cat cat' })!
				send(mut editor, platform.key_enter, 0, '')
				assert !editor.search_tab_unsaved()
				assert editor.status.contains('match changed'), editor.status
				settle_project_search(mut editor)
				assert editor.project_match_paths().len == if route == 'ordinal' { 2 } else { 3 }
				continue
			}
			// The first range still matches. Shift the second from its new
			// position when the longer replacement changes the first line.
			os.write_file(source, 'cat\n🐾 cat')!
			send(mut editor, platform.key_enter, 0, '')
			assert editor.search_tab_unsaved(), editor.status
			send(mut editor, platform.key_enter, 0, '')
			send(mut editor, `s`, cmd, '')
			assert os.read_file(source)! == 'kitten\n🐾 kitten'
		}
	}
}

fn check_project_replace_moved_match(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for tab in [false, true] {
			project := os.join_path(*root, 'replace moved match ${tab}')
			os.mkdir_all(project)!
			first := os.join_path(project, 'a.txt')
			last := os.join_path(project, 'b.txt')
			os.write_file(first, 'cat')!
			os.write_file(last, 'cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if tab { editor.open_path(last.clone())! }
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			editor.frame()!
			os.write_file(last, '🐾 cat')!
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.status.contains('match changed'), editor.status
			assert !editor.search_tab_unsaved()
			settle_project_search(mut editor)
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.search_tab_unsaved(), editor.status
			send(mut editor, `s`, cmd, '')
			assert os.read_file(first)! == 'dog'
			assert os.read_file(last)! == '🐾 dog'
		}
	}
}

fn check_project_replace_disk_changes(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for mode in ['preview', 'tab', 'read-only', 'closed read-only'] {
			project := os.join_path(*root, 'project replace ' + mode)
			os.mkdir_all(project)!
			first := os.join_path(project, 'a.txt')
			last := os.join_path(project, 'b.txt')
			os.write_file(first, 'cat')!
			os.write_file(last, 'cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if mode != 'preview' { editor.open_path(last.clone())! }
			if mode.ends_with('read-only') {
				open_command_palette(mut editor, 'Toggle Read-Only Mode')
				send(mut editor, platform.key_enter, 0, '')
				assert editor.document().read_only
			}
			if mode == 'closed read-only' { send(mut editor, `w`, cmd, '') }
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths() == ['a.txt', 'b.txt']
			editor.frame()!
			if mode == 'closed read-only' {
				os.write_file(last, 'cat with tail')!
				send(mut editor, platform.key_f5, 0, '')
				settle_project_search(mut editor)
				assert editor.project_match_paths() == ['a.txt', 'b.txt']
			}
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			if !mode.ends_with('read-only') { os.write_file(last, 'new cat')! }
			send(mut editor, platform.key_enter, cmd, '')
			assert !editor.search_tab_unsaved(), mode
			if mode.ends_with('read-only') {
				assert editor.status.contains('read-only'), editor.status
				if mode == 'closed read-only' {
					editor.open_path(last.clone())!
					assert editor.document().read_only && editor.document().text() == 'cat with tail'
					open_command_palette(mut editor, 'Toggle Read-Only Mode')
					send(mut editor, platform.key_enter, 0, '')
					assert !editor.document().read_only
					find_project_text(mut editor, 'cat')
					send(mut editor, platform.key_tab, 0, '')
					send(mut editor, platform.key_enter, cmd, '')
					assert editor.search_tab_unsaved(), editor.status
					send(mut editor, `s`, cmd, '')
					assert os.read_file(first)! == 'dog'
					assert os.read_file(last)! == 'dog with tail'
				}
				continue
			}
			assert editor.status.contains('match changed')
			// A newer snapshot with a still-valid match keeps its other edits.
			os.write_file(last, 'cat with tail')!
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.search_tab_unsaved()
			// A disk conflict must preserve both unsaved replacements.
			os.write_file(last, 'external edit')!
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, 'fox')
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.status.contains('changed on disk')
			assert os.read_file(last)! == 'external edit'
			os.write_file(last, 'cat with tail')!
			send(mut editor, `s`, cmd, '')
			assert os.read_file(first)! == 'dog'
			assert os.read_file(last)! == 'dog with tail'
		}
	}
}

// Save As must not give a second tab the path of a dirty search buffer,
// even if the disk copy disappears while the path prompt is open.
fn check_save_as_over_project_replacement(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'save over project replacement')
		os.mkdir_all(project)!
		path := os.join_path(project, 'note.txt')
		copy := os.join_path(project, 'draft.txt')
		os.write_file(path, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		send(mut editor, `1`, cmd, '')
		send(mut editor, 0, 0, 'draft')
		send(mut editor, `s`, cmd | platform.mod_shift, '')
		submit_save_path(mut editor, &path)
		assert editor.prompt == .save_as && editor.status.contains('Project Search'), editor.status
		assert os.read_file(path)! == 'cat'
		alias := os.join_path(project, 'alias.txt')
		os.link(path, alias)!
		submit_save_path(mut editor, &alias)
		assert editor.prompt == .save_as && editor.status.contains('Project Search'), editor.status
		assert os.read_file(alias)! == 'cat'
		os.rm(path)!
		// A replacement symlink doesn't make its target a search buffer.
		os.symlink(alias, path)!
		submit_save_path(mut editor, &alias)
		assert editor.prompt == .confirm_overwrite
		send(mut editor, `n`, 0, '')
		os.rm(path)!
		submit_save_path(mut editor, &path)
		assert editor.prompt == .save_as && !os.exists(path)
		assert editor.document().is_dirty() && editor.document().path == ''
		submit_save_path(mut editor, &copy)
		assert os.read_file(copy)! == 'draft'
		editor.open_path(path.clone())!
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		assert !os.exists(path)
	}
}

fn check_search_after_save_as(root &string) ! {
	$if macos {
		for scenario in ['new', 'overwrite', 'refresh', 'unrelated'] {
			overwrite := scenario == 'overwrite'
			project := os.join_path(*root, 'search after save as ${scenario}')
			os.mkdir_all(project.clone())!
			source := os.join_path(project, 'source.txt')
			target := os.join_path(project, 'target.txt')
			os.write_file(source, 'original')!
			os.write_file(os.join_path(project, 'earlier.txt'), 'cat')!
			// This match changes index when source.txt becomes target.txt.
			stable := os.join_path(project, 'stable.txt')
			os.write_file(stable, 'a cat')!
			if overwrite { os.write_file(target, 'cat')! }
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(source.clone())!
			send(mut editor, 0, 0, 'cat cat ')
			find_project_text(mut editor, 'cat')
			before := editor.project_match_paths()
			assert before.filter(it == 'source.txt').len == 2
			if scenario == 'unrelated' {
				select_project_match_in(mut editor, 'stable.txt', 0)
			} else {
				select_project_match_in(mut editor, 'source.txt', 1)
			}
			if scenario == 'refresh' {
				send(mut editor, platform.key_f5, 0, '')
				assert editor.project_match_paths().len == 0
			}
			send(mut editor, `2`, platform.mod_super, '')
			assert editor.document().path == os.real_path(source)
			send(mut editor, `s`, platform.mod_super | platform.mod_shift, '')
			submit_save_path(mut editor, &target)
			if overwrite {
				assert editor.prompt == .confirm_overwrite
				settle_project_search(mut editor)
				assert editor.project_match_paths() == before
				send(mut editor, `y`, 0, '')
			}
			assert editor.prompt == .none, editor.status
			settle_project_search(mut editor)
			assert os.read_file(source)! == 'original'
			assert os.read_file(target)! == 'cat cat original'
			assert editor.project_match_paths() == ['earlier.txt', 'stable.txt', 'target.txt', 'target.txt']
			send(mut editor, `3`, platform.mod_super, '')
			open_project_match(mut editor)
			if scenario == 'unrelated' {
				assert editor.document().path == os.real_path(stable)
				assert editor.document().anchor == 'a '.len
			} else {
				assert editor.document().path == os.real_path(target)
				assert editor.document().anchor == 'cat '.len
			}
		}
	}
}

fn enable_open_file_filter(mut editor editorui.Editor) ! {
	$if macos {
		send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
		editor.frame()!
		// Only Search Open Files sits one button before Include Ignored.
		x, y := editor.search_tab_include_ignored_point()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x - 24, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x - 24, y: y })!
	}
}

fn check_edit_after_replace(root &string, open_only bool, replacement string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'edit after replace ${open_only} ${replacement.len}')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		os.write_file(source, 'needle')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		find_project_text(mut editor, 'needle')
		if open_only { enable_open_file_filter(mut editor)! }
		settle_project_search(mut editor)
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		if replacement.len > 0 { send(mut editor, 0, 0, replacement.clone()) }
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		send(mut editor, `2`, cmd, '')
		assert editor.document().text() == replacement
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'unrelated draft')
		// Saving the search before the next batch must leave this draft alone.
		send(mut editor, `3`, cmd, '')
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == 'needle'
		settle_project_search(mut editor)
		assert !editor.search_tab_unsaved()
		if open_only { assert editor.project_match_paths().len == 0 }
		send(mut editor, `2`, cmd, '')
		assert editor.document().is_dirty() && editor.document().text() == 'unrelated draft'
		send(mut editor, `z`, cmd, '')
		settle_project_search(mut editor)
		assert editor.document().text() == replacement && editor.search_tab_unsaved()
		send(mut editor, `z`, cmd, '')
		settle_project_search(mut editor)
		assert editor.document().text() == 'needle' && !editor.search_tab_unsaved()
		assert editor.project_match_paths() == ['source.txt']
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		settle_project_search(mut editor)
		assert editor.document().text() == replacement && editor.search_tab_unsaved()
		send(mut editor, `3`, cmd, '')
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == replacement
	}
}

fn check_search_draft_save_before_rescan(root &string, refresh_first bool) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'draft before search rescan ${refresh_first}')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		preview := os.join_path(project, 'preview.txt')
		os.write_file(source, 'needle')!
		os.write_file(preview, 'needle')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		find_project_text(mut editor, 'needle')
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'changed')
		send(mut editor, platform.key_enter, cmd, '')
		// The marker follows the open tabs and precedes the remaining disk batches.
		os.write_file(os.join_path(project, 'marker.txt'), 'needle')!
		for n in 0 .. 64 {
			os.write_file(os.join_path(project, 'other-${n}.txt'), 'other')!
		}
		if refresh_first { send(mut editor, platform.key_f5, 0, '') }
		send(mut editor, `2`, cmd, '')
		assert editor.document().text() == 'changed'
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'unrelated draft')
		send(mut editor, `3`, cmd, '')
		if !refresh_first { send(mut editor, platform.key_f5, 0, '') }
		// Before the first batch, Save All must check both files together.
		os.write_file(preview, 'external')!
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(source)! == 'needle' && os.read_file(preview)! == 'external'
		// Replaying the draft before the scan resumes must keep the same conflict group.
		send(mut editor, `2`, cmd, '')
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'changed'
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'unrelated draft'
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(source)! == 'needle' && os.read_file(preview)! == 'external'
		for _ in 0 .. 10 {
			editor.handle_event(&platform.Event{ kind: .none })!
			if editor.project_match_paths().len > 0 { break }
		}
		assert editor.project_match_paths() == ['marker.txt']
		// Scanning the draft must not split the group while the refresh continues.
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(source)! == 'needle' && os.read_file(preview)! == 'external'
		if refresh_first {
			// The draft still has an unsaved replacement beneath it after the final batch.
			settle_project_search(mut editor)
			send(mut editor, `s`, cmd | platform.mod_alt, '')
			assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
			assert os.read_file(source)! == 'needle' && os.read_file(preview)! == 'external'
		}
		// Retrying from Search saves just the remaining replacement.
		os.write_file(preview, 'needle')!
		send(mut editor, `s`, cmd, '')
		assert editor.status == 'Saved 1 file.', editor.status
		assert os.read_file(source)! == 'needle' && os.read_file(preview)! == 'changed'
		assert !editor.search_tab_unsaved()
		send(mut editor, `2`, cmd, '')
		assert editor.document().is_dirty() && editor.document().text() == 'unrelated draft'
		if refresh_first { return }
		// A fresh match qualifies the draft for Search even before the last disk batch.
		send(mut editor, 0, 0, ' needle')
		send(mut editor, `3`, cmd, '')
		for _ in 0 .. 10 {
			editor.handle_event(&platform.Event{ kind: .none })!
			if 'source.txt' in editor.project_match_paths() { break }
		}
		assert editor.project_match_paths() == ['marker.txt', 'source.txt']
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == 'unrelated draft needle'
	}
}

fn check_search_replacement_after_format(root &string, refresh bool) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'formatted replacement ${refresh}')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		os.write_file(source, 'needle\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		find_project_text(mut editor, 'needle')
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'changed')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `2`, cmd, '')
		assert editor.document().text() == 'changed\n'
		send(mut editor, `l`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, `c`, 0, '')
		assert editor.document().line_ending_label() == 'CRLF'
		assert editor.search_tab_unsaved()
		send(mut editor, `3`, cmd, '')
		if refresh {
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 0
			assert editor.search_tab_unsaved()
		}
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == 'changed\r\n'
		assert !editor.search_tab_unsaved()
		// A stale replacement row must not save a draft after a formatted save.
		send(mut editor, `2`, cmd, '')
		send(mut editor, 0, 0, 'draft')
		send(mut editor, `3`, cmd, '')
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == 'changed\r\n'
		assert !editor.search_tab_unsaved()
		send(mut editor, `2`, cmd, '')
		assert editor.document().is_dirty()
		send(mut editor, `z`, cmd, '')
		assert !editor.document().is_dirty()
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().is_dirty() && !editor.search_tab_unsaved()
		// Saving a manual edit in the file tab must not make the old row
		// eligible to save the next draft.
		send(mut editor, `s`, cmd, '')
		saved := os.read_file(source)!
		assert saved.contains('draft') && !editor.document().is_dirty()
		send(mut editor, 0, 0, 'more')
		send(mut editor, `3`, cmd, '')
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == saved
		assert !editor.search_tab_unsaved()
		send(mut editor, `2`, cmd, '')
		assert editor.document().is_dirty() && editor.document().text().contains('more')
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert os.read_file(source)!.contains('more') && !editor.document().is_dirty()
		// Reopening from disk loses the original replacement history.
		saved_again := os.read_file(source)!
		send(mut editor, `w`, cmd, '')
		editor.open_path(source.clone())!
		assert editor.document().undo_depth() == 0
		send(mut editor, 0, 0, 'reopened')
		send(mut editor, `2`, cmd, '')
		assert editor.prompt == .project_search
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == saved_again
		assert !editor.search_tab_unsaved()
		send(mut editor, `3`, cmd, '')
		assert editor.document().is_dirty() && editor.document().text().contains('reopened')
	}
}

fn check_search_added_matches_after_undo(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for draft in ['cat', 'none'] {
			project := os.join_path(*root, 'search added matches ${draft}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			os.write_file(source, 'cat cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(source.clone())!
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, draft.clone())
			find_project_text(mut editor, 'cat')
			before := editor.project_match_paths()
			assert before.len == if draft == 'cat' { 1 } else { 0 }
			send(mut editor, `2`, cmd, '')
			send(mut editor, `z`, cmd, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['source.txt', 'source.txt'], draft
			assert !editor.search_tab_unsaved()
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths() == before
			assert editor.search_tab_unsaved() == (draft == 'cat')
			assert os.read_file(source)! == 'cat cat'
		}
	}
}

fn check_search_edit_after_undo(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'search edit after undo')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		for undo_count in [1, 2] {
			os.write_file(source, 'needle')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(source.clone())!
			send(mut editor, 0, 0, 'before ')
			find_project_text(mut editor, 'needle')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'changed')
			send(mut editor, platform.key_enter, 0, '')
			send(mut editor, `s`, cmd, '')
			assert os.read_file(source)! == 'before changed'
			send(mut editor, `2`, cmd, '')
			assert editor.document().undo_depth() == 2
			for _ in 0 .. undo_count { send(mut editor, `z`, cmd, '') }
			// Undo itself stays in the search save group. A new branch does not.
			assert editor.search_tab_unsaved()
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, 'unrelated draft')
			assert editor.document().undo_depth() == 3 - undo_count
			for formatted in [false, true] {
				if formatted {
					// Formatting and replaying it must not hide the manual edit.
					send(mut editor, `l`, platform.mod_control | platform.mod_shift, '')
					send(mut editor, `c`, 0, '')
					assert editor.document().line_ending_label() == 'CRLF'
					assert !editor.search_tab_unsaved()
					send(mut editor, `z`, cmd, '')
					assert editor.document().line_ending_label() == 'LF'
					send(mut editor, `z`, cmd | platform.mod_shift, '')
					assert editor.document().line_ending_label() == 'CRLF'
				}
				send(mut editor, `3`, cmd, '')
				send(mut editor, `s`, cmd, '')
				assert os.read_file(source)! == 'before changed'
				assert !editor.search_tab_unsaved()
				send(mut editor, `2`, cmd, '')
				assert editor.document().is_dirty() && editor.document().text() == 'unrelated draft'
			}
			send(mut editor, `z`, cmd, '')
			assert !editor.search_tab_unsaved()
			send(mut editor, `z`, cmd, '')
			assert editor.search_tab_unsaved()
		}
	}
}

fn check_capped_open_file_close(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'capped open files')
		os.mkdir_all(project)!
		first := os.join_path(project, 'a.txt')
		second := os.join_path(project, 'b.txt')
		original := 'needle\n'.repeat(99)
		os.write_file(second, 'needle needle needle')!
		for action in ['close', 'edit', 'save replacement', 'discard replacement'] {
			os.write_file(first, original.clone())!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(first.clone())!
			editor.open_path(second.clone())!
			find_project_text(mut editor, 'needle')
			enable_open_file_filter(mut editor)!
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 100
			assert editor.project_match_paths().filter(it == 'b.txt').len == 1
			if action.ends_with('replacement') {
				select_project_match_in(mut editor, 'a.txt', 0)
				send(mut editor, `h`, cmd | platform.mod_shift, '')
				send(mut editor, 0, 0, 'changed')
				send(mut editor, platform.key_enter, 0, '')
				assert editor.search_tab_unsaved()
			}
			send(mut editor, `2`, cmd, '')
			if action == 'edit' {
				send(mut editor, `a`, cmd, '')
				send(mut editor, 0, 0, 'draft')
			} else {
				if action == 'save replacement' { send(mut editor, `s`, cmd, '') }
				send(mut editor, `w`, cmd, '')
				if action == 'discard replacement' {
					assert editor.prompt == .confirm_discard
					send(mut editor, `d`, 0, '')
				}
			}
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['b.txt', 'b.txt', 'b.txt'], action
			if action == 'save replacement' {
				editor.open_path(first.clone())!
				assert editor.document().text().starts_with('changed')
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == original
			}
		}
	}
}

fn check_open_files_tab_changes(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'search open files during scan')
		os.mkdir_all(project)!
		for name in ['a.txt', 'b.txt', 'closed.txt'] {
			os.write_file(os.join_path(project, name), 'needle')!
		}
		for route in ['close', 'preview', 'settled open', 'settled close', 'settled preview', 'settled discard',
			'settled edit', 'settled reload', 'settled replace'] {
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			click_project_file(mut editor, 0, 1)!
			if !route.starts_with('settled') {
				// Keep the open-tab scan running beyond its first batch.
				for n in 0 .. 34 {
					path := os.join_path(project, 'other-${n}.txt')
					os.write_file(path, 'other')!
					editor.open_path(path.clone())!
				}
				send(mut editor, `2`, cmd, '')
			}
			find_project_text(mut editor, 'needle')
			assert editor.project_match_paths() == ['a.txt', 'b.txt', 'closed.txt']
			enable_open_file_filter(mut editor)!
			for _ in 0 .. 10 {
				editor.handle_event(&platform.Event{ kind: .none })!
				if editor.project_match_paths().len > 0 { break }
			}
			if route.starts_with('settled') { settle_project_search(mut editor) }
			assert editor.project_match_paths() == ['a.txt']
			if route in ['settled edit', 'settled reload', 'settled replace'] {
				check_open_file_match_changes(mut editor, &project, route)!
				continue
			}
			if route == 'settled open' {
				editor.open_path(os.join_path(project, 'b.txt'))!
			} else if route.ends_with('preview') {
				send(mut editor, `1`, cmd, '')
				click_project_file(mut editor, 1, 1)!
				assert editor.document().path.ends_with('b.txt')
			} else {
				send(mut editor, `2`, cmd, '')
				if route == 'settled discard' { send(mut editor, 0, 0, 'draft ') }
				send(mut editor, `w`, cmd, '')
				if route == 'settled discard' {
					assert editor.prompt == .confirm_discard
					send(mut editor, `d`, 0, '')
				}
			}
			settle_project_search(mut editor)
			expected := match route {
				'settled open' { ['a.txt', 'b.txt'] }
				'preview', 'settled preview' { ['b.txt'] }
				else { []string{} }
			}
			assert editor.project_match_paths() == expected, route
		}
	}
}

fn check_open_file_match_changes(mut editor editorui.Editor, project &string, route string) ! {
	$if macos {
		cmd := platform.mod_super
		source := os.join_path(*project, 'a.txt')
		defer { os.write_file(source, 'needle') or { panic(err) } }
		if route == 'settled replace' {
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'replacement')
			os.write_file(source, 'changed')!
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.status.contains('match changed'), editor.status
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 0
			assert os.read_file(source)! == 'changed' && !editor.search_tab_unsaved()
			return
		}
		send(mut editor, `2`, cmd, '')
		if route == 'settled edit' {
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, 'draft')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 0 && !editor.search_tab_unsaved()
			send(mut editor, 0, 0, ' needle needle')
		} else {
			os.write_file(source, 'changed')!
			send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 0
			os.write_file(source, 'needle needle')!
			editor.check_disk_changes()
		}
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['a.txt', 'a.txt']
		assert editor.search_tab_unsaved() == (route == 'settled edit')
	}
}

fn check_search_discard_during_scan(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'search discard during scan')
		os.mkdir_all(project)!
		source := os.join_path(project, 'a.txt')
		os.write_file(os.join_path(project, 'b.txt'), 'needle')!
		for n in 0 .. 64 {
			os.write_file(os.join_path(project, 'other-${n}.txt'), 'other')!
		}
		for route in ['remove', 'restore', 'edit then restore'] {
			disk_matches := route != 'remove'
			saved := if disk_matches { 'needle' } else { 'disk' }
			os.write_file(source, saved)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(source.clone())!
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, if disk_matches { 'draft' } else { 'needle' })
			send(mut editor, `f`, platform.mod_control | platform.mod_shift, '')
			send(mut editor, 0, 0, 'needle')
			// Seeing b.txt means the scan has passed both the tab and its disk entry.
			for _ in 0 .. 10 {
				editor.handle_event(&platform.Event{ kind: .none })!
				if 'b.txt' in editor.project_match_paths() { break }
			}
			assert 'b.txt' in editor.project_match_paths()
			assert ('a.txt' in editor.project_match_paths()) != disk_matches
			send(mut editor, `2`, cmd, '')
			if route == 'edit then restore' { send(mut editor, 0, 0, 'more ') }
			send(mut editor, `w`, cmd, '')
			assert editor.prompt == .confirm_discard
			send(mut editor, `d`, 0, '')
			settle_project_search(mut editor)
			expected := if disk_matches { ['a.txt', 'b.txt'] } else { ['b.txt'] }
			assert editor.project_match_paths() == expected, route
			assert !editor.search_tab_unsaved() && os.read_file(source)! == saved
		}
	}
}

fn check_search_tab_order_during_scan(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'search tab order')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'a.txt'), 'needle')!
		for n in 0 .. 64 {
			os.write_file(os.join_path(project, 'other-${n}.txt'), 'other')!
		}
		source := os.join_path(project, 'z.txt')
		os.write_file(source, 'disk')!
		for route in ['close', 'move', 'reopen'] {
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route == 'reopen' {
				editor.open_path(source.clone())!
				send(mut editor, `w`, cmd, '')
			}
			send(mut editor, `f`, platform.mod_control | platform.mod_shift, '')
			send(mut editor, 0, 0, 'needle')
			// Wait until the scan has passed the open tabs but hasn't reached z.txt.
			for _ in 0 .. 10 {
				editor.handle_event(&platform.Event{ kind: .none })!
				if editor.project_match_paths().len > 0 { break }
			}
			assert editor.project_match_paths() == ['a.txt']
			if route == 'reopen' {
				send(mut editor, `1`, cmd, '')
				send(mut editor, `t`, cmd | platform.mod_shift, '')
			} else {
				editor.open_path(source.clone())!
			}
			assert editor.document().text() == 'disk', route
			send(mut editor, 0, 0, 'needle ')
			if route == 'close' {
				send(mut editor, `1`, cmd, '')
				send(mut editor, `w`, cmd, '')
			} else if route == 'move' {
				open_command_palette(mut editor, 'Move Tab Left')
				send(mut editor, platform.key_enter, 0, '')
			}
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['a.txt', 'z.txt'], route
			assert editor.search_tab_unsaved() && os.read_file(source)! == 'disk'
		}
	}
}

fn check_search_drafts_during_refresh(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['open', 'reopen', 'reopen before refresh', 'reload', 'auto reload', 'save', 'save all', 'save search',
			'undo', 'redo', 'clean', 'dirty', 'replacement', 'partial', 'partial matching',
			'partial disk', 'partial disk matching', 'partial auto reload', 'partial reload',
			'partial matching auto reload', 'partial disk changed', 'partial disk added match',
			'partial disk preview', 'linked', 'linked matching', 'settled undo', 'settled discard'] {
			linked := route.starts_with('linked')
			open_later := route == 'open' || route.starts_with('partial disk')
			reopen := route.starts_with('reopen')
			new_tab := open_later || reopen
			save := route.starts_with('save')
			batch := route in ['save all', 'save search']
			project := os.join_path(*root, 'search refresh draft ${route}')
			os.mkdir_all(project)!
			preview := os.join_path(project, 'preview.txt')
			source := os.join_path(project, 'source.txt')
			os.write_file(preview, 'cat')!
			os.write_file(source, 'cat')!
			if linked { os.link(source, os.join_path(*root, 'alias ${route}.txt'))! }
			if route == 'partial disk preview' { os.write_file(os.join_path(project, 'z.txt'), 'other')! }
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if !open_later { editor.open_path(source.clone())! }
			if save || route in ['undo', 'redo', 'dirty'] { send(mut editor, 0, 0, 'edited ') }
			if route == 'redo' {
				send(mut editor, `s`, cmd, '')
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'cat' && editor.document().is_dirty()
			}
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths() == ['preview.txt', 'source.txt']
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, if route == 'replacement' { cmd } else { 0 }, '')
			if route.starts_with('partial') {
				// Keep the disk scan running after source.txt is found in a tab or on disk.
				for n in 0 .. 64 {
					os.write_file(os.join_path(project, 'zzz-${n}.txt'), 'other')!
				}
			}
			if !linked && route != 'reopen before refresh' { send(mut editor, platform.key_f5, 0, '') }
			if route.starts_with('partial') {
				for _ in 0 .. 10 {
					editor.handle_event(&platform.Event{ kind: .none })!
					if editor.project_match_paths().len > 0 { break }
				}
				assert editor.project_match_paths() == ['source.txt']
			}
			if reopen {
				send(mut editor, `2`, cmd, '')
				send(mut editor, `w`, cmd, '')
			}
			if route == 'partial disk changed' { os.write_file(source, 'new contents')! }
			added_match := route in ['partial disk added match', 'partial disk preview']
			if added_match { os.write_file(source, 'cat and cat')! }
			if route == 'partial disk preview' {
				send(mut editor, `1`, cmd, '')
				click_project_file(mut editor, 2, 1)!
				assert editor.document().text() == 'other'
				click_project_file(mut editor, 1, 1)!
				assert editor.document().text() == 'cat and cat'
			} else {
				editor.open_path(source.clone())!
			}
			if route == 'partial disk changed' || added_match {
				settle_project_search(mut editor)
				if added_match {
					assert editor.project_match_paths() == ['source.txt', 'source.txt']
					continue
				}
				assert editor.project_match_paths().len == 0, route
			}
			if save {
				if route == 'save search' { send(mut editor, `3`, cmd, '') }
				send(mut editor, `s`, if route == 'save all' { cmd | platform.mod_alt } else { cmd }, '')
				if batch { assert editor.status == 'Saved 2 files.', editor.status }
				assert os.read_file(source)! == 'edited cat'
				editor.open_path(source.clone())!
			} else if route in ['undo', 'redo'] {
				send(mut editor, `z`, if route == 'redo' { cmd | platform.mod_shift } else { cmd }, '')
				assert !editor.document().is_dirty()
			} else if route.ends_with('reload') {
				matching_reload := route == 'partial matching auto reload'
				contents := if matching_reload { 'cat and cat' } else { 'new contents' }
				os.write_file(source, contents)!
				if !route.ends_with('auto reload') {
					send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
				} else {
					// Reload the source while a later tab is active.
					if route.starts_with('partial') { send(mut editor, `n`, cmd, '') }
					editor.check_disk_changes()
					if route.starts_with('partial') { send(mut editor, `2`, cmd, '') }
				}
				assert editor.document().text() == contents, editor.status
				if route.starts_with('partial') {
					assert editor.project_match_paths().len == 0, route
					settle_project_search(mut editor)
					if matching_reload {
						assert editor.project_match_paths() == ['source.txt', 'source.txt']
						continue
					}
					assert editor.project_match_paths().len == 0, route
				}
			}
			saved := os.read_file(source)!
			before := match route {
				'dirty' { 'edited cat' }
				'replacement' { 'dog' }
				else { saved.clone() }
			}
			assert editor.document().text() == before
			assert editor.document().is_dirty() == (route in ['dirty', 'replacement'])
			send(mut editor, `a`, cmd, '')
			draft := if route.ends_with('matching') { 'draft cat' } else { 'unrelated draft' }
			send(mut editor, 0, 0, if route == 'linked matching' { 'first cat' } else { draft.clone() })
			send(mut editor, if new_tab { `2` } else { `3` }, cmd, '')
			if route == 'reopen before refresh' { send(mut editor, platform.key_f5, 0, '') }
			assert editor.prompt == .project_search, route
			if linked {
				assert editor.project_match_paths() == ['preview.txt']
				// The draft is excluded from Cmd+S but still belongs to Save All.
				os.write_file(preview, 'external')!
				send(mut editor, `s`, cmd | platform.mod_alt, '')
				assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
				assert os.read_file(source)! == saved && os.read_file(preview)! == 'external'
				// Retrying after the automatic rescan must check both files even
				// when the draft no longer contains a match.
				settle_project_search(mut editor)
				expected_paths := if route == 'linked matching' {
					['preview.txt', 'source.txt']
				} else {
					['preview.txt']
				}
				assert editor.project_match_paths() == expected_paths
				send(mut editor, `s`, cmd | platform.mod_alt, '')
				assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
				assert os.read_file(source)! == saved && os.read_file(preview)! == 'external'
				if route == 'linked matching' {
					send(mut editor, `2`, cmd, '')
					send(mut editor, `a`, cmd, '')
					send(mut editor, 0, 0, draft.clone())
					send(mut editor, `3`, cmd, '')
				}
				os.write_file(preview, 'cat')!
			} else {
				assert editor.project_match_paths().len == 0, route
			}
			send(mut editor, `s`, cmd, '')
			expected := if batch { 'Saved 0 files.' } else { 'Saved 1 file.' }
			assert editor.status == expected, '${route} ${editor.status}'
			assert os.read_file(preview)! == 'dog'
			assert os.read_file(source)! == saved
			if linked {
				settle_project_search(mut editor)
				assert editor.search_tab_unsaved() == route.ends_with('matching'), route
				send(mut editor, platform.key_f5, 0, '')
			}
			settle_project_search(mut editor)
			if !route.ends_with('matching') {
				assert editor.project_match_paths().len == 0 && !editor.search_tab_unsaved()
				editor.open_path(source.clone())!
				assert editor.document().text() == draft && editor.document().is_dirty()
				if route in ['settled undo', 'settled discard'] {
					// The previous scan saw only the draft. Restoring the saved
					// text should bring back the match without another F5.
					if route == 'settled undo' {
						send(mut editor, `z`, cmd, '')
						assert !editor.document().is_dirty() && editor.document().text() == saved
					} else {
						send(mut editor, `w`, cmd, '')
						assert editor.prompt == .confirm_discard
						send(mut editor, `d`, 0, '')
					}
					settle_project_search(mut editor)
					assert editor.project_match_paths() == ['source.txt'], route
					assert !editor.search_tab_unsaved() && os.read_file(source)! == saved
					if route == 'settled undo' {
						// Replay after the restored match has left the pending set.
						send(mut editor, `z`, cmd | platform.mod_shift, '')
						settle_project_search(mut editor)
						assert editor.document().text() == draft && editor.document().is_dirty()
						assert editor.project_match_paths().len == 0 && !editor.search_tab_unsaved()
						send(mut editor, `z`, cmd, '')
						settle_project_search(mut editor)
						assert editor.project_match_paths() == ['source.txt']
						assert !editor.document().is_dirty() && os.read_file(source)! == saved
					}
					continue
				}
				find_project_text(mut editor, 'draft')
			}
			assert editor.project_match_paths() == ['source.txt'] && editor.search_tab_unsaved()
			send(mut editor, `s`, cmd, '')
			assert os.read_file(source)! == draft && !editor.search_tab_unsaved()
		}
	}
}

fn check_search_save_as_pending_paths(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'pending search save as')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		target := os.join_path(project, 'target.txt')
		preview := os.join_path(project, 'preview.txt')
		os.write_file(preview, 'cat')!
		os.write_file(source, 'original')!
		os.write_file(target, 'cat')!
		mut editor := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.focus_document()
		send(mut editor, 0, 0, 'cat ')
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['preview.txt', 'source.txt', 'target.txt']
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, `1`, cmd, '')
		send(mut editor, `s`, cmd | platform.mod_shift, '')
		submit_save_path(mut editor, &target)
		assert editor.prompt == .confirm_overwrite
		send(mut editor, `y`, 0, '')
		assert editor.document().path == os.real_path(target)
		// Neither tab's new edits belong to the matches from before Save As.
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'target draft')
		editor.open_path(source.clone())!
		send(mut editor, 0, 0, 'source draft ')
		send(mut editor, `2`, cmd, '')
		assert editor.prompt == .project_search && editor.project_match_paths().len == 0
		send(mut editor, `s`, cmd, '')
		assert editor.status == 'Saved 1 file.' && os.read_file(preview)! == 'dog', editor.status
		assert os.read_file(source)! == 'original' && os.read_file(target)! == 'cat original'
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0 && !editor.search_tab_unsaved()
	}
}

// Saving outside the search leaves the original disk matches in scope.
fn check_search_after_excluded_save_as(root &string) ! {
	$if macos {
		for scenario in ['outside', 'filtered', 'linked'] {
			project := os.join_path(*root, 'excluded save as ${scenario}')
			os.mkdir_all(project.clone())!
			source := os.join_path(project, 'source.txt')
			target := if scenario == 'filtered' {
				os.join_path(project, 'target.md')
			} else {
				os.join_path(*root, 'outside ${scenario}.txt')
			}
			os.write_file(source, 'first cat\nsecond cat')!
			os.write_file(os.join_path(project, 'earlier.txt'), 'cat')!
			if scenario == 'linked' { os.link(source, os.join_path(project, 'alias.txt'))! }
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(source.clone())!
			send(mut editor, 0, 0, 'cat ')
			find_project_text(mut editor, 'cat')
			if scenario == 'filtered' {
				send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
				send(mut editor, platform.key_tab, 0, '')
				send(mut editor, 0, 0, '*.txt')
				settle_project_search(mut editor)
			}
			assert editor.project_match_paths() == ['earlier.txt', 'source.txt', 'source.txt', 'source.txt']
			select_project_match_in(mut editor, 'source.txt', 2)
			send(mut editor, `2`, platform.mod_super, '')
			send(mut editor, `s`, platform.mod_super | platform.mod_shift, '')
			submit_save_path(mut editor, &target)
			assert editor.prompt == .none, editor.status
			settle_project_search(mut editor)
			if scenario == 'linked' {
				assert editor.project_match_paths() == ['alias.txt', 'alias.txt', 'earlier.txt', 'source.txt', 'source.txt']
			} else {
				assert editor.project_match_paths() == ['earlier.txt', 'source.txt', 'source.txt']
			}
			send(mut editor, `3`, platform.mod_super, '')
			open_project_match(mut editor)
			assert editor.document().path == os.real_path(source)
			assert editor.document().anchor == 'first cat\nsecond '.len
		}
	}
}

// Neither Save As path is in the folder. Only the alias of the tab that
// stopped being dirty should become searchable again.
fn check_folder_search_after_external_save_as(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'folder search external save as')
		folder := os.join_path(project, 'lib')
		os.mkdir_all(folder.clone())!
		source := os.join_path(project, 'source.txt')
		other := os.join_path(project, 'other.txt')
		target := os.join_path(project, 'saved.txt')
		alias := os.join_path(folder, 'alias.txt')
		os.write_file(source, 'first cat')!
		os.write_file(other, 'other cat')!
		os.link(source, alias)!
		os.link(other, os.join_path(folder, 'other-alias.txt'))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		send(mut editor, 0, 0, 'saved ')
		editor.open_path(other.clone())!
		send(mut editor, 0, 0, 'unsaved ')
		search_first_project_folder(mut editor)!
		send(mut editor, 0, 0, 'cat')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		send(mut editor, `2`, platform.mod_super, '')
		assert editor.document().path == os.real_path(source)
		send(mut editor, `s`, platform.mod_super | platform.mod_shift, '')
		submit_save_path(mut editor, &target)
		assert editor.prompt == .none, editor.status
		settle_project_search(mut editor)
		assert os.read_file(target)! == 'saved first cat'
		assert editor.project_match_paths() == ['alias.txt']
		send(mut editor, `4`, platform.mod_super, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(alias)
		assert editor.document().anchor == 'first '.len
		// A regular atomic save also separates the tab from its old alias.
		send(mut editor, `3`, platform.mod_super, '')
		assert editor.document().path == os.real_path(other)
		send(mut editor, `s`, platform.mod_super, '')
		settle_project_search(mut editor)
		assert os.read_file(other)! == 'unsaved other cat'
		assert os.read_file(os.join_path(folder, 'other-alias.txt'))! == 'other cat'
		assert editor.project_match_paths() == ['alias.txt', 'other-alias.txt']
	}
}

// A conflict in a search-only buffer must not save the open tab first.
fn check_project_save_conflict(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project save conflict')
		folder := os.join_path(project, 'src')
		os.mkdir_all(folder)!
		first := os.join_path(project, 'open.txt')
		last := os.join_path(folder, 'preview.txt')
		os.write_file(first, 'cat')!
		os.write_file(last, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(first.clone())!
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		assert editor.search_tab_unsaved()
		os.write_file(last, 'external')!
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('changed on disk') && editor.search_tab_unsaved()
		assert editor.status.contains('preview.txt')
		assert os.read_file(first)! == 'cat'
		assert os.read_file(last)! == 'external'
		os.write_file(last, 'cat')!
		os.chmod(last, 0o444)!
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('read-only') && editor.search_tab_unsaved()
		assert os.read_file(first)! == 'cat'
		os.chmod(last, 0o644)!
		// Identical bytes in a replacement folder aren't the saved file.
		moved := os.join_path(project, 'moved')
		other := os.join_path(*root, 'other save folder')
		os.mkdir_all(other)!
		os.write_file(os.join_path(other, 'preview.txt'), 'cat')!
		os.rename(folder, moved)!
		os.symlink(other, folder)!
		for shortcut in [cmd, cmd | platform.mod_alt] {
			send(mut editor, `s`, shortcut, '')
			assert editor.search_tab_unsaved() && editor.status.contains('preview.txt'), editor.status
			assert os.read_file(first)! == 'cat' && os.read_file(last)! == 'cat'
		}
		os.rm(folder)!
		os.rename(moved, folder)!
		// During F5 the open tab has no visible rows. Its conflict must
		// still prevent Cmd+S from writing the search-only replacement.
		send(mut editor, platform.key_f5, 0, '')
		assert editor.project_match_paths().len == 0
		os.write_file(first, 'external edit')!
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('open.txt'), editor.status
		assert editor.search_tab_unsaved()
		assert os.read_file(first)! == 'external edit'
		assert os.read_file(last)! == 'cat'
		// The replacement no longer matches the query after the scan finishes.
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('open.txt'), editor.status
		assert os.read_file(first)! == 'external edit' && os.read_file(last)! == 'cat'
		os.write_file(first, 'cat')!
		send(mut editor, `s`, cmd, '')
		assert !editor.search_tab_unsaved() && editor.status == 'Saved 2 files.'
		assert os.read_file(first)! == 'dog' && os.read_file(last)! == 'dog'
		editor.open_path(first.clone())!
		assert editor.document().text() == 'dog'
		// Typing a same-length replacement on a new branch is an independent edit.
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'cat'
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'fox')
		settle_project_search(mut editor)
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		assert !editor.search_tab_unsaved()
		send(mut editor, 0, 0, 'independent edit')
		settle_project_search(mut editor)
		assert editor.document().is_dirty() && !editor.search_tab_unsaved()
	}
}

fn check_project_save_all_after_save_as(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project save all after save as')
		os.mkdir_all(project)!
		open := os.join_path(project, 'open.txt')
		preview := os.join_path(project, 'preview.txt')
		scratch := os.join_path(project, 'scratch.txt')
		os.write_file(open, 'cat')!
		os.write_file(preview, 'cat')!
		os.write_file(scratch, 'old')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		send(mut editor, 0, 0, 'draft')
		editor.open_path(project.clone())!
		editor.open_path(open.clone())!
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.prompt == .save_as
		settle_project_search(mut editor)
		submit_save_path(mut editor, &scratch)
		assert editor.prompt == .confirm_overwrite
		settle_project_search(mut editor)
		os.write_file(preview, 'external')!
		send(mut editor, `y`, 0, '')
		assert os.read_file(scratch)! == 'draft'
		assert os.read_file(open)! == 'cat', editor.status
		assert os.read_file(preview)! == 'external'
		assert editor.status.contains('Saved 1 file.') && editor.status.contains('preview.txt'), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		os.write_file(preview, 'cat')!
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status == 'Saved 2 files.' && !editor.search_tab_unsaved(), editor.status
		assert os.read_file(open)! == 'dog' && os.read_file(preview)! == 'dog'
	}
}

// Save All reaches the open file before the search tab. Check the entire
// replacement batch before writing that file and count each file once.
fn check_project_save_all(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project save all')
		os.mkdir_all(project)!
		first := os.join_path(project, 'open.txt')
		last := os.join_path(project, 'preview.txt')
		extra := os.join_path(project, 'extra.txt')
		os.write_file(first, 'cat')!
		os.write_file(last, 'cat')!
		os.write_file(extra, 'cat')!
		mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 3
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		send(mut editor, `1`, cmd, '')
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		os.write_file(last, 'external')!
		shortcut := cmd | platform.mod_alt
		send(mut editor, `s`, shortcut, '')
		assert editor.status.contains('changed on disk'), editor.status
		assert os.read_file(first)! == 'cat'
		assert os.read_file(extra)! == 'cat' && os.read_file(last)! == 'external'
		assert editor.search_tab_unsaved() && editor.status.contains('Saved 0 files.')
		assert editor.prompt == .project_search && editor.status.contains('preview.txt')
		// F5 temporarily clears the result rows while the save group still exists.
		send(mut editor, platform.key_f5, 0, '')
		assert editor.project_match_paths().len == 0
		send(mut editor, `s`, shortcut, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(first)! == 'cat' && os.read_file(extra)! == 'cat'
		settle_project_search(mut editor)
		send(mut editor, `s`, shortcut, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(first)! == 'cat' && os.read_file(extra)! == 'cat'
		// Redo restores the replacement transaction at a new document revision.
		send(mut editor, `1`, cmd, '')
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'cat'
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		send(mut editor, `s`, shortcut, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('preview.txt'), editor.status
		assert os.read_file(first)! == 'cat' && os.read_file(extra)! == 'cat'
		os.write_file(last, 'cat')!
		send(mut editor, `s`, shortcut, '')
		assert editor.status == 'Saved 3 files.', editor.status
		assert !editor.search_tab_unsaved() && editor.prompt == .project_search
		send(mut editor, `1`, cmd, '')
		assert !editor.document().is_dirty()
		assert os.read_file(first)! == 'dog' && os.read_file(extra)! == 'dog' && os.read_file(last)! == 'dog'
	}
}

fn check_partial_search_undo(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for transfer in [false, true] {
			project := os.join_path(*root, 'partial search undo ${transfer}')
			os.mkdir_all(project)!
			mut first := os.join_path(project, 'first.txt')
			last := os.join_path(project, 'last.txt')
			os.write_file(first, 'cat cat')!
			os.write_file(last, 'cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if !transfer { editor.open_path(first.clone())! }
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			// Three separate transactions, two of them in the first file.
			for _ in 0 .. 3 { send(mut editor, platform.key_enter, 0, '') }
			editor.open_path(first.clone())!
			assert editor.document().text() == 'dog dog'
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'dog cat'
			find_project_text(mut editor, 'unrelated')
			assert editor.project_match_paths().len == 0
			os.write_file(first, 'external')!
			send(mut editor, `s`, cmd, '')
			assert editor.status.contains('Saved 0 files.') && editor.status.contains('first.txt'), editor.status
			assert os.read_file(first)! == 'external' && os.read_file(last)! == 'cat'
			os.write_file(first, 'cat cat')!
			send(mut editor, `s`, cmd, '')
			assert editor.status == 'Saved 2 files.' && !editor.search_tab_unsaved(), editor.status
			assert os.read_file(first)! == 'dog cat' && os.read_file(last)! == 'dog'
			// Closing at the saved midpoint must preserve both directions.
			for _ in 0 .. 2 {
				editor.open_path(first.clone())!
				send(mut editor, `w`, cmd, '')
				editor.open_path(first.clone())!
				assert editor.document().text() == 'dog cat' && !editor.document().is_dirty()
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'dog dog' && editor.document().is_dirty()
				assert editor.search_tab_unsaved()
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'dog cat' && !editor.document().is_dirty()
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'cat cat' && editor.document().is_dirty()
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'dog cat' && !editor.document().is_dirty()
			}
			// A new replacement clears the live redo stack. Discarding it
			// should recover the history at the previously saved midpoint.
			for close_first in [false, true] {
				if close_first { send(mut editor, `w`, cmd, '') }
				find_project_text(mut editor, 'cat')
				assert editor.project_match_paths() == ['first.txt']
				send(mut editor, platform.key_tab, 0, '')
				send(mut editor, `a`, cmd, '')
				send(mut editor, 0, 0, 'fox')
				send(mut editor, platform.key_enter, cmd, '')
				if close_first {
					// Move the cached replacement before transferring it to a tab.
					send(mut editor, `1`, cmd, '')
					send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
					send(mut editor, platform.key_home, 0, '')
					send(mut editor, platform.key_f2, 0, '')
					assert editor.prompt == .rename_project_entry
					send(mut editor, 0, 0, 'moved')
					send(mut editor, platform.key_enter, 0, '')
					editor.focus_document()
					assert !os.exists(first)
					first = os.join_path(project, 'moved.txt')
					assert os.read_file(first)! == 'dog cat'
				}
				editor.open_path(first.clone())!
				assert editor.document().text() == 'dog fox'
				send(mut editor, `w`, cmd, '')
				assert editor.prompt == .confirm_discard
				send(mut editor, `d`, 0, '')
				editor.open_path(first.clone())!
				assert editor.document().text() == 'dog cat' && !editor.document().is_dirty()
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'dog dog' && editor.document().is_dirty()
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'dog cat' && !editor.document().is_dirty()
			}
			find_project_text(mut editor, 'unrelated')
			editor.open_path(first.clone())!
			// Save before the first replacement, with both edits on the redo stack.
			send(mut editor, `z`, cmd, '')
			send(mut editor, `s`, cmd, '')
			assert os.read_file(first)! == 'cat cat' && !editor.document().is_dirty()
			for _ in 0 .. 2 {
				send(mut editor, `w`, cmd, '')
				editor.open_path(first.clone())!
				assert editor.document().text() == 'cat cat' && !editor.document().is_dirty()
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'dog cat' && editor.document().is_dirty()
				assert editor.search_tab_unsaved()
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'dog dog' && editor.search_tab_unsaved()
				send(mut editor, `z`, cmd, '')
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'cat cat' && !editor.document().is_dirty()
			}
			// The current query has no rows. Saving from Search must still
			// check the redone replacement against the file on disk.
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			find_project_text(mut editor, 'unrelated')
			assert editor.project_match_paths().len == 0
			os.write_file(first, 'external')!
			send(mut editor, `s`, cmd, '')
			assert editor.status.contains('Saved 0 files.') && editor.status.contains('moved.txt'), editor.status
			assert os.read_file(first)! == 'external' && editor.search_tab_unsaved()
			os.write_file(first, 'cat cat')!
			send(mut editor, `s`, cmd, '')
			assert editor.status == 'Saved 1 file.' && !editor.search_tab_unsaved(), editor.status
			assert os.read_file(first)! == 'dog cat'
		}
	}
}

// Moving a replacement to a file tab must preserve its original disk
// baseline and its place in the batch even after the result rows disappear.
fn check_transferred_search_save(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'transferred search save')
		os.mkdir_all(project)!
		preview := os.join_path(project, 'preview.txt')
		moved := os.join_path(project, 'transferred.txt')
		os.write_file(preview, 'cat')!
		os.write_file(moved, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		os.rm(moved)!
		editor.open_path(moved.clone())!
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'cat' && !editor.document().is_dirty()
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		settle_project_search(mut editor)
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('transferred.txt'), editor.status
		assert !os.exists(moved) && os.read_file(preview)! == 'cat'
		os.write_file(moved, 'external')!
		send(mut editor, `s`, cmd, '')
		assert editor.status.contains('changed on disk') && editor.status.contains('Saved 0 files.'), editor.status
		assert os.read_file(moved)! == 'external' && os.read_file(preview)! == 'cat'
		os.write_file(moved, 'cat')!
		send(mut editor, `s`, cmd, '')
		assert editor.status == 'Saved 2 files.' && !editor.search_tab_unsaved(), editor.status
		assert os.read_file(moved)! == 'dog' && os.read_file(preview)! == 'dog'
	}
}

// Both files pass the content checks. Only the second directory refuses
// creation of the temporary file used for atomic replacement.
fn check_partial_project_save(root &string) ! {
	$if macos {
		if os.getuid() == 0 { return }
		cmd := platform.mod_super
		for shortcut in [cmd, cmd | platform.mod_alt] {
			project := os.join_path(*root, 'partial project save ' + shortcut.str())
			locked := os.join_path(project, 'locked')
			os.mkdir_all(locked)!
			first := os.join_path(project, 'open.txt')
			last := os.join_path(locked, 'preview.txt')
			os.write_file(first, 'cat')!
			os.write_file(last, 'cat')!
			mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths().len == 2
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			os.chmod(locked, 0o555)!
			send(mut editor, `s`, shortcut, '')
			os.chmod(locked, 0o755)!
			assert os.read_file(first)! == 'dog' && os.read_file(last)! == 'cat'
			assert editor.status.contains('Saved 1 file.') && editor.status.contains('preview.txt'), editor.status
			assert editor.status.contains('Cannot create a save file in ' + locked), editor.status
			assert editor.search_tab_unsaved()
			send(mut editor, `s`, shortcut, '')
			assert editor.status == 'Saved 1 file.' && !editor.search_tab_unsaved()
			assert os.read_file(last)! == 'dog'
		}
	}
}

// Closing Project Search saves the group together. Close All and Quit
// give each open file its own save decision.
fn check_project_close_decisions(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for action in ['close all', 'quit', 'open only', 'cancel', 'refresh'] {
			project := os.join_path(*root, 'project close ' + action)
			os.mkdir_all(project)!
			open := os.join_path(project, 'open.txt')
			preview := os.join_path(project, 'preview.txt')
			os.write_file(open, 'cat')!
			if action != 'open only' { os.write_file(preview, 'cat')! }
			mut editor := editorui.new_editor(editorapp.open_document(open.clone())!, platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			if action == 'refresh' {
				send(mut editor, platform.key_f5, 0, '')
				send(mut editor, `w`, cmd, '')
				assert editor.prompt == .confirm_discard
				// Idle events while deciding must not change which files Save checks.
				settle_project_search(mut editor)
				os.write_file(open, 'external')!
				send(mut editor, `s`, 0, '')
				assert editor.prompt == .confirm_discard && editor.status.contains('open.txt'), editor.status
				assert os.read_file(open)! == 'external' && os.read_file(preview)! == 'cat'
				os.write_file(open, 'cat')!
				send(mut editor, `s`, 0, '')
				assert editor.prompt == .none && !editor.document().is_dirty()
				assert os.read_file(open)! == 'dog' && os.read_file(preview)! == 'dog'
				continue
			}
			send(mut editor, `1`, cmd, '')
			if action == 'quit' {
				editor.handle_event(&platform.Event{ kind: .close })!
			} else {
				open_command_palette(mut editor, 'Close All Tabs')
				send(mut editor, platform.key_enter, 0, '')
			}
			assert editor.prompt == .confirm_discard && editor.document().text() == 'dog'
			send(mut editor, `d`, 0, '')
			if action == 'open only' {
				assert editor.prompt == .none && os.read_file(open)! == 'cat'
				continue
			}
			assert editor.prompt == .confirm_discard && editor.search_tab_unsaved()
			if action == 'cancel' {
				send(mut editor, platform.key_escape, 0, '')
				assert editor.search_tab_unsaved() && os.read_file(preview)! == 'cat'
				send(mut editor, `1`, cmd, '')
				assert editor.document().text() == 'dog' && editor.document().is_dirty()
				continue
			}
			if action == 'quit' {
				os.write_file(preview, 'external')!
				send(mut editor, `s`, 0, '')
				assert editor.running && editor.prompt == .confirm_discard
				assert editor.status.contains('changed on disk') && os.read_file(open)! == 'cat'
				os.write_file(preview, 'cat')!
			}
			send(mut editor, `s`, 0, '')
			assert os.read_file(open)! == 'cat'
			assert os.read_file(preview)! == 'dog'
			assert editor.running == (action != 'quit') && editor.prompt == .none
		}
	}
}

// Changing the search root changes result labels, but each unsaved
// replacement still belongs to the original file.
fn check_project_replace_scope(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project replacement scope')
		folder := os.join_path(project, 'src')
		os.mkdir_all(folder)!
		outer := os.join_path(project, 'note.txt')
		inner := os.join_path(folder, 'note.txt')
		marker := os.join_path(folder, 'marker.txt')
		os.write_file(outer, 'cat outside')!
		os.write_file(inner, 'cat inside')!
		os.write_file(marker, '')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 2
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		// The outer edit stays outside the folder, but its old disk text
		// must not reappear through a new name inside it.
		os.link(outer, os.join_path(folder, 'alias.txt'))!
		editor.open_path(marker.clone())!
		reveal_active_project_file(mut editor)
		send(mut editor, `f`, cmd | platform.mod_alt | platform.mod_shift, '')
		send(mut editor, 0, 0, 'cat outside')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0, editor.project_match_paths().join(', ')
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'dog inside')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['note.txt']
		editor.frame()!
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, `a`, cmd, '')
		send(mut editor, 0, 0, 'fox inside')
		send(mut editor, platform.key_enter, cmd, '')
		editor.open_path(outer.clone())!
		assert editor.document().text() == 'dog outside' && editor.document().is_dirty()
		find_project_text(mut editor, 'fox')
		assert editor.project_match_paths() == ['src/note.txt']
		open_project_match(mut editor)
		assert editor.document().text() == 'fox inside' && editor.document().selected_text() == 'fox'
		assert os.read_file(outer)! == 'cat outside' && os.read_file(inner)! == 'cat inside'
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert os.read_file(outer)! == 'dog outside' && os.read_file(inner)! == 'fox inside'
	}
}

fn check_capped_search_alias_edits(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'capped search alias edits')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'source.txt')
		os.write_file(path, 'original cat')!
		os.link(path, os.join_path(project, 'alias.txt'))!
		os.write_file(os.join_path(project, 'other.txt'), 'cat\n'.repeat(99))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 100
		select_project_match_in(mut editor, 'source.txt', 0)
		send(mut editor, `2`, platform.mod_super, '')
		send(mut editor, 0, 0, 'cat cat ')
		settle_project_search(mut editor)
		// Open tabs take priority over cached disk matches, just as on F5.
		grown := editor.project_match_paths()
		assert grown.len == 100
		assert grown.filter(it == 'source.txt').len == 3
		assert grown.filter(it == 'other.txt').len == 97
		send(mut editor, `z`, platform.mod_super, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'other.txt').len == 99
		assert editor.project_match_paths().filter(it == 'source.txt').len == 1
	}
}

fn check_capped_search_pending_replacement(root &string, replacement_index int) ! {
	$if macos {
		project := os.join_path(*root, 'capped search pending replacement ${replacement_index}')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'source.txt')
		other := os.join_path(project, 'other.txt')
		os.write_file(path, 'original cat')!
		os.link(path, os.join_path(project, 'alias.txt'))!
		os.write_file(other, 'cat\n'.repeat(99))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat')
		select_project_match_in(mut editor, 'other.txt', replacement_index)
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'kitten')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		send(mut editor, `2`, platform.mod_super, '')
		send(mut editor, 0, 0, 'cat cat ')
		settle_project_search(mut editor)
		grown := editor.project_match_paths()
		assert grown.len == 100
		assert grown.filter(it == 'source.txt').len == 3
		assert grown.filter(it == 'other.txt').len == 97
		// Resume the hidden tail without skipping the replacement row or
		// duplicating matches, then cross the cap again.
		send(mut editor, `z`, platform.mod_super, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'other.txt').len == 99
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == grown
		send(mut editor, `3`, platform.mod_super, '')
		assert editor.search_tab_unsaved()
		assert os.read_file(other)! == 'cat\n'.repeat(99)
		// The match after a late replacement is beyond the visible page.
		if replacement_index == 97 { select_project_match_in(mut editor, 'other.txt', 96) }
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(other)
		if replacement_index == 97 {
			assert editor.document().anchor == 'cat\n'.len * replacement_index
			assert editor.document().selected_text() == 'kitten'
		} else {
			assert editor.document().anchor == 'cat\nkitten\n'.len
			assert editor.document().selected_text() == 'cat'
		}
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(other)! == 'cat\n'.repeat(replacement_index) + 'kitten\n' + 'cat\n'.repeat(98 - replacement_index)
	}
}

fn check_capped_adjacent_replacements(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'capped adjacent replacements')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'source.txt')
		other := os.join_path(project, 'other.txt')
		os.write_file(path, 'original cat')!
		os.link(path, os.join_path(project, 'alias.txt'))!
		os.write_file(other, 'catcatcat\n' + 'cat\n'.repeat(96))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		// Two deletions and a replacement containing the query all start at byte zero.
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, 0, 0, 'catcat')
		send(mut editor, platform.key_enter, 0, '')
		select_project_match_in(mut editor, 'other.txt', 2)
		send(mut editor, `2`, cmd, '')
		send(mut editor, 0, 0, 'cat cat ')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'other.txt').len == 97
		send(mut editor, `3`, cmd, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(other)
		assert editor.document().selected_text() == 'catcat'
		send(mut editor, `s`, cmd, '')
		assert os.read_file(other)! == 'catcat\n' + 'cat\n'.repeat(96)
	}
}

fn check_capped_replacement_excerpt(root &string, multiline bool) ! {
	$if macos {
		project := os.join_path(*root, 'capped replacement excerpt ${multiline}')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'source.txt')
		other := os.join_path(project, 'other.txt')
		os.write_file(path, 'original cat')!
		os.link(path, os.join_path(project, 'alias.txt'))!
		os.write_file(other, 'catcatcat\ncatcat\n' + 'cat\n'.repeat(94))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		if multiline {
			send(mut editor, `x`, cmd | platform.mod_alt, '')
			settle_project_search(mut editor)
		}
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, if multiline { r'π\ncatcat' } else { 'catcat' })
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `g`, cmd, '')
		send(mut editor, `g`, cmd, '')
		send(mut editor, platform.key_enter, 0, '')
		// The second edited line now matches the first line’s original excerpt.
		select_project_match_in(mut editor, 'other.txt', 1)
		send(mut editor, `2`, cmd, '')
		send(mut editor, 0, 0, 'cat cat ')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'other.txt').len == 97
		send(mut editor, `3`, cmd, '')
		open_project_match(mut editor)
		prefix := if multiline { 'π\n' } else { '' }
		assert editor.document().text() == prefix + 'catcatcatcat\n' + prefix + 'catcatcat\n' + 'cat\n'.repeat(94)
		assert editor.document().anchor == prefix.len + 'catcat'.len
		if multiline { assert editor.cursor_position_label() == '2:10 (3 characters)' }
		assert editor.document().selected_text() == 'cat'
	}
}

fn check_capped_search_joined_lines(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'capped search joined lines')
		os.mkdir_all(project.clone())!
		source := os.join_path(project, 'source.txt')
		other := os.join_path(project, 'other.txt')
		os.write_file(source, 'original cat\nπ')!
		os.link(source, os.join_path(project, 'alias.txt'))!
		os.write_file(other, '猫cat\r\nπcat\r\nπ\r\n' + 'cat\r\nπ\r\n'.repeat(97))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat\nπ')
		assert editor.project_match_paths().len == 100
		cmd := platform.mod_super
		// Deleting the first match joins two lines. The next match now
		// starts at the deleted result's offset, just after the UTF-8 prefix.
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `2`, cmd, '')
		send(mut editor, 0, 0, 'cat\nπ cat\nπ ')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'other.txt').len == 97
		send(mut editor, `3`, cmd, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(other)
		assert editor.document().anchor == '猫'.len
		assert editor.document().selected_text() == 'cat\nπ'
		assert editor.cursor_position_label() == '2:2 (2 lines, 5 characters)'
		send(mut editor, `s`, cmd, '')
		assert os.read_file(other)! == '猫' + 'cat\r\nπ\r\n'.repeat(98)
	}
}

fn check_capped_search_multiple_files(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'capped replacements in separate files')
		os.mkdir_all(project.clone())!
		source := os.join_path(project, 'source.txt')
		first := os.join_path(project, 'a.txt')
		second := os.join_path(project, 'b.txt')
		os.write_file(source, 'original cat')!
		os.link(source, os.join_path(project, 'alias.txt'))!
		os.write_file(first, 'cat\n'.repeat(96))!
		os.write_file(second, 'cat cat cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		send(mut editor, 0, 0, 'draft ')
		find_project_text(mut editor, 'cat')
		select_project_match_in(mut editor, 'a.txt', 95)
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'kitten')
		// Replace across the file boundary, leaving the next match in b.txt selected.
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `2`, cmd, '')
		send(mut editor, 0, 0, 'cat cat cat ')
		settle_project_search(mut editor)
		capped := editor.project_match_paths()
		assert capped.len == 100
		assert capped.filter(it == 'source.txt').len == 4
		assert capped.filter(it == 'b.txt').len == 1
		// The selected match returns only after the earlier file finishes.
		send(mut editor, `z`, cmd, '')
		// Save All can run before the next idle event rescans the source tab.
		os.write_file(second, 'external')!
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('b.txt'), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		assert os.read_file(source)! == 'original cat'
		assert os.read_file(first)! == 'cat\n'.repeat(96)
		assert os.read_file(second)! == 'external'
		os.write_file(second, 'cat cat cat')!
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'a.txt').len == 96
		assert editor.project_match_paths().filter(it == 'b.txt').len == 3
		send(mut editor, `3`, cmd, '')
		assert os.read_file(first)! == 'cat\n'.repeat(96)
		assert os.read_file(second)! == 'cat cat cat'
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(second)
		assert editor.document().anchor == 'kitten '.len
		assert editor.document().selected_text() == 'cat'
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert os.read_file(first)! == 'cat\n'.repeat(95) + 'kitten\n'
		assert os.read_file(second)! == 'kitten cat cat'
	}
}

fn check_search_alias_history(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search alias history')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'source.txt')
		os.write_file(path, 'first cat\nsecond cat')!
		os.link(path, os.join_path(project, 'alias.txt'))!
		os.write_file(os.join_path(project, 'other.txt'), 'cat')!
		services := platform.HostServices{
			set_title: fn (_ string) {}
			set_clipboard: fn (_ string) bool { return true }
			clipboard_text: fn () ?string { return 'cat '.to_owned() }
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.hosted(760, 429, services)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(path.clone())!
		find_project_text(mut editor, 'cat')
		clean := editor.project_match_paths()
		assert clean == ['alias.txt', 'alias.txt', 'other.txt', 'source.txt', 'source.txt']
		select_project_match_in(mut editor, 'source.txt', 1)
		send(mut editor, `2`, platform.mod_super, '')
		send(mut editor, 0, 0, 'cat ')
		settle_project_search(mut editor)
		dirty := editor.project_match_paths()
		assert dirty == ['other.txt', 'source.txt', 'source.txt', 'source.txt']
		// The tab stays dirty while a second match appears and disappears.
		send(mut editor, 0, 0, 'cat ')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['other.txt', 'source.txt', 'source.txt', 'source.txt', 'source.txt']
		for _ in 0 .. 4 { send(mut editor, platform.key_backspace, 0, '') }
		settle_project_search(mut editor)
		assert editor.project_match_paths() == dirty
		// Restore the saved bytes without invoking Undo.
		for _ in 0 .. 4 { send(mut editor, platform.key_backspace, 0, '') }
		settle_project_search(mut editor)
		assert editor.project_match_paths() == clean
		send(mut editor, `v`, platform.mod_super, '')
		reply := editor.window.poll(0)!
		assert reply.kind == .clipboard
		editor.handle_event(&reply)!
		settle_project_search(mut editor)
		assert editor.project_match_paths() == dirty
		send(mut editor, `z`, platform.mod_super, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == clean
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == dirty
		send(mut editor, `3`, platform.mod_super, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(path)
		assert editor.document().anchor == 'cat first cat\nsecond '.len
	}
}

fn check_discarded_search_alias(root &string) ! {
	$if macos {
		for action in ['close', 'reload'] {
			project := os.join_path(*root, 'discard search alias ' + action)
			os.mkdir_all(project.clone())!
			path := os.join_path(project, 'source.txt')
			os.write_file(path, 'first cat\nsecond cat')!
			os.link(path, os.join_path(project, 'alias.txt'))!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(path.clone())!
			send(mut editor, 0, 0, 'cat ')
			find_project_text(mut editor, 'cat')
			before := editor.project_match_paths()
			assert before == ['source.txt', 'source.txt', 'source.txt']
			select_project_match_in(mut editor, 'source.txt', 2)
			send(mut editor, `2`, platform.mod_super, '')
			for cancel in [true, false] {
				if action == 'close' {
					send(mut editor, `w`, platform.mod_super, '')
					assert editor.prompt == .confirm_discard
				} else {
					send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
					assert editor.prompt == .confirm_reload
				}
				if cancel {
					send(mut editor, platform.key_escape, 0, '')
					settle_project_search(mut editor)
					assert editor.project_match_paths() == before
				} else {
					send(mut editor, if action == 'close' { `d` } else { `r` }, 0, '')
				}
			}
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['alias.txt', 'alias.txt', 'source.txt', 'source.txt']
			if action == 'reload' { send(mut editor, `3`, platform.mod_super, '') }
			open_project_match(mut editor)
			assert editor.document().path == os.real_path(path)
			assert editor.document().anchor == 'first cat\nsecond '.len
		}
	}
}

fn check_saved_search_replacement_alias(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'saved search replacement alias')
		os.mkdir_all(project.clone())!
		path := os.join_path(project, 'a.txt')
		alias := os.join_path(project, 'b.txt')
		os.write_file(path, 'cat')!
		os.link(path, alias)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.search_tab_unsaved() && editor.project_match_paths().len == 0
		send(mut editor, `s`, platform.mod_super, '')
		settle_project_search(mut editor)
		assert os.read_file(path)! == 'dog' && os.read_file(alias)! == 'cat'
		assert editor.project_match_paths() == ['b.txt']
	}
}

fn check_project_replacement_alias(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project replacement alias')
		os.mkdir_all(project)!
		path := os.join_path(project, 'a.txt')
		alias := os.join_path(project, 'b.txt')
		os.write_file(path, 'cat')!
		os.link(path, alias)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['a.txt', 'b.txt']
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		// The alias still has a result for the old disk text. Reject it
		// without taking the edited document out of the search tab.
		select_project_match_in(mut editor, 'b.txt', 0)
		open_project_match(mut editor)
		assert editor.status.contains('match changed') && editor.search_tab_unsaved(), editor.status
		// A new query must not offer that stale disk match again.
		send(mut editor, `1`, cmd, '')
		find_project_text(mut editor, 'dog')
		assert editor.project_match_paths() == ['a.txt']
		send(mut editor, `1`, cmd, '')
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 0, editor.project_match_paths().join(', ')
		editor.open_path(alias.clone())!
		assert editor.document().path == os.real_path(path)
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'cat' && !editor.document().is_dirty()
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'dog' && editor.document().is_dirty()
		assert os.read_file(alias)! == 'cat'
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 0, editor.project_match_paths().join(', ')
		// Filtering out the open tab must not restore the stale disk match.
		send(mut editor, `j`, cmd | platform.mod_shift, '')
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, 0, 0, 'b.txt')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0, editor.project_match_paths().join(', ')
		// A new file at the old alias must be searched independently.
		os.rm(alias)!
		os.write_file(alias, 'cat again')!
		send(mut editor, `1`, cmd, '')
		find_project_text(mut editor, 'again')
		assert editor.project_match_paths() == ['b.txt']
		os.rm(alias)!
		os.link(path, alias)!

		// A batch can edit both names before either is opened. Opening one
		// must not hide the other's independent replacement transaction.
		mut batch := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		batch.open_path(project.clone())!
		find_project_text(mut batch, 'cat')
		send(mut batch, `h`, cmd | platform.mod_shift, '')
		send(mut batch, 0, 0, 'fox')
		send(mut batch, platform.key_enter, cmd, '')
		send(mut batch, `1`, cmd, '')
		find_project_text(mut batch, 'fox')
		assert batch.project_match_paths() == ['a.txt', 'b.txt']
		batch.open_path(alias.clone())!
		assert batch.document().path == os.real_path(alias) && batch.document().text() == 'fox'
		send(mut batch, `z`, cmd, '')
		assert batch.document().text() == 'cat'
		batch.open_path(path.clone())!
		assert batch.document().path == os.real_path(path) && batch.document().text() == 'fox'
	}
}

// Reopening one hard link must leave the other's unsaved search replacement
// reachable. Each save scenario needs a fresh pair because saving splits it.
fn check_reopened_project_replacements(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for action in ['undo', 'save', 'save all', 'permissions', 'search conflict', 'tab conflict', 'shared conflict',
			'partial external', 'partial edit', 'partial undo', 'partial undo pending', 'partial undo conflict'] {
			partial := action.starts_with('partial ')
			if partial && os.getuid() == 0 { continue }
			project := os.join_path(*root, 'reopened replacements ' + action)
			folder := if partial { os.join_path(project, 'pending') } else { project.clone() }
			os.mkdir_all(folder.clone())!
			path := os.join_path(folder, 'a.txt')
			alias := os.join_path(project, 'b.txt')
			os.write_file(path, 'cat')!
			os.link(path, alias)!
			mut history := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			history.open_path(project.clone())!
			for file in [path.clone(), alias.clone()] {
				history.open_path(file.clone())!
				send(mut history, `w`, cmd, '')
			}
			find_project_text(mut history, 'cat')
			send(mut history, `h`, cmd | platform.mod_shift, '')
			send(mut history, 0, 0, 'fox')
			send(mut history, platform.key_enter, cmd, '')
			send(mut history, `1`, cmd, '')
			send(mut history, `t`, cmd | platform.mod_shift, '')
			assert history.document().path == os.real_path(alias)
			assert history.document().text() == 'fox' && history.document().is_dirty()
			if action !in ['undo', 'save'] {
				// Distinguish the live tab's edit from the pending search edit.
				send(mut history, `a`, cmd, '')
				send(mut history, 0, 0, 'owl')
				if partial {
					// Both files pass the initial checks. Only the pending file's
					// directory blocks creation of the temporary save file.
					os.chmod(folder.clone(), 0o555)!
					send(mut history, `s`, cmd | platform.mod_alt, '')
					os.chmod(folder.clone(), 0o755)!
					assert history.status.contains('Saved 1 file.') && history.status.contains('a.txt'), history.status
					assert history.status.contains('Cannot create a save file in ' + folder), history.status
					assert history.prompt == .project_search && history.search_tab_unsaved()
					assert os.read_file(alias)! == 'owl' && os.read_file(path)! == 'cat'
					history.open_path(alias.clone())!
					assert history.document().text() == 'owl' && !history.document().is_dirty()
					if action in ['partial undo pending', 'partial undo conflict'] {
						check_undo_pending_replacement(mut history, &path, &alias, action == 'partial undo conflict')!
						continue
					}
				}
				if action in ['partial edit', 'partial undo'] {
					// A new edit makes the previously saved tab part of the retry.
					send(mut history, `a`, cmd, '')
					send(mut history, 0, 0, 'hare')
					assert history.document().is_dirty() && os.read_file(alias)! == 'owl'
					if action == 'partial undo' {
						send(mut history, `z`, cmd, '')
						assert history.document().text() == 'owl' && !history.document().is_dirty()
						assert history.search_tab_unsaved()
					}
				} else if action == 'partial external' {
					// Both paths change after the partial save. Only the pending
					// file should block retry, and the clean tab must not overwrite disk.
					os.write_file(alias, 'external tab')!
					os.write_file(path, 'external search')!
					send(mut history, `s`, cmd | platform.mod_alt, '')
					assert history.status.contains('Saved 0 files.'), history.status
					assert history.status.contains('a.txt') && history.status.contains('changed on disk'), history.status
					assert history.prompt == .project_search && history.search_tab_unsaved()
					assert os.read_file(alias)! == 'external tab' && os.read_file(path)! == 'external search'
					os.write_file(path, 'cat')!
					history.open_path(alias.clone())!
				} else if action == 'permissions' {
					// Permissions are shared. Changing a.txt also blocks saving b.txt.
					os.chmod(path, 0o444)!
					check_reopened_save_failure(mut history, &alias, 'b.txt', 'read-only')!
					assert os.read_file(path)! == 'cat' && os.read_file(alias)! == 'cat'
					os.chmod(alias, 0o644)!
				} else if action != 'save all' {
					tab_conflict := action == 'tab conflict'
					changed := if tab_conflict { alias.clone() } else { path.clone() }
					other := if tab_conflict { path.clone() } else { alias.clone() }
					if action == 'shared conflict' {
						// An in-place write changes both names. Fix just the tab
						// and retry while the search buffer still conflicts.
						os.write_file(path, 'external')!
						check_reopened_save_failure(mut history, &alias, 'b.txt', 'changed on disk')!
						assert os.read_file(path)! == 'external' && os.read_file(alias)! == 'external'
						os.rm(alias)!
						os.write_file(alias, 'cat')!
					} else {
						os.rm(changed.clone())!
						os.write_file(changed.clone(), 'external')!
					}
					check_reopened_save_failure(mut history, &alias, os.file_name(changed.clone()),
						'changed on disk')!
					assert os.read_file(other.clone())! == 'cat' && os.read_file(changed.clone())! == 'external'
					os.rm(changed.clone())!
					os.link(other, changed)!
				}
				send(mut history, `s`, cmd | platform.mod_alt, '')
				expected := match action {
					'partial external', 'partial undo' { 'Saved 1 file.' }
					else { 'Saved 2 files.' }
				}
				assert history.status == expected, history.status
				assert history.document().path == os.real_path(alias)
				assert !history.document().is_dirty() && !history.search_tab_unsaved()
				expected_alias := match action {
					'partial external' { 'external tab' }
					'partial edit' { 'hare' }
					else { 'owl' }
				}
				assert os.read_file(alias)! == expected_alias && os.read_file(path)! == 'fox'
				if action == 'partial edit' {
					send(mut history, `z`, cmd, '')
					assert history.document().text() == 'owl' && history.document().is_dirty()
					send(mut history, `z`, cmd | platform.mod_shift, '')
					assert history.document().text() == 'hare' && !history.document().is_dirty()
				} else if action == 'partial undo' {
					// Saving the search buffer must leave the clean tab's redo intact.
					send(mut history, `z`, cmd | platform.mod_shift, '')
					assert history.document().text() == 'hare' && history.document().is_dirty()
					assert os.read_file(alias)! == 'owl'
					send(mut history, `z`, cmd, '')
					assert history.document().text() == 'owl' && !history.document().is_dirty()
				}
				send(mut history, `t`, cmd | platform.mod_shift, '')
				assert history.document().path == os.real_path(path)
				assert history.document().text() == 'fox' && !history.document().is_dirty()
				continue
			}
			if action == 'save' {
				// Atomic save splits the hard links. The pending replacement
				// must keep the other file's original disk baseline.
				send(mut history, `s`, cmd, '')
				assert !history.document().is_dirty() && history.search_tab_unsaved()
				assert os.read_file(alias)! == 'fox'
			} else {
				send(mut history, `z`, cmd, '')
				assert history.document().text() == 'cat' && !history.document().is_dirty()
				assert os.read_file(alias)! == 'cat'
			}
			assert os.read_file(path)! == 'cat'
			send(mut history, `t`, cmd | platform.mod_shift, '')
			assert history.document().path == os.real_path(path)
			assert history.document().text() == 'fox' && history.document().is_dirty()
			send(mut history, `z`, cmd, '')
			assert history.document().text() == 'cat' && !history.document().is_dirty()
			assert !history.search_tab_unsaved()
			if action == 'save' {
				send(mut history, `a`, cmd, '')
				send(mut history, 0, 0, 'owl')
				send(mut history, `s`, cmd, '')
				assert !history.document().is_dirty()
				assert os.read_file(path)! == 'owl' && os.read_file(alias)! == 'fox'
			}
		}
	}
}

// Undoing the last pending replacement leaves nothing to save. A no-op
// Save All must preserve the replacement's redo history in the reopened tab.
fn check_undo_pending_replacement(mut editor editorui.Editor, pending &string, saved &string, undo_conflict bool) ! {
	$if macos {
		cmd := platform.mod_super
		send(mut editor, `t`, cmd | platform.mod_shift, '')
		assert editor.document().path == os.real_path(pending.clone())
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'cat' && !editor.document().is_dirty()
		assert !editor.search_tab_unsaved()

		// An external edit while the tab is clean must survive Save All.
		// Redo must still compare against the original disk contents.
		os.write_file(*pending, 'external')!
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status == 'No unsaved files.', editor.status
		assert os.read_file(*pending)! == 'external' && os.read_file(*saved)! == 'owl'

		send(mut editor, `z`, cmd | platform.mod_shift, '')
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.'), editor.status
		assert editor.status.contains('a.txt') && editor.status.contains('changed on disk'), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'external' && os.read_file(*saved)! == 'owl'

		editor.open_path(pending.clone())!
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		if undo_conflict {
			// Undo removes the conflict from the batch without resolving it on disk.
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'cat' && !editor.document().is_dirty()
			assert !editor.search_tab_unsaved()
			editor.open_path(saved.clone())!
			send(mut editor, `a`, cmd, '')
			send(mut editor, 0, 0, 'hare')
			send(mut editor, `s`, cmd | platform.mod_alt, '')
			assert editor.status == 'Saved 1 file.', editor.status
			assert !editor.document().is_dirty() && !editor.search_tab_unsaved()
			assert os.read_file(*saved)! == 'hare' && os.read_file(*pending)! == 'external'

			editor.open_path(pending.clone())!
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			assert editor.document().text() == 'fox' && editor.document().is_dirty()
			send(mut editor, `s`, cmd | platform.mod_alt, '')
			assert editor.status.contains('Saved 0 files.') && editor.status.contains('changed on disk'), editor.status
			assert editor.prompt == .project_search && editor.search_tab_unsaved()
			assert os.read_file(*saved)! == 'hare' && os.read_file(*pending)! == 'external'
			check_reload_search_conflict(mut editor, pending, saved)!
			return
		}
		os.write_file(*pending, 'cat')!
		send(mut editor, `s`, cmd | platform.mod_alt, '')
		assert editor.status == 'Saved 1 file.', editor.status
		assert !editor.document().is_dirty() && !editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'fox' && os.read_file(*saved)! == 'owl'
	}
}

fn check_reload_search_conflict(mut editor editorui.Editor, pending &string, saved &string) ! {
	$if macos {
		editor.open_path(pending.clone())!
		reload := platform.mod_control | platform.mod_shift
		send(mut editor, `r`, reload, '')
		assert editor.prompt == .confirm_reload
		send(mut editor, platform.key_escape, 0, '')
		assert editor.prompt == .none && editor.document().text() == 'fox'
		assert editor.document().is_dirty() && editor.search_tab_unsaved()

		send(mut editor, `r`, reload, '')
		send(mut editor, `r`, 0, '')
		assert editor.prompt == .none && editor.document().text() == 'external'
		assert !editor.document().is_dirty() && !editor.search_tab_unsaved()

		// Reload sets the new save point but keeps the local replacement undoable.
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		assert editor.search_tab_unsaved()
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'external' && !editor.document().is_dirty()
		assert !editor.search_tab_unsaved()
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.status == 'No unsaved files.', editor.status
		assert os.read_file(*pending)! == 'external' && os.read_file(*saved)! == 'hare'

		// Undo restores the replacement, but the reloaded bytes remain the
		// save baseline. Even the original search text is now an external edit.
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		os.write_file(*pending, 'cat')!
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('changed on disk'), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'cat' && os.read_file(*saved)! == 'hare'

		editor.open_path(pending.clone())!
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		os.write_file(*pending, 'external')!
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.status == 'Saved 1 file.', editor.status
		assert !editor.document().is_dirty() && !editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'fox' && os.read_file(*saved)! == 'hare'

		// The retry moved the save point to the replacement. Redo must still
		// reach the reloaded text, now as an unsaved change in both views.
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'external' && editor.document().is_dirty()
		assert editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'fox' && os.read_file(*saved)! == 'hare'
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'fox' && !editor.document().is_dirty()
		assert !editor.search_tab_unsaved()
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.status == 'No unsaved files.', editor.status
		assert os.read_file(*pending)! == 'fox' && os.read_file(*saved)! == 'hare'

		check_search_save_retries(mut editor, pending, saved)!
	}
}

fn check_search_save_retries(mut editor editorui.Editor, pending &string, saved &string) ! {
	$if macos {
		// Save All focuses Project Search on conflict. Retry there with Cmd+S
		// to save the reloaded text while the file tab stays in the background.
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'external' && editor.document().is_dirty()
		os.write_file(*pending, 'another edit')!
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		assert editor.status.contains('Saved 0 files.') && editor.status.contains('changed on disk'), editor.status

		// Change the failure reason so a stale Save All message cannot pass
		// the Cmd+S checks. Restoring permissions leaves the edit unresolved.
		os.chmod(pending.clone(), 0o444)!
		check_search_retry_failure(mut editor, 'read-only')
		os.chmod(pending.clone(), 0o644)!
		assert os.read_file(*pending)! == 'another edit' && os.read_file(*saved)! == 'hare'
		check_search_retry_failure(mut editor, 'changed on disk')
		assert os.read_file(*pending)! == 'another edit'

		// A missing file must stay missing. Recreating it with different
		// contents must still trigger the original disk comparison.
		os.rm(pending.clone())!
		check_search_retry_failure(mut editor, 'no longer readable')
		assert !os.exists(*pending) && os.read_file(*saved)! == 'hare'

		os.mkdir(pending.clone())!
		check_search_retry_failure(mut editor, 'not a regular file')
		assert os.is_dir(*pending)
		os.rmdir(pending.clone())!

		// Matching the saved bytes does not make a symlink a valid destination.
		target := pending.clone() + '.target'
		os.write_file(target, 'fox')!
		os.symlink(target, pending.clone())!
		check_search_retry_failure(mut editor, 'symbolic links')
		assert os.is_link(*pending) && os.real_path(pending.clone()) == os.real_path(target)
		assert os.read_file(target)! == 'fox'
		os.rm(pending.clone())!

		os.write_file(*pending, 'recreated')!
		check_search_retry_failure(mut editor, 'changed on disk')
		assert os.read_file(*pending)! == 'recreated' && os.read_file(*saved)! == 'hare'
		// Restoring the saved bytes through a hard link allows the retry.
		// The atomic save must split the two names again.
		os.rm(pending.clone())!
		os.link(target, pending.clone())!
		send(mut editor, `s`, platform.mod_super, '')
		assert editor.status == 'Saved 1 file.', editor.status
		assert editor.prompt == .project_search && !editor.search_tab_unsaved()
		assert os.read_file(*pending)! == 'external' && os.read_file(*saved)! == 'hare'
		assert os.read_file(target)! == 'fox'
		editor.open_path(pending.clone())!
		assert editor.document().text() == 'external' && !editor.document().is_dirty()

		find_project_text(mut editor, 'external')
		assert editor.project_match_paths() == ['pending/a.txt']
		editor.open_path(pending.clone())!
		find_project_text(mut editor, 'fox')
		assert (editor.search_tab_title() or { '' }) == 'fox'
		// The target was created after the search tab collected its file list.
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['pending/a.txt.target']

		// The replace row is still open. Edit only the newly discovered file.
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, 'lynx')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert editor.search_tab_unsaved() && os.read_file(target)! == 'fox'
		send(mut editor, `s`, platform.mod_super, '')
		assert editor.status == 'Saved 1 file.', editor.status
		assert !editor.search_tab_unsaved() && os.read_file(target)! == 'lynx'
		assert os.read_file(*pending)! == 'external' && os.read_file(*saved)! == 'hare'

		// The original tab must still undo its own Reload independently.
		editor.open_path(pending.clone())!
		assert editor.document().text() == 'external' && !editor.document().is_dirty()
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		assert !editor.search_tab_unsaved() && os.read_file(target)! == 'lynx'
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'external' && !editor.document().is_dirty()

		// Opening the saved search result must retain its replacement transaction.
		editor.open_path(target.clone())!
		assert editor.document().text() == 'lynx' && !editor.document().is_dirty()
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'fox' && editor.document().is_dirty()
		assert editor.search_tab_unsaved() && os.read_file(target)! == 'lynx'
		send(mut editor, `z`, platform.mod_super | platform.mod_shift, '')
		assert editor.document().text() == 'lynx' && !editor.document().is_dirty()
		assert !editor.search_tab_unsaved() && os.read_file(*pending)! == 'external'
	}
}

fn check_search_retry_failure(mut editor editorui.Editor, reason string) {
	$if macos {
		send(mut editor, `s`, platform.mod_super, '')
		assert editor.status.contains('Saved 0 files.') && editor.status.contains(reason), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
	}
}

fn check_reopened_save_failure(mut editor editorui.Editor, alias &string, filename string, reason string) ! {
	$if macos {
		send(mut editor, `s`, platform.mod_super | platform.mod_alt, '')
		assert editor.status.contains('Saved 0 files.'), editor.status
		assert editor.status.contains(filename) && editor.status.contains(reason), editor.status
		assert editor.prompt == .project_search && editor.search_tab_unsaved()
		editor.open_path(alias.clone())!
		assert editor.document().text() == 'owl' && editor.document().is_dirty()
	}
}

fn mark_read_only_search_result(mut editor editorui.Editor) {
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().read_only && editor.document().bookmark_rows() == [0]
}

fn check_latest_replacement_location(mut editor editorui.Editor) {
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })
	open_command_palette(mut editor, 'Go to Previous Change')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == 4
}

fn check_saved_replacement_undo(mut editor editorui.Editor, path &string) ! {
	cmd := platform.mod_super
	assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
	assert editor.document().disk_status() == .current
	send(mut editor, `z`, cmd, '')
	assert editor.document().text() == 'dog cat' && editor.document().is_dirty()
	send(mut editor, `z`, cmd, '')
	assert editor.document().text() == 'cat cat' && os.read_file(*path)! == 'dog dog'
}

fn check_move_out_of_search_folder(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for folder in [false, true] {
			project := os.join_path(*root, 'move out of search folder ' + folder.str())
			scope := os.join_path(project, 'src')
			relative := if folder { 'a/note.txt' } else { 'a.txt' }
			source := os.join_path(scope, relative)
			target := os.join_path(project, relative)
			kept := os.join_path(scope, 'keep.txt')
			os.mkdir_all(os.dir(source))!
			os.write_file(source, 'cat')!
			os.write_file(kept, 'cat cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			search_first_project_folder(mut editor)!
			send(mut editor, 0, 0, 'cat')
			settle_project_search(mut editor)
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.project_match_paths() == [relative, 'keep.txt', 'keep.txt']
			if !folder { send(mut editor, `s`, cmd, '') }
			send(mut editor, `1`, cmd, '')
			send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
			send(mut editor, platform.key_home, 0, '')
			send(mut editor, platform.key_right, 0, '')
			send(mut editor, platform.key_home, 0, '')
			send(mut editor, platform.key_down, 0, '')
			open_command_palette(mut editor, 'Move Project Entry')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .move_project_entry
			send(mut editor, 0, 0, if folder { 'a' } else { 'a.txt' })
			send(mut editor, platform.key_enter, 0, '')
			assert os.exists(target) && !os.exists(source), editor.status
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['keep.txt', 'keep.txt']
			editor.focus_document()
			send(mut editor, `2`, cmd, '')
			if folder {
				assert editor.search_tab_unsaved()
				send(mut editor, `s`, cmd, '')
			}
			assert os.read_file(target)! == 'dog' && os.read_file(kept)! == 'dog dog'
			open_project_match(mut editor)
			assert editor.document().path == os.real_path(kept)
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'cat cat' && editor.document().is_dirty()
			editor.open_path(target.clone())!
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'cat' && editor.document().is_dirty()
		}
	}
}

fn check_filtered_folder_rename(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'filtered folder rename')
		os.mkdir_all(os.join_path(project, 'src'))!
		for name in ['keep.txt', 'skip.txt', 'before.md', 'after.md'] {
			os.write_file(os.join_path(project, 'src', name), 'needle')!
		}
		os.write_file(os.join_path(project, 'src', 'empty.txt'), '')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'needle')
		send(mut editor, `j`, cmd | platform.mod_shift, '')
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, 0, 0, '*.txt, src/before.md, dst/after.md')
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, 0, 0, 'dst/skip.txt')
		settle_project_search(mut editor)
		before := ['src/before.md', 'src/keep.txt', 'src/skip.txt']
		after := ['dst/after.md', 'dst/keep.txt']
		assert editor.project_match_paths() == before
		send(mut editor, `1`, cmd, '')
		send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, platform.key_home, 0, '')
		send(mut editor, platform.key_f2, 0, '')
		assert editor.prompt == .rename_project_entry
		send(mut editor, 0, 0, 'dst')
		send(mut editor, platform.key_enter, 0, '')
		assert os.is_dir(os.join_path(project, 'dst')), editor.status
		settle_project_search(mut editor)
		assert editor.project_match_paths() == after
		send(mut editor, `z`, cmd, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == before
		send(mut editor, `z`, cmd | platform.mod_shift, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == after
		// A new source folder can reuse both a matching and a nonmatching
		// path. The next move's scan must visit both independently.
		os.mkdir_all(os.join_path(project, 'src'))!
		os.write_file(os.join_path(project, 'src', 'keep.txt'), 'needle needle')!
		os.write_file(os.join_path(project, 'src', 'empty.txt'), 'needle')!
		send(mut editor, platform.key_f2, 0, '')
		assert editor.prompt == .rename_project_entry
		send(mut editor, 0, 0, 'third')
		send(mut editor, platform.key_enter, 0, '')
		assert os.is_dir(os.join_path(project, 'third')), editor.status
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['src/empty.txt', 'src/keep.txt', 'src/keep.txt',
			'third/keep.txt', 'third/skip.txt']
	}
}

fn check_search_folder_duplicate(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search folder duplicate')
		source := os.join_path(project, 'src')
		copy := os.join_path(project, 'src copy')
		os.mkdir_all(source.clone())!
		os.mkdir_all(copy.clone())!
		os.write_file(os.join_path(source, 'note.txt'), 'cat then cat')!
		os.write_file(os.join_path(copy, 'note.txt'), 'none')!
		os.write_file(os.join_path(copy, 'old.txt'), 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['src/note.txt', 'src/note.txt', 'src copy/old.txt']
		select_project_match_in(mut editor, 'src/note.txt', 1)
		send(mut editor, `1`, platform.mod_super, '')
		send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, platform.key_home, 0, '')
		// Reuse a destination whose previously scanned files have changed.
		os.rmdir_all(copy.clone())!
		send(mut editor, `d`, platform.mod_super, '')
		wait_for_project_duplicate(mut editor)!
		assert editor.prompt == .rename_project_entry, editor.status
		send(mut editor, platform.key_escape, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['src/note.txt', 'src/note.txt', 'src copy/note.txt', 'src copy/note.txt']
		editor.focus_document()
		send(mut editor, `2`, platform.mod_super, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(os.join_path(source, 'note.txt'))
		assert editor.document().anchor == 'cat then '.len
	}
}

fn check_move_into_search_folder(root &string) ! {
	$if macos {
		for state in ['disk', 'folder', 'search root', 'unsaved', 'unsaved removal', 'search edit'] {
			project := os.join_path(*root, 'move into search folder ' + state)
			folder := state in ['folder', 'search root']
			relative := if folder { 'incoming/note.txt' } else { 'note.txt' }
			source := os.join_path(project, relative)
			target := os.join_path(project, 'archive', relative)
			os.mkdir_all(os.dir(target))!
			if folder { os.mkdir(os.dir(source))! }
			if state == 'folder' {
				// Without this sibling, Find in Folder on the compact sidebar
				// row searches archive/incoming itself (the search root case).
				os.write_file(os.join_path(project, 'archive', 'keep.txt'), 'other')!
			}
			os.write_file(source, if state in ['unsaved', 'search edit'] { 'draft' } else { 'needle' })!
			os.write_file(target, 'unrelated')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 439)!, 760, 439)!
			editor.open_path(project.clone())!
			if state == 'search edit' {
				find_project_text(mut editor, 'draft')
				send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
				send(mut editor, 0, 0, 'needle')
				send(mut editor, platform.key_enter, 0, '')
				assert editor.search_tab_unsaved()
				send(mut editor, `1`, platform.mod_super, '')
			} else if state in ['unsaved', 'unsaved removal'] {
				editor.open_path(source.clone())!
				send(mut editor, `a`, platform.mod_super, '')
				send(mut editor, 0, 0, if state == 'unsaved' { 'needle' } else { 'removed' })
				assert editor.document().is_dirty()
			}
			search_first_project_folder(mut editor)!
			send(mut editor, 0, 0, 'needle')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 0
			send(mut editor, `1`, platform.mod_super, '')
			os.rm(target)!
			if folder { os.rmdir(os.dir(target))! }
			send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
			send(mut editor, platform.key_end, 0, '')
			open_command_palette(mut editor, 'Move Project Entry')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .move_project_entry
			send(mut editor, 0, 0, if folder { 'archive/incoming' } else { 'archive/note.txt' })
			send(mut editor, platform.key_enter, 0, '')
			assert os.exists(target) && !os.exists(source), editor.status
			settle_project_search(mut editor)
			if state == 'unsaved removal' {
				assert editor.project_match_paths().len == 0
			} else {
				expected := if state == 'search root' { 'note.txt' } else { relative.clone() }
				assert editor.project_match_paths() == [expected], state
			}
		}
	}
}

fn check_search_move_destination(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for state in ['unsaved', 'saved', 'no source match'] {
			project := os.join_path(*root, 'search move ' + state)
			os.mkdir_all(os.join_path(project, 'archive'))!
			source := os.join_path(project, 'note.txt')
			target := os.join_path(project, 'archive', 'note.txt')
			os.write_file(source, if state == 'no source match' { 'unrelated' } else { 'source cat' })!
			os.write_file(target, 'old cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			if state == 'no source match' {
				assert editor.project_match_paths() == ['archive/note.txt']
			} else {
				assert editor.project_match_paths() == ['archive/note.txt', 'note.txt']
			}
			if state != 'unsaved' { send(mut editor, `s`, cmd, '') }
			send(mut editor, `1`, cmd, '')
			// The old destination disappeared while its search results were visible.
			os.rm(target)!
			send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
			send(mut editor, platform.key_end, 0, '')
			open_command_palette(mut editor, 'Move Project Entry')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.prompt == .move_project_entry
			send(mut editor, 0, 0, 'archive/note.txt')
			send(mut editor, platform.key_enter, 0, '')
			if state == 'unsaved' {
				assert editor.prompt == .move_project_entry && editor.status.contains('Unsaved Project Search'), editor.status
				assert os.exists(source) && !os.exists(target)
				send(mut editor, platform.key_escape, 0, '')
				editor.open_path(target.clone())!
				assert editor.document().text() == 'old dog' && editor.document().is_dirty()
				continue
			}
			if state == 'no source match' {
				assert !os.exists(source) && os.read_file(target)! == 'unrelated'
				assert editor.project_match_paths().len == 0
				continue
			}
			assert !os.exists(source) && os.read_file(target)! == 'source dog', editor.status
			assert editor.project_match_paths() == ['archive/note.txt']
			send(mut editor, `z`, cmd, '')
			assert os.exists(source) && editor.project_match_paths() == ['note.txt']
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			assert os.exists(target) && editor.project_match_paths() == ['archive/note.txt']
			editor.focus_document()
			send(mut editor, `2`, cmd, '')
			open_project_match(mut editor)
			assert editor.document().text() == 'source dog'
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'source cat' && editor.document().is_dirty()
		}
	}
}

fn check_closed_search_folds(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['ordinary preview', 'saved preview', 'saved tab'] {
			project := os.join_path(*root, 'project folds ' + route)
			os.mkdir_all(project.clone())!
			path := os.join_path(project, 'note.txt')
			os.write_file(path, 'heading\n    cat\nend\n')!
			os.write_file(os.join_path(project, 'other.txt'), 'other')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route != 'ordinary preview' {
				find_project_text(mut editor, 'cat')
				send(mut editor, `h`, cmd | platform.mod_shift, '')
				send(mut editor, 0, 0, 'dog')
				send(mut editor, platform.key_enter, 0, '')
				send(mut editor, `s`, cmd, '')
				assert os.read_file(path)! == 'heading\n    dog\nend\n'
				send(mut editor, `1`, cmd, '')
			}
			if route == 'saved tab' {
				editor.open_path(path.clone())!
			} else {
				open_picker(mut editor, 'note.txt')
				send(mut editor, platform.key_enter, platform.mod_alt, '')
			}
			editor.document().fold_rows(0, 1)
			assert editor.is_folded(0)
			if route == 'saved tab' {
				send(mut editor, `w`, cmd, '')
			} else {
				open_picker(mut editor, 'other.txt')
				send(mut editor, platform.key_enter, platform.mod_alt, '')
				assert editor.document().text() == 'other'
			}
			editor.open_path(path.clone())!
			assert editor.document().fold_ranges().len == 0, route
			if route != 'ordinary preview' {
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'heading\n    cat\nend\n' && editor.document().is_dirty()
			}
		}
	}
}

// Opening a search buffer must preserve its disk baseline and each
// replacement transaction, even if another program changed the file.
fn check_project_replacement_history(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['path', 'result', 'preview', 'saved preview', 'closed preview',
			'closed middle preview', 'missing during preview', 'kept preview', 'reopened result',
			'saved result', 'refreshed result', 'edited result', 'save in tab', 'save in tab via alias',
			'open tab', 'open tab replace all', 'open tab redo',
			'rename saved', 'rename unsaved', 'rename open', 'rename folder', 'undone edit', 'retyped result',
			'manual restore', 'saved after undo', 'same length save', 'clear closed history',
			'discard edit', 'discard undo', 'discard branch', 'discard read-only branch',
			'changed after save', 'recreated after save', 'changed before refresh', 'changed before retry',
			'recreated before retry', 'permissions before open', 'permissions before refresh',
			'permissions before retry', 'same size before open', 'same size before refresh',
			'same size before retry', 'restored before open', 'restored before refresh',
			'recreated after disappearance', 'unreadable before open', 'unreadable before refresh',
			'unreadable then changed', 'missing during refresh', 'unreadable during refresh',
			'recreated during refresh', 'unreadable folder during refresh', 'directory during refresh',
			'symlink during refresh', 'missing parent during refresh', 'file as parent during refresh',
			'linked parent during refresh', 'dangling parent during refresh',
			'nested linked parent during refresh', 'nested missing parent during refresh'] {
			if route.starts_with('unreadable ') && os.getuid() == 0 { continue }
			project := os.join_path(*root, 'project replacement history ' + route)
			folder := if route == 'rename folder' {
				os.join_path(project, 'src')
			} else if route.starts_with('nested ') {
				os.join_path(project, 'src', 'lib', 'inner')
			} else if route.ends_with(' during refresh') {
				os.join_path(project, 'src')
			} else {
				project.clone()
			}
			os.mkdir_all(folder.clone())!
			path := os.join_path(folder, 'note.txt')
			os.write_file(path, 'cat cat')!
			os.write_file(os.join_path(project, 'other.txt'), 'other')!
			if route == 'discard read-only branch' {
				os.write_file(os.join_path(project, 'a.txt'), 'dog')!
			}
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route.starts_with('open tab') { editor.open_path(path.clone())! }
			if route == 'open tab redo' {
				send(mut editor, 0, 0, 'draft ')
				assert editor.document().text() == 'draft cat cat'
			}
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			if route == 'open tab replace all' {
				send(mut editor, platform.key_enter, cmd, '')
			} else {
				send(mut editor, platform.key_enter, 0, '')
				send(mut editor, platform.key_enter, 0, '')
			}
			if route.starts_with('rename ') {
				if route != 'rename unsaved' { send(mut editor, `s`, cmd, '') }
				if route == 'rename open' {
					editor.open_path(path.clone())!
				} else {
					send(mut editor, `1`, cmd, '')
				}
				send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
				send(mut editor, platform.key_home, 0, '')
				send(mut editor, platform.key_f2, 0, '')
				assert editor.prompt == .rename_project_entry
				send(mut editor, 0, 0, 'moved')
				send(mut editor, platform.key_enter, 0, '')
				relative := if route == 'rename folder' { 'moved/note.txt' } else { 'moved.txt' }
				moved := os.join_path(project, relative)
				assert os.exists(moved) && !os.exists(path), editor.status
				assert editor.project_match_paths() == [relative, relative]
				editor.focus_document()
				if route == 'rename open' {
					assert editor.document().path == os.real_path(moved)
					send(mut editor, `w`, cmd, '')
				}
				if route == 'rename unsaved' {
					send(mut editor, `2`, cmd, '')
					assert editor.search_tab_unsaved()
					send(mut editor, `s`, cmd, '')
					assert !editor.search_tab_unsaved(), editor.status
				}
				if route == 'rename folder' {
					find_project_text(mut editor, 'dog')
					assert editor.project_match_paths() == [relative, relative]
					open_project_match(mut editor)
				} else {
					editor.open_path(moved.clone())!
				}
				check_saved_replacement_undo(mut editor, &moved)!
				continue
			}
			if route == 'open tab redo' {
				send(mut editor, `s`, cmd, '')
				assert os.read_file(path)! == 'draft dog dog'
				editor.open_path(path.clone())!
				send(mut editor, `z`, cmd, '')
				assert editor.document().text() == 'draft dog cat'
				send(mut editor, `z`, cmd | platform.mod_shift, '')
				assert editor.document().text() == 'draft dog dog' && !editor.document().is_dirty()
				send(mut editor, `w`, cmd, '')
				send(mut editor, `t`, cmd | platform.mod_shift, '')
				for expected in ['draft dog cat', 'draft cat cat', 'cat cat'] {
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == expected, expected
				}
				assert os.read_file(path)! == 'draft dog dog'
				continue
			}
			if route in ['open tab', 'open tab replace all', 'save in tab', 'save in tab via alias'] {
				if route.starts_with('open tab') {
					send(mut editor, `s`, cmd, '')
					editor.open_path(path.clone())!
				} else {
					if route == 'save in tab via alias' {
						alias := os.join_path(project, 'alias.txt')
						os.link(path, alias)!
						editor.open_path(alias.clone())!
					} else {
						open_project_match(mut editor)
					}
					assert editor.document().is_dirty() && editor.document().text() == 'dog dog'
					send(mut editor, `s`, cmd, '')
				}
				assert !editor.document().is_dirty() && os.read_file(path)! == 'dog dog'
				send(mut editor, `w`, cmd, '')
				assert editor.document().text() != 'dog dog'
				send(mut editor, `t`, cmd | platform.mod_shift, '')
				if route == 'open tab replace all' {
					assert editor.document().text() == 'dog dog'
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == 'cat cat' && editor.document().is_dirty()
					assert os.read_file(path)! == 'dog dog'
				} else {
					check_saved_replacement_undo(mut editor, &path)!
				}
				continue
			}
			save_later_edit := route in ['edited result', 'saved after undo', 'same length save']
			reopen_result := save_later_edit || route in ['kept preview', 'reopened result',
				'undone edit', 'retyped result', 'manual restore'] || route.starts_with('discard ')
			if route !in ['path', 'result', 'preview'] {
				send(mut editor, `s`, cmd, '')
				assert !editor.search_tab_unsaved() && os.read_file(path)! == 'dog dog'
				if route == 'clear closed history' {
					open_project_match(mut editor)
					check_latest_replacement_location(mut editor)
					mark_read_only_search_result(mut editor)
					send(mut editor, `w`, cmd, '')
					editor.open_path(path.clone())!
					assert editor.document().read_only && editor.document().bookmark_rows() == [0]
					check_latest_replacement_location(mut editor)
					send(mut editor, `w`, cmd, '')
					send(mut editor, `1`, cmd, '')
					open_command_palette(mut editor, 'Clear Navigation History')
					send(mut editor, platform.key_enter, 0, '')
					send(mut editor, `y`, 0, '')
					assert editor.status == 'Navigation history cleared.'
					editor.open_path(path.clone())!
					assert !editor.document().read_only
					assert editor.document().bookmark_rows().len == 0
					check_saved_replacement_undo(mut editor, &path)!
					continue
				}
				if route.ends_with(' during refresh') {
					check_unavailable_search_refresh(mut editor, &project, &path, route)!
					continue
				}
				if route.starts_with('unreadable ') {
					os.chmod(path, 0o200)!
					send(mut editor, platform.key_enter, cmd, '')
					os.chmod(path, 0o644)!
					assert editor.status.contains('could not be reloaded'), editor.status
					assert !editor.search_tab_unsaved() && os.read_file(path)! == 'dog dog'
					if route == 'unreadable then changed' {
						// Same file and byte count, but its saved history no longer applies.
						os.write_file(path, 'new dog')!
						editor.open_path(path.clone())!
						send(mut editor, `z`, cmd, '')
						assert editor.document().text() == 'new dog' && !editor.document().is_dirty()
						continue
					}
				}
				if route.starts_with('restored ') || route == 'recreated after disappearance' {
					moved := os.join_path(project, 'moved.txt')
					os.rename(path, moved)!
					send(mut editor, platform.key_enter, cmd, '')
					assert editor.status.contains('missing on disk'), editor.status
					assert !editor.search_tab_unsaved() && !os.exists(path)
					if route == 'recreated after disappearance' {
						os.write_file(path, 'dog dog')!
						editor.open_path(path.clone())!
						send(mut editor, `z`, cmd, '')
						assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
						continue
					}
					os.rename(moved, path)!
				}
				if route.starts_with('same size ') {
					check_same_size_search_edit(mut editor, &path, route)!
					continue
				}
				if route.starts_with('permissions ') { os.chmod(path, 0o444)! }
				if route == 'permissions before retry' {
					send(mut editor, `a`, cmd, '')
					send(mut editor, 0, 0, 'fox')
					send(mut editor, platform.key_enter, cmd, '')
					assert editor.search_tab_unsaved(), editor.status
					send(mut editor, `s`, cmd, '')
					assert editor.status.contains('read-only') && os.read_file(path)! == 'dog dog'
					editor.open_path(path.clone())!
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == 'dog cat' && editor.document().is_dirty()
				} else if reopen_result || route in ['saved preview', 'closed preview', 'closed middle preview',
					'missing during preview', 'saved result', 'refreshed result', 'permissions before open',
					'permissions before refresh', 'restored before open', 'restored before refresh',
					'unreadable before open', 'unreadable before refresh'] {
					if route == 'refreshed result' || route.ends_with(' before refresh') {
						send(mut editor, platform.key_f5, 0, '')
						settle_project_search(mut editor)
						assert editor.project_match_paths().len == 0
						find_project_text(mut editor, 'dog')
						assert editor.project_match_paths() == ['note.txt', 'note.txt']
					}
					if reopen_result {
						if route == 'kept preview' {
							send(mut editor, `1`, cmd, '')
							open_picker(mut editor, 'note.txt')
							send(mut editor, platform.key_enter, platform.mod_alt, '')
							open_command_palette(mut editor, 'Keep Preview Tab')
							send(mut editor, platform.key_enter, 0, '')
						} else {
							open_project_match(mut editor)
						}
						assert editor.document().text() == 'dog dog'
						later_text := if route == 'same length save' { 'new dog' } else { 'later edit' }
						if route == 'saved after undo' {
							send(mut editor, `z`, cmd, '')
							assert editor.document().text() == 'dog cat'
						}
						if save_later_edit || route in ['undone edit', 'discard edit', 'manual restore'] {
							send(mut editor, `a`, cmd, '')
							send(mut editor, 0, 0, later_text.clone())
							assert editor.document().text() == later_text
						}
						if route == 'retyped result' {
							// One manual edit restores the text of two separate replacements.
							send(mut editor, `z`, cmd, '')
							send(mut editor, `z`, cmd, '')
							assert editor.document().text() == 'cat cat'
						}
						if route in ['retyped result', 'manual restore'] {
							send(mut editor, `a`, cmd, '')
							send(mut editor, 0, 0, 'dog dog')
							assert !editor.document().is_dirty()
						}
						if route in ['discard branch', 'discard read-only branch'] {
							// Editing after Undo clears Redo. Neither discarded branch
							// should replace the two saved search transactions.
							for expected in ['dog cat', 'cat cat'] {
								send(mut editor, `z`, cmd, '')
								assert editor.document().text() == expected
								send(mut editor, `a`, cmd, '')
								send(mut editor, 0, 0, 'discard me')
								if expected == 'dog cat' { send(mut editor, `z`, cmd, '') }
							}
							assert editor.document().text() == 'discard me'
						}
						if route in ['undone edit', 'discard undo'] {
							send(mut editor, `z`, cmd, '')
							if route == 'discard undo' {
								assert editor.document().text() == 'dog cat'
							} else {
								assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
							}
						} else if save_later_edit {
							send(mut editor, `s`, cmd, '')
							assert os.read_file(path)! == later_text
						}
						if route == 'discard read-only branch' {
							open_command_palette(mut editor, 'Toggle Read-Only Mode')
							send(mut editor, platform.key_enter, 0, '')
							assert editor.document().read_only
						}
						send(mut editor, `w`, cmd, '')
						if route.starts_with('discard ') {
							assert editor.prompt == .confirm_discard
							send(mut editor, `d`, 0, '')
							assert !editor.search_tab_unsaved()
						}
						assert editor.document().text() != 'dog dog'
						if route == 'discard read-only branch' {
							// Check the closed result before replacing an earlier file.
							send(mut editor, `1`, cmd, '')
							find_project_text(mut editor, 'dog')
							assert editor.project_match_paths() == ['a.txt', 'note.txt', 'note.txt']
							send(mut editor, platform.key_tab, 0, '')
							send(mut editor, `a`, cmd, '')
							send(mut editor, 0, 0, 'fox')
							send(mut editor, platform.key_enter, cmd, '')
							assert editor.status.contains('read-only'), editor.status
							assert !editor.search_tab_unsaved()
							send(mut editor, `1`, cmd, '')
						}
						send(mut editor, `t`, cmd | platform.mod_shift, '')
						if route == 'discard read-only branch' {
							assert editor.document().read_only
							send(mut editor, `z`, cmd, '')
							assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
							open_command_palette(mut editor, 'Toggle Read-Only Mode')
							send(mut editor, platform.key_enter, 0, '')
							assert !editor.document().read_only
						}
						if route in ['undone edit', 'retyped result', 'manual restore'] || route.starts_with('discard ') {
							assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
							send(mut editor, `z`, cmd | platform.mod_shift, '')
							assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
						}
						if save_later_edit {
							send(mut editor, `z`, cmd, '')
							assert editor.document().text() == later_text && !editor.document().is_dirty()
							continue
						}
					} else if route.ends_with(' preview') {
						send(mut editor, `1`, cmd, '')
						open_picker(mut editor, 'note.txt')
						send(mut editor, platform.key_enter, platform.mod_alt, '')
						assert editor.document().text() == 'dog dog' && !editor.document().is_dirty()
						if route in ['saved preview', 'closed preview'] {
							check_latest_replacement_location(mut editor)
							mark_read_only_search_result(mut editor)
						}
						if route.starts_with('closed ') {
							if route == 'closed middle preview' {
								editor.open_path(os.join_path(project, 'other.txt'))!
								previous_tab(mut editor)
								assert editor.document().text() == 'dog dog'
							}
							send(mut editor, `w`, cmd, '')
							assert editor.document().text() != 'dog dog'
							if route == 'closed middle preview' { assert editor.document().text() == 'other' }
						} else {
							moved := os.join_path(project, 'moved.txt')
							if route == 'missing during preview' { os.rename(path, moved)! }
							open_picker(mut editor, 'other.txt')
							send(mut editor, platform.key_enter, platform.mod_alt, '')
							assert editor.document().text() == 'other'
							if route == 'missing during preview' { os.rename(moved, path)! }
						}
						editor.open_path(path.clone())!
						assert !editor.document().read_only, route
						assert editor.document().bookmark_rows().len == 0, route
						check_latest_replacement_location(mut editor)
					} else {
						open_project_match(mut editor)
					}
					check_saved_replacement_undo(mut editor, &path)!
				} else if route == 'changed before refresh' {
					os.write_file(path, 'external cat')!
					send(mut editor, platform.key_f5, 0, '')
					settle_project_search(mut editor)
					assert editor.project_match_paths() == ['note.txt'] && !editor.search_tab_unsaved()
					open_project_match(mut editor)
					assert editor.document().selected_text() == 'cat'
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == 'external cat' && !editor.document().is_dirty()
				} else {
					// A new file at this path must not inherit the old file's history.
					if route in ['recreated after save', 'recreated before retry'] {
						os.rename(path, os.join_path(project, 'old.txt'))!
						os.write_file(path, 'dog dog')!
						if route == 'recreated before retry' {
							send(mut editor, `a`, cmd, '')
							send(mut editor, 0, 0, 'fox')
							send(mut editor, platform.key_enter, cmd, '')
							assert editor.search_tab_unsaved(), editor.status
							editor.open_path(path.clone())!
							assert editor.document().text() == 'fox fox'
							send(mut editor, `z`, cmd, '')
						}
					} else {
						os.write_file(path, 'external edit')!
						if route == 'changed before retry' {
							// Validating a stale replacement must not turn the external
							// edit into an undoable change in a newly opened file.
							send(mut editor, platform.key_enter, cmd, '')
							assert editor.status.contains('match changed'), editor.status
							assert !editor.search_tab_unsaved()
						}
					}
					editor.open_path(path.clone())!
					send(mut editor, `z`, cmd, '')
					assert editor.document().text() == os.read_file(path)! && !editor.document().is_dirty()
				}
				continue
			}
			os.write_file(path, 'external edit')!
			match route {
				'result' { open_project_match(mut editor) }
				'preview' {
					send(mut editor, `1`, cmd, '')
					open_picker(mut editor, 'other.txt')
					send(mut editor, platform.key_enter, platform.mod_alt, '')
					assert editor.document().text() == 'other'
					open_picker(mut editor, 'note.txt')
					send(mut editor, platform.key_enter, platform.mod_alt, '')
				}
				else { editor.open_path(path.clone())! }
			}
			assert editor.document().text() == 'dog dog' && editor.document().is_dirty(), route
			send(mut editor, `s`, cmd, '')
			assert os.read_file(path)! == 'external edit', route
			assert editor.status.contains('changed on disk')
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'dog cat'
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'cat cat' && !editor.document().is_dirty()
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			assert editor.document().text() == 'dog cat'
			send(mut editor, `z`, cmd | platform.mod_shift, '')
			assert editor.document().text() == 'dog dog' && editor.document().is_dirty()
		}
	}
}

fn check_unavailable_search_refresh(mut editor editorui.Editor, project &string, path &string, route string) ! {
	$if macos {
		moved := path.clone() + '.moved'
		nested := route.starts_with('nested ')
		relative := if nested { 'src/lib/inner/note.txt' } else { 'src/note.txt' }
		parent := os.join_path(*project, 'src')
		moved_parent := parent + '.moved'
		linked_parent := route in ['linked parent during refresh', 'dangling parent during refresh',
			'nested linked parent during refresh']
		if route.ends_with('parent during refresh') {
			os.rename(parent.clone(), moved_parent.clone())!
			if route == 'file as parent during refresh' {
				os.write_file(parent.clone(), 'temporary file')!
			} else if linked_parent {
				target := parent + '.target'
				if nested {
					// The immediate parent is a real directory under the redirected src.
					os.mkdir_all(os.join_path(target.clone(), 'lib', 'inner'))!
				} else if route == 'linked parent during refresh' {
					os.mkdir(target.clone())!
				}
				os.symlink(target, parent.clone())!
			}
		} else if route == 'unreadable folder during refresh' {
			os.chmod(parent.clone(), 0o600)!
		} else if route == 'unreadable during refresh' {
			os.chmod(path.clone(), 0o200)!
		} else {
			os.rename(path.clone(), moved)!
			if route == 'directory during refresh' {
				os.mkdir(path.clone())!
			} else if route == 'symlink during refresh' {
				// The link resolves to the original file, with identical bytes.
				os.symlink(moved, path.clone())!
			}
		}
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert !editor.search_tab_unsaved()
		find_project_text(mut editor, 'dog')
		assert relative !in editor.project_match_paths()
		if route.ends_with('parent during refresh') {
			if route == 'file as parent during refresh' {
				assert os.read_file(parent.clone())! == 'temporary file'
				os.rm(parent.clone())!
			} else if linked_parent {
				assert os.is_link(parent.clone())
				os.rm(parent.clone())!
			}
			os.rename(moved_parent, parent)!
		} else if route == 'unreadable folder during refresh' {
			os.chmod(parent.clone(), 0o755)!
		} else if route == 'unreadable during refresh' {
			os.chmod(path.clone(), 0o644)!
		} else if route == 'recreated during refresh' {
			os.write_file(*path, 'dog dog')!
		} else {
			if route == 'directory during refresh' {
				os.rmdir(path.clone())!
			} else if route == 'symlink during refresh' {
				assert os.is_link(*path)
				os.rm(path.clone())!
			}
			os.rename(moved, path.clone())!
		}
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		select_project_match_in(mut editor, relative, 0)
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(path.clone())
		assert editor.document().disk_status() == .current && !editor.document().is_dirty()
		send(mut editor, `z`, platform.mod_super, '')
		// A known change of file type invalidates history even if the original
		// file returns. Temporary lookup failures preserve it.
		if linked_parent || route in ['recreated during refresh', 'directory during refresh', 'symlink during refresh',
			'file as parent during refresh'] {
			assert editor.document().text() == 'dog dog' && !editor.document().is_dirty(), route
		} else {
			assert editor.document().text() == 'dog cat' && editor.document().is_dirty(), route
		}
		assert os.read_file(*path)! == 'dog dog'
	}
}

// Change just the second match in place. The file still has the same size
// and identity, but treating this as a permission-only change would lose text.
fn check_same_size_search_edit(mut editor editorui.Editor, path &string, route string) ! {
	$if macos {
		cmd := platform.mod_super
		os.write_file(*path, 'dog cat')!
		os.chmod(path.clone(), 0o444)!
		if route == 'same size before refresh' {
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths() == ['note.txt']
			open_project_match(mut editor)
			assert editor.document().selected_text() == 'cat'
		} else {
			if route == 'same size before retry' {
				send(mut editor, `a`, cmd, '')
				send(mut editor, 0, 0, 'fox')
				send(mut editor, platform.key_enter, cmd, '')
				assert editor.status.contains('match changed'), editor.status
				assert !editor.search_tab_unsaved()
			}
			editor.open_path(path.clone())!
		}
		assert editor.document().text() == 'dog cat' && !editor.document().is_dirty(), route
		send(mut editor, `z`, cmd, '')
		assert editor.document().text() == 'dog cat' && !editor.document().is_dirty(), route
		assert os.read_file(*path)! == 'dog cat'
	}
}

// Search owns the edited document even when the disk copy disappears
// or can no longer be opened as text. Save As must recover the edits.
fn check_project_replacement_recovery(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['result', 'path', 'reopen'] {
			project := os.join_path(*root, 'project recovery ' + route)
			os.mkdir_all(project)!
			path := os.join_path(project, 'note.txt')
			recovered := os.join_path(project, 'recovered.txt')
			os.write_file(path, 'cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route == 'reopen' {
				editor.open_path(path.clone())!
				send(mut editor, `w`, cmd, '')
			}
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, 0, '')
			assert editor.search_tab_unsaved()
			if route == 'path' {
				os.write_file(path, 'binary\x00data')!
				editor.open_path(path.clone())!
			} else {
				os.rm(path)!
				if route == 'result' {
					open_project_match(mut editor)
					assert editor.document().selected_text() == 'dog', editor.status
				} else {
					send(mut editor, `t`, cmd | platform.mod_shift, '')
				}
			}
			assert editor.document().text() == 'dog' && editor.document().is_dirty(), route
			send(mut editor, `s`, cmd, '')
			assert editor.document().is_dirty()
			send(mut editor, `s`, cmd | platform.mod_shift, '')
			submit_save_path(mut editor, &recovered)
			assert os.read_file(recovered)! == 'dog' && !editor.document().is_dirty()
			if route == 'path' {
				assert os.read_file(path)! == 'binary\x00data'
			} else {
				assert !os.exists(path)
			}
		}
	}
}

// A disk result must not redirect to a different file with the same match.
fn check_project_stale_link(root &string) ! {
	for route in ['file', 'folder'] {
		project := os.join_path(*root, 'project stale link ' + route)
		os.mkdir_all(project)!
		path := os.join_path(project, 'note.txt')
		outside := os.join_path(*root, 'outside ' + route)
		os.mkdir_all(outside)!
		other := os.join_path(outside, 'note.txt')
		os.write_file(path, 'cat original')!
		os.write_file(other, 'cat other')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		if route == 'folder' {
			editor.frame()!
			os.rename(project, project + ' moved')!
			os.symlink(outside, project)!
		} else {
			os.rm(path)!
			os.symlink(other, path)!
		}
		open_project_match(mut editor)
		assert editor.prompt == .project_search && editor.status.contains('match changed'), editor.status
		$if macos {
			editor.frame()!
			cmd := platform.mod_super
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			assert !editor.search_tab_unsaved() && editor.status.contains('match changed'), editor.status
		}
		assert os.read_file(other)! == 'cat other'
	}
}

// The replacement link's destination also matches at the same offset.
// Opening the excerpt must select the original edit in either kind of buffer.
fn check_project_replacement_link(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['search', 'tab'] {
			project := os.join_path(*root, 'project replacement link ' + route)
			os.mkdir_all(project)!
			path := os.join_path(project, 'note.txt')
			other := os.join_path(project, 'other.txt')
			os.write_file(path, 'cat original')!
			os.write_file(other, 'dog other')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			editor.open_path(other.clone())!
			if route == 'tab' { editor.open_path(path.clone())! }
			find_project_text(mut editor, 'cat')
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, 0, '')
			os.rm(path)!
			os.symlink(other, path)!
			open_project_match(mut editor)
			assert editor.document().text() == 'dog original', route
			assert editor.document().selected_text() == 'dog' && editor.document().is_dirty()
			send(mut editor, `s`, cmd, '')
			assert editor.document().is_dirty() && os.read_file(other)! == 'dog other'
			send(mut editor, `z`, cmd, '')
			assert editor.document().text() == 'cat original'
		}
	}
}

// A fresh folder scan can't discover a deleted file on disk.
fn check_project_replacement_rescan(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project replacement rescan')
		folder := os.join_path(project, 'src')
		os.mkdir_all(folder)!
		path := os.join_path(folder, 'note.txt')
		marker := os.join_path(folder, 'marker.txt')
		os.write_file(path, 'cat cat')!
		os.write_file(marker, '')!
		os.write_file(os.join_path(project, 'outside.txt'), 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, cmd, '')
		os.rm(path)!
		editor.open_path(marker.clone())!
		reveal_active_project_file(mut editor)
		send(mut editor, `f`, cmd | platform.mod_alt | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['note.txt', 'note.txt']
		open_project_match(mut editor)
		assert editor.document().text() == 'dog dog' && editor.document().is_dirty()
		assert editor.document().selected_text() == 'dog' && !os.exists(path)
	}
}

fn check_refresh_replacements(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'refresh replacements')
		os.mkdir_all(project)!
		first := os.join_path(project, 'first.txt')
		second := os.join_path(project, 'second.txt')
		os.write_file(first, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		os.write_file(second, 'CAT')!
		send(mut editor, platform.key_f5, 0, '')
		send(mut editor, `w`, platform.mod_super, '')
		assert editor.prompt == .confirm_discard
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0
		send(mut editor, platform.key_escape, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['second.txt'] && editor.search_tab_unsaved()
		// Changing Match Case while editing the replacement reruns the query.
		send(mut editor, `c`, platform.mod_super | platform.mod_alt, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 0 && editor.search_tab_unsaved()
		x, y := editor.search_tab_match_case_point()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		settle_project_search(mut editor)
		assert editor.project_match_paths() == ['second.txt']
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(first)! == 'dog' && os.read_file(second)! == 'dog'
	}
}

fn check_project_replace_limit_edits(root &string, separate bool, history bool) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'replace limit edits ${separate} ${history}')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		extra := os.join_path(project, 'extra.txt')
		os.write_file(source, 'cat\n'.repeat(100))!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		if separate {
			os.write_file(extra, '')!
			editor.open_path(extra.clone())!
		}
		// The hidden match can be the only match in its tab. Removing it
		// leaves all 100 visible results unchanged.
		send(mut editor, platform.key_end, cmd, '')
		send(mut editor, 0, 0, 'cat')
		assert editor.document().text() == if separate { 'cat' } else { 'cat\n'.repeat(100) + 'cat' }
		find_project_text(mut editor, 'cat')
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		for add in [false, true, false] {
			send(mut editor, if separate { `3` } else { `2` }, cmd, '')
			if history {
				send(mut editor, `z`, if add { cmd | platform.mod_shift } else { cmd }, '')
			} else if add {
				send(mut editor, 0, 0, 'cat')
			} else {
				for _ in 0 .. 3 { send(mut editor, platform.key_backspace, 0, '') }
			}
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 100
			send(mut editor, `9`, cmd, '')
			if add {
				send(mut editor, platform.key_enter, cmd, '')
				assert editor.status.contains('More than 100 matches'), editor.status
			}
		}
		send(mut editor, platform.key_enter, cmd, '')
		assert editor.search_tab_unsaved(), editor.status
		send(mut editor, `s`, cmd, '')
		assert os.read_file(source)! == 'dog\n'.repeat(100), editor.status
		if separate { assert os.read_file(extra)! == '' }
	}
}

fn check_project_replace_limit_paste(root &string, separate bool, close_after_save bool, initial int) ! {
	$if macos {
		cmd := platform.mod_super
		project := os.join_path(*root, 'replace limit paste ${separate} ${close_after_save} ${initial}')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		extra := os.join_path(project, 'extra.txt')
		os.write_file(source, 'cat\n'.repeat(initial))!
		services := platform.HostServices{
			set_title: fn (_ string) {}
			set_clipboard: fn (_ string) bool { return true }
			clipboard_text: fn () ?string { return 'cat cat'.to_owned() }
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.hosted(760, 429, services)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		if separate {
			os.write_file(extra, '')!
			editor.open_path(extra.clone())!
		}
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == initial
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, if separate { `3` } else { `2` }, cmd, '')
		send(mut editor, platform.key_end, cmd, '')
		send(mut editor, `v`, cmd, '')
		reply := editor.window.poll(0)!
		assert reply.kind == .clipboard
		editor.handle_event(&reply)!
		if close_after_save {
			// Close before the idle event can look up the edited tab.
			send(mut editor, `s`, cmd, '')
			send(mut editor, `w`, cmd, '')
		}
		send(mut editor, `9`, cmd, '')
		send(mut editor, platform.key_enter, cmd, '')
		if !close_after_save {
			// The previous ranges are all still valid before the next scan.
			assert editor.status.contains('match changed'), editor.status
		}
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 100
		send(mut editor, platform.key_enter, cmd, '')
		assert editor.status.contains('More than 100 matches'), editor.status
		editor.open_path(source.clone())!
		assert editor.document().text().starts_with('cat\n')
	}
}

fn check_project_open_moved_match(root &string) ! {
	$if macos {
		for route in ['preview', 'tab', 'truncated'] {
			count := if route == 'truncated' { 101 } else { 2 }
			project := os.join_path(*root, 'moved search match ${route}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			text := 'cat first\ncat selected\n' + 'cat other\n'.repeat(count - 2)
			os.write_file(source, text)!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route == 'tab' { editor.open_path(source.clone())! }
			find_project_text(mut editor, 'cat')
			select_project_match_in(mut editor, 'source.txt', 1)
			editor.frame()!
			// A partial file cannot identify a unique excerpt. Leave only
			// the moved match in that case and verify the cap clears.
			updated := if count == 101 { '🐾\nfirst\ncat selected\n' } else { '🐾\n' + text }
			os.write_file(source, updated)!
			open_project_match(mut editor)
			assert editor.prompt == .project_search
			assert editor.status.contains('match changed'), editor.status
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == if count == 101 { 1 } else { 2 }
			// Retry the same occurrence without an explicit refresh or reselection.
			open_project_match(mut editor)
			assert editor.document().selected_text() == 'cat', editor.status
			assert editor.document().position(editor.document().anchor).row == 2
		}
	}
}

fn check_project_replace_opened_positions(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for route in ['direct', 'result', 'reload'] {
			project := os.join_path(*root, 'opened match positions ${route}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			os.write_file(source, 'cat cat')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route == 'reload' { editor.open_path(source.clone())! }
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths().len == 2
			// Only the second match moves, keeping the count and first range intact.
			os.write_file(source, 'cat\n🐾 cat')!
			if route != 'direct' {
				open_project_match(mut editor)
				assert editor.document().selected_text() == 'cat'
			} else {
				editor.open_path(source.clone())!
			}
			send(mut editor, if route == 'reload' { `3` } else { `2` }, cmd, '')
			assert editor.prompt == .project_search
			settle_project_search(mut editor)
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.search_tab_unsaved(), editor.status
			send(mut editor, `s`, cmd, '')
			assert os.read_file(source)! == 'dog\n🐾 dog'
		}
	}
}

fn check_project_replace_limit_restore(root &string, route string) ! {
	$if macos {
		cmd := platform.mod_super
		for disk_count in [101, 99] {
			// A truncated search already blocks the command before it polls disk.
			if route == 'replace' && disk_count == 99 { continue }
			external := route in ['auto reload', 'replace', 'open']
			project := os.join_path(*root, 'replace limit ${route} ${disk_count}')
			os.mkdir_all(project)!
			source := os.join_path(project, 'source.txt')
			saved := 'cat\n'.repeat(disk_count)
			initial_count := if disk_count == 101 { 99 } else { 101 }
			initial := 'cat\n'.repeat(initial_count)
			os.write_file(source, if external { initial.clone() } else { saved.clone() })!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			if route != 'open' { editor.open_path(source.clone())! }
			if !external {
				send(mut editor, `a`, cmd, '')
				send(mut editor, 0, 0, initial.clone())
			}
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths().len == if disk_count == 101 { 99 } else { 100 }
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			if route !in ['replace', 'open'] { send(mut editor, `2`, cmd, '') }
			if route == 'open' {
				os.write_file(source, saved.clone())!
				editor.open_path(source.clone())!
				assert editor.document().text() == saved
				send(mut editor, `2`, cmd, '')
				assert editor.prompt == .project_search
			} else if route == 'replace' {
				os.write_file(source, saved.clone())!
			} else if route == 'discard' {
				send(mut editor, `w`, cmd, '')
				assert editor.prompt == .confirm_discard
				send(mut editor, `d`, 0, '')
			} else {
				if route == 'auto reload' {
					os.write_file(source, saved.clone())!
					editor.check_disk_changes()
				} else {
					send(mut editor, `r`, platform.mod_control | platform.mod_shift, '')
					assert editor.prompt == .confirm_reload
					send(mut editor, `r`, 0, '')
				}
				assert editor.document().text() == saved && !editor.document().is_dirty()
				send(mut editor, `3`, cmd, '')
			}
			// Replace All must wait for the updated disk results.
			send(mut editor, platform.key_enter, cmd, '')
			assert !editor.search_tab_unsaved()
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == if disk_count == 101 { 100 } else { 99 }
			send(mut editor, platform.key_enter, cmd, '')
			if disk_count == 101 {
				assert editor.status.contains('More than 100 matches'), editor.status
				assert !editor.search_tab_unsaved() && os.read_file(source)! == saved
			} else {
				assert editor.search_tab_unsaved(), editor.status
				send(mut editor, `s`, cmd, '')
				assert os.read_file(source)! == 'dog\n'.repeat(disk_count)
			}
		}
	}
}

fn check_project_replace_limit_preview(root &string) ! {
	$if macos {
		cmd := platform.mod_super
		for cached in [false, true] {
			project := os.join_path(*root, 'replace limit preview ${cached}')
			os.mkdir_all(project)!
			first := os.join_path(project, 'a.txt')
			last := os.join_path(project, 'b.txt')
			os.write_file(first, 'cat')!
			os.write_file(last, 'cat\n'.repeat(98))!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'cat')
			assert editor.project_match_paths().len == 99
			send(mut editor, `h`, cmd | platform.mod_shift, '')
			send(mut editor, 0, 0, 'dog')
			if cached { editor.frame()! }
			// Every recorded range still matches, but the batch now exceeds the limit.
			os.write_file(last, 'cat\n'.repeat(100))!
			send(mut editor, platform.key_enter, cmd, '')
			assert !editor.search_tab_unsaved(), editor.status
			assert editor.status.contains('match changed'), editor.status
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 100
			send(mut editor, platform.key_enter, cmd, '')
			assert editor.status.contains('More than 100 matches'), editor.status
			assert !editor.search_tab_unsaved()
			assert os.read_file(first)! == 'cat' && os.read_file(last)! == 'cat\n'.repeat(100)
		}
	}
}

fn check_project_replace_limit(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'replace limit')
		os.mkdir_all(project)!
		source := os.join_path(project, 'source.txt')
		extra := os.join_path(project, 'extra.txt')
		os.write_file(source, 'cat\n'.repeat(100))!
		os.write_file(extra, 'cat')!
		// Keep the disk scan pending after the first batch of 32 candidates.
		for i in 0 .. 40 {
			os.write_file(os.join_path(project, 'empty${i}.txt'), '')!
		}
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(source.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 100
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert !editor.search_tab_unsaved() && editor.status.contains('100')
		os.rm(extra)!
		send(mut editor, platform.key_f5, 0, '')
		editor.handle_event(&platform.Event{ kind: .none })!
		assert editor.project_match_paths().len == 100
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert !editor.search_tab_unsaved()
		settle_project_search(mut editor)
		send(mut editor, platform.key_enter, platform.mod_super, '')
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(source)! == 'dog\n'.repeat(100)
	}
}

// check_project_search_replace follows Zed's project replace: Cmd+Shift+H
// shows the replace row, Enter replaces the selected match and selects the
// next, Cmd+Enter replaces every match, and the search tab holds the files
// without a tab, unsaved, until Cmd+S saves them.
fn check_project_search_replace(root &string) ! {
	check_project_replace_limit(root)!
	check_project_replace_limit_preview(root)!
	check_project_open_moved_match(root)!
	check_project_replace_opened_positions(root)!
	for route in ['discard', 'reload', 'auto reload', 'replace', 'open'] {
		check_project_replace_limit_restore(root, route)!
	}
	for separate in [false, true] {
		check_project_replace_limit_paste(root, separate, false, 99)!
		check_project_replace_limit_paste(root, separate, true, 99)!
		check_project_replace_limit_paste(root, separate, true, 100)!
		check_project_replace_limit_edits(root, separate, true)!
		check_project_replace_limit_edits(root, separate, false)!
	}
	check_refresh_replacements(root)!
	check_project_replacement_alias(root)!
	check_saved_search_replacement_alias(root)!
	check_discarded_search_alias(root)!
	check_search_alias_history(root)!
	check_capped_search_alias_edits(root)!
	check_capped_search_pending_replacement(root, 1)!
	check_capped_search_pending_replacement(root, 97)!
	check_capped_adjacent_replacements(root)!
	check_capped_replacement_excerpt(root, false)!
	check_capped_replacement_excerpt(root, true)!
	check_capped_search_joined_lines(root)!
	check_capped_search_multiple_files(root)!
	check_reopened_project_replacements(root)!
	check_save_as_over_project_replacement(root)!
	check_search_after_save_as(root)!
	check_search_save_as_pending_paths(root)!
	check_search_drafts_during_refresh(root)!
	check_search_tab_order_during_scan(root)!
	check_search_discard_during_scan(root)!
	check_open_files_tab_changes(root)!
	check_capped_open_file_close(root)!
	for open_only in [true, false] {
		check_edit_after_replace(root, open_only, 'changed')!
		// The later draft starts with the replacement at the same offset.
		check_edit_after_replace(root, open_only, 'unrelated')!
		check_edit_after_replace(root, open_only, '')!
	}
	check_search_draft_save_before_rescan(root, false)!
	check_search_draft_save_before_rescan(root, true)!
	check_search_replacement_after_format(root, true)!
	check_search_replacement_after_format(root, false)!
	check_search_added_matches_after_undo(root)!
	check_search_edit_after_undo(root)!
	check_search_after_excluded_save_as(root)!
	check_folder_search_after_external_save_as(root)!
	check_project_replacement_link(root)!
	check_project_replacement_rescan(root)!
	check_project_replacement_recovery(root)!
	check_move_out_of_search_folder(root)!
	check_filtered_folder_rename(root)!
	check_search_folder_duplicate(root)!
	check_move_into_search_folder(root)!
	check_search_move_destination(root)!
	check_closed_search_folds(root)!
	check_project_replacement_history(root)!
	check_project_replace_scope(root)!
	check_project_close_decisions(root)!
	check_partial_project_save(root)!
	check_project_save_all(root)!
	check_transferred_search_save(root)!
	check_partial_search_undo(root)!
	check_project_save_all_after_save_as(root)!
	check_project_save_conflict(root)!
	check_project_replace_next_retry_selection(root)!
	check_project_replace_next_moved_match(root)!
	check_project_replace_moved_match(root)!
	check_project_replace_disk_changes(root)!
	check_stale_project_replacements(root)!
	check_adjacent_project_replacements(root)!
	$if macos {
		project := os.join_path(*root, 'project search replace')
		os.mkdir_all(project)!
		closed := os.join_path(project, 'a.txt')
		open := os.join_path(project, 'b.txt')
		os.write_file(closed, 'cat dog cat\nconcat cat\n')!
		os.write_file(open, 'one cat\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(open.clone())!
		send(mut editor, platform.key_end, 0, '')
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['a.txt', 'a.txt', 'a.txt', 'a.txt', 'b.txt']
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'cow')
		editor.frame()!
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved() && os.read_file(closed)! == 'cat dog cat\nconcat cat\n'
		// Editing the replacement doesn't search again.
		assert editor.project_match_paths().len == 5
		// Tab moves from the replacement back to the query.
		send(mut editor, platform.key_tab, 0, '')
		query, _ := editor.search_tab_query()
		assert query == 'cat'
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		editor.frame()!
		send(mut editor, `s`, platform.mod_super, '')
		assert !editor.search_tab_unsaved()
		assert os.read_file(closed)! == 'cow dog cow\nconcow cow\n'
		assert os.read_file(open)! == 'one cow\n'
		// The tab kept its caret at the line's end.
		editor.open_path(open.clone())!
		assert editor.document().text() == 'one cow\n' && editor.document().cursor == 7, '${editor.document().text()} ${editor.document().cursor} ${editor.document().path}'
		// A file the search changed opens with the change, unsaved.
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		send(mut editor, platform.key_tab, 0, '')
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, 'pig')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		select_project_match_in(mut editor, 'a.txt', 0)
		open_project_match(mut editor)
		assert editor.document().text() == 'pig dog cow\nconcow cow\n' && editor.document().is_dirty()
		assert editor.document().selected_text() == 'pig'
		assert os.read_file(closed)! == 'cow dog cow\nconcow cow\n'
		// Closing the search tab asks to save; Don't Save keeps the tab's edit.
		send(mut editor, `f`, platform.mod_super | platform.mod_shift, '')
		settle_project_search(mut editor)
		send(mut editor, `w`, platform.mod_super, '')
		assert editor.prompt == .confirm_discard
		send(mut editor, `d`, 0, '')
		assert editor.search_tab_title() == none
		editor.open_path(closed.clone())!
		assert editor.document().is_dirty() && os.read_file(closed)! == 'cow dog cow\nconcow cow\n'
	}
	println('editor integration: project replace replaces the selected match or every match and saves from the search tab')
	check_refreshed_project_selection_after_unignore(root)!
	check_capped_refresh_state(root)!
	check_partial_refresh_selection(root)!
	check_resumed_duplicate_selection(root)!
	check_resumed_project_deletions(root)!
	check_project_search_ignore_limit(root)!
	check_project_search_ignore_changes(root)!
	check_project_search_ignored(root)!
}

$if macos {
	fn wait_for_search_ignore_state(mut editor editorui.Editor, path &string, ignored bool) ! {
		deadline := time.sys_mono_now() + 4 * time.second
		for editor.project_ignores(os.real_path(*path)) != ignored && time.sys_mono_now() < deadline {
			editor.run_step()!
		}
		assert editor.project_ignores(os.real_path(*path)) == ignored
		settle_project_search(mut editor)
	}
}

fn check_refreshed_project_selection_after_unignore(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'refresh before unignore')
		os.mkdir_all(project.clone())!
		if !init_project_test_repository(&project)! { return }
		rules := os.join_path(project, '.gitignore')
		first := os.join_path(project, 'a.txt')
		last := os.join_path(project, 'b.txt')
		os.write_file(rules, 'a.txt\n')!
		os.write_file(first, 'cat')!
		os.write_file(last, 'cat then cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		wait_for_search_ignore_state(mut editor, &first, true)!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths() == ['b.txt', 'b.txt']
		editor.select_project_match(1)
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		// The next batch sorts ahead of the selection restored by F5.
		os.write_file(rules, '')!
		wait_for_search_ignore_state(mut editor, &first, false)!
		assert editor.project_match_paths() == ['a.txt', 'b.txt', 'b.txt']
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(last)
		assert editor.document().anchor == 'cat then '.len
	}
}

fn check_capped_refresh_state(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'capped refresh state')
		os.mkdir_all(project.clone())!
		if !init_project_test_repository(&project)! { return }
		first := os.join_path(project, 'a.txt')
		selected := os.join_path(project, 'b.txt')
		os.write_file(selected, 'cat then cat')!
		os.write_file(os.join_path(project, 'c.txt'), 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		assert editor.folded_search_files() == ['b.txt', 'c.txt']
		editor.select_project_match(1)
		// F5 stops on the first match in b.txt, before scanning c.txt.
		os.write_file(first, 'cat\n'.repeat(100))!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().filter(it == 'a.txt').len == 100
		// Retained folds outside the page must not turn Fold All into Unfold All.
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		assert 'a.txt' in editor.folded_search_files()
		os.write_file(os.join_path(project, '.gitignore'), 'a.txt\n')!
		wait_for_search_ignore_state(mut editor, &first, true)!
		assert editor.project_match_paths() == ['b.txt', 'b.txt', 'c.txt']
		assert editor.folded_search_files() == ['b.txt', 'c.txt']
		send(mut editor, platform.key_enter, platform.mod_super | platform.mod_shift, '')
		open_project_match(mut editor)
		assert editor.document().path == os.real_path(selected)
		assert editor.document().anchor == 'cat then '.len
	}
}

fn check_partial_refresh_selection(root &string) ! {
	$if macos {
		for action in ['resume', 'select', 'open', 'stale open', 'stale replace',
			'selected stale open', 'selected stale replace'] {
			project := os.join_path(*root, 'partial refresh selection ${action}')
			os.mkdir_all(project.clone())!
			if !init_project_test_repository(&project)! { return }
			first := os.join_path(project, 'a.txt')
			selected := os.join_path(project, 'b.txt')
			os.write_file(selected, 'cat original')!
			mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
			editor.open_path(project.clone())!
			find_project_text(mut editor, 'cat')
			editor.select_project_match(0)
			// The new match occupies the old offset. The original is match 101.
			inserted := 'cat inserted\n'
			os.write_file(first, 'cat\n'.repeat(99))!
			os.write_file(selected, inserted + 'cat original')!
			send(mut editor, platform.key_f5, 0, '')
			settle_project_search(mut editor)
			assert editor.project_match_paths().len == 100
			assert editor.project_match_paths().last() == 'b.txt'
			mut expected := if action == 'resume' { inserted.len } else { 0 }
			if action.contains('stale') {
				// Explicitly choosing the temporary match supersedes the
				// pending selection, even when that match then moves.
				explicit := action.starts_with('selected')
				if explicit { editor.select_project_match(99) }
				prefix := if explicit { 'new\n' } else { 'new ' }
				os.write_file(selected, prefix + inserted + 'cat original')!
				expected = prefix.len + inserted.len
				if action.ends_with('open') {
					open_project_match(mut editor)
				} else {
					send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
					send(mut editor, 0, 0, 'dog')
					send(mut editor, platform.key_enter, 0, '')
				}
				assert editor.prompt == .project_search && editor.status.contains('match changed'), editor.status
				assert !editor.search_tab_unsaved()
				settle_project_search(mut editor)
				if explicit {
					open_project_match(mut editor)
					assert editor.document().path == os.real_path(selected), action
					assert editor.document().anchor == prefix.len, action
					continue
				}
			} else if action == 'select' {
				editor.select_project_match(99)
			} else if action == 'open' {
				// Opening the fallback confirms it even without arrow-key navigation.
				open_project_match(mut editor)
				assert editor.document().path == os.real_path(selected)
				assert editor.document().anchor == 0
				send(mut editor, `2`, platform.mod_super, '')
				assert (editor.search_tab_title() or { '' }) == 'cat'
				send(mut editor, platform.key_f5, 0, '')
				settle_project_search(mut editor)
			}
			os.write_file(os.join_path(project, '.gitignore'), 'a.txt\n')!
			wait_for_search_ignore_state(mut editor, &first, true)!
			assert editor.project_match_paths() == ['b.txt', 'b.txt']
			open_project_match(mut editor)
			assert editor.document().path == os.real_path(selected)
			assert editor.document().anchor == expected, action
		}
	}
}

fn check_resumed_duplicate_selection(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'resume duplicate selection')
		os.mkdir_all(project)!
		if !init_project_test_repository(&project)! { return }
		first := os.join_path(project, 'a.txt')
		selected := os.join_path(project, 'b.txt')
		prefix := 'cat first\n'
		line := 'cat original\n'
		os.write_file(selected, prefix + line)!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		editor.select_project_match(1)
		// The heading moves the original off its old offset. Its duplicate
		// is match 101 and only appears once a.txt is ignored.
		heading := 'heading\n'
		os.write_file(first, 'cat\n'.repeat(98))!
		os.write_file(selected, heading + prefix + line + line)!
		send(mut editor, platform.key_f5, 0, '')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 100
		os.write_file(os.join_path(project, '.gitignore'), 'a.txt\n')!
		wait_for_search_ignore_state(mut editor, &first, true)!
		assert editor.project_match_paths() == ['b.txt', 'b.txt', 'b.txt']
		open_project_match(mut editor)
		assert editor.document().anchor == heading.len + prefix.len
	}
}

fn check_resumed_project_deletions(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'resume adjacent deletions')
		os.mkdir_all(project.clone())!
		if !init_project_test_repository(&project)! { return }
		first := os.join_path(project, 'a.txt')
		last := os.join_path(project, 'b.txt')
		os.write_file(first, 'cat\n'.repeat(97))!
		os.write_file(last, 'catcatcatcat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 100
		cmd := platform.mod_super
		send(mut editor, `h`, cmd | platform.mod_shift, '')
		select_project_match_in(mut editor, 'b.txt', 0)
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		// Two empty results and the selected third match now start at zero.
		// Adding the fourth match must leave Replace Next on the third.
		os.write_file(os.join_path(project, '.gitignore'), 'a.txt\n')!
		wait_for_search_ignore_state(mut editor, &first, true)!
		assert editor.project_match_paths() == ['b.txt', 'b.txt', 'b.txt', 'b.txt']
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, `s`, cmd, '')
		assert os.read_file(last)! == 'dogcat'
	}
}

fn check_project_search_ignore_limit(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search ignore limit')
		os.mkdir_all(project.clone())!
		if !init_project_test_repository(&project)! { return }
		rules := os.join_path(project, '.gitignore')
		first := os.join_path(project, 'a.txt')
		middle := os.join_path(project, 'b.txt')
		last := os.join_path(project, 'c.txt')
		extra := os.join_path(project, 'd.txt')
		os.write_file(first, 'cat\n'.repeat(70))!
		os.write_file(middle, 'cat\n'.repeat(90))!
		os.write_file(last, 'cat\n'.repeat(10))!
		os.write_file(extra, 'cat')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'cat')
		assert editor.project_match_paths().len == 100
		assert editor.project_match_paths().filter(it == 'b.txt').len == 30
		os.write_file(rules, 'a.txt\n')!
		wait_for_search_ignore_state(mut editor, &first, true)!
		assert editor.project_match_paths().filter(it == 'b.txt').len == 90
		assert editor.project_match_paths().filter(it == 'c.txt').len == 10
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'dog')
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert !editor.search_tab_unsaved() && editor.status.contains('100')
		// Only the extra match disappeared. Exactly 100 can now be replaced.
		os.write_file(rules, 'a.txt\nd.txt\n')!
		wait_for_search_ignore_state(mut editor, &extra, true)!
		send(mut editor, platform.key_enter, platform.mod_super, '')
		assert editor.search_tab_unsaved(), editor.status
		send(mut editor, `s`, platform.mod_super, '')
		assert os.read_file(middle)! == 'dog\n'.repeat(90)
		assert os.read_file(last)! == 'dog\n'.repeat(10)
		assert os.read_file(first)! == 'cat\n'.repeat(70) && os.read_file(extra)! == 'cat'
	}
}

fn check_project_search_ignore_changes(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'search ignore changes')
		os.mkdir_all(os.join_path(project, 'build'))!
		if !init_project_test_repository(&project)! { return }
		rules := os.join_path(project, '.gitignore')
		disk := os.join_path(project, 'build', 'disk.txt')
		draft := os.join_path(project, 'build', 'draft.txt')
		kept := os.join_path(project, 'keep.txt')
		os.write_file(rules, 'build/\n')!
		os.write_file(disk, 'needle')!
		os.write_file(draft, 'draft')!
		os.write_file(kept, 'needle')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		editor.open_path(draft.clone())!
		send(mut editor, 0, 0, 'needle ')
		wait_for_search_ignore_state(mut editor, &disk, true)!
		find_project_text(mut editor, 'needle')
		assert editor.project_match_paths() == ['keep.txt']
		send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
		send(mut editor, 0, 0, 'replacement')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.search_tab_unsaved()
		for ignored in [false, true, false] {
			os.write_file(rules, if ignored { 'build/\n' } else { '' })!
			wait_for_search_ignore_state(mut editor, &disk, ignored)!
			if ignored {
				assert editor.project_match_paths() == ['keep.txt']
			} else {
				assert editor.project_match_paths() == ['build/disk.txt', 'build/draft.txt', 'keep.txt']
			}
		}
		editor.open_path(kept.clone())!
		assert editor.document().text() == 'replacement'
		send(mut editor, `z`, platform.mod_super, '')
		assert editor.document().text() == 'needle'
	}
}

$if macos {
	fn check_move_to_ignored_path(mut editor editorui.Editor, project &string, relative string) ! {
		cmd := platform.mod_super
		send(mut editor, `1`, cmd, '')
		send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
		send(mut editor, platform.key_end, 0, '')
		open_command_palette(mut editor, 'Move Project Entry')
		send(mut editor, platform.key_enter, 0, '')
		assert editor.prompt == .move_project_entry
		send(mut editor, 0, 0, relative.clone())
		send(mut editor, platform.key_enter, 0, '')
		target := os.join_path(*project, relative)
		assert os.exists(target), editor.status
		// A new filename pattern is recognized by the next Git status scan.
		wait_for_search_ignore_state(mut editor, &target, true)!
		if editor.search_tab_options().include_ignored {
			assert editor.project_match_paths() == ['build/main.txt', 'build/out.txt']
		} else {
			assert editor.project_match_paths().len == 0, relative
		}
		send(mut editor, `z`, cmd, '')
		settle_project_search(mut editor)
		assert os.exists(os.join_path(*project, 'main.txt'))
		editor.focus_document()
		send(mut editor, `2`, cmd, '')
	}
}

// check_project_search_ignored follows Zed's search, which leaves the files
// Git ignores until the filter row's Include Ignored is on.
fn check_project_search_ignored(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project search ignored')
		os.mkdir_all(os.join_path(project, 'build'))!
		if !init_project_test_repository(&project)! { return }
		os.write_file(os.join_path(project, '.gitignore'), 'build/\n*.log\n')!
		os.write_file(os.join_path(project, 'main.txt'), 'needle\n')!
		ignored := os.join_path(project, 'build', 'out.txt')
		os.write_file(ignored, 'needle\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		wait_for_search_ignore_state(mut editor, &ignored, true)!
		find_project_text(mut editor, 'needle')
		for destination in ['build/main.txt', 'main.log'] {
			assert editor.project_match_paths() == ['main.txt']
			check_move_to_ignored_path(mut editor, &project, destination.clone())!
		}
		assert editor.project_match_paths() == ['main.txt']
		send(mut editor, `j`, platform.mod_super | platform.mod_shift, '')
		editor.frame()!
		x, y := editor.search_tab_include_ignored_point()
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: x, y: y })!
		editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: x, y: y })!
		settle_project_search(mut editor)
		assert editor.search_tab_options().include_ignored
		check_move_to_ignored_path(mut editor, &project, 'build/main.txt')!
		assert editor.project_match_paths() == ['build/out.txt', 'main.txt']
		editor.frame()!
	}
	println('editor integration: project search leaves Git-ignored files until Include Ignored is on')
	check_project_search_history(root)!
}

// check_project_search_history follows Zed's project search history: a
// search confirmed with Enter joins it, and Up and Down in the query recall
// its queries, which search again.
fn check_project_search_history(root &string) ! {
	$if macos {
		project := os.join_path(*root, 'project search history')
		os.mkdir_all(project)!
		os.write_file(os.join_path(project, 'notes.txt'), 'alpha beta\nbeta\n')!
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
		editor.open_path(project.clone())!
		find_project_text(mut editor, 'alpha')
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, `a`, platform.mod_super, '')
		send(mut editor, 0, 0, 'beta')
		settle_project_search(mut editor)
		assert editor.project_match_paths().len == 2
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, platform.key_up, 0, '')
		settle_project_search(mut editor)
		mut query, _ := editor.search_tab_query()
		assert query == 'alpha' && editor.project_match_paths().len == 1
		send(mut editor, platform.key_down, 0, '')
		settle_project_search(mut editor)
		query, _ = editor.search_tab_query()
		assert query == 'beta' && editor.project_match_paths().len == 2
		// In the results, Up and Down still move between matches.
		send(mut editor, platform.key_enter, 0, '')
		send(mut editor, platform.key_down, 0, '')
		query, _ = editor.search_tab_query()
		assert query == 'beta'
	}
	println('editor integration: project search keeps a history that Up and Down recall in the query')
}
