// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import os
import time

fn open_tab(mut editor editorui.Editor, path &string) {
	send(mut editor, `o`, platform.mod_control, ''.to_owned())
	assert editor.prompt == .open
	send(mut editor, 0, 0, path.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .none, editor.status
}

fn click_tab(mut editor editorui.Editor, x f64) {
	event := platform.Event{ kind: .mouse_down, button: 1, x: x, y: 48 }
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
	next_tab(mut editor)
	next_tab(mut editor)
	editor.frame() or { panic(err) }
	assert editor.window.pixel_checksum() or { panic(err) } == scrolled

	// Save As keeps separately edited documents from targeting the same file.
	send(mut editor, `s`, platform.mod_control | platform.mod_shift, ''.to_owned())
	send(mut editor, 0, 0, alias.clone())
	send(mut editor, platform.key_enter, 0, ''.to_owned())
	assert editor.prompt == .save_as && editor.status.contains('already open')
	assert os.read_file(first) or { panic(err) } == 'first'
	send(mut editor, platform.key_escape, 0, ''.to_owned())

	next_tab(mut editor)
	assert editor.document().selected_text() == ' '
	assert editor.document().text() == 'edited first'
	send(mut editor, `z`, platform.mod_control, ''.to_owned())
	assert editor.document().text() == 'first'
	send(mut editor, `z`, platform.mod_control | platform.mod_shift, ''.to_owned())
	assert editor.document().text() == 'edited first'

	// The real path and its symlink select the same dirty tab.
	click_tab(mut editor, editor.tab_x(1, 26.0 / 184))
	assert editor.document().text() == 'new second'
	open_tab(mut editor, &alias)
	assert editor.document().text() == 'edited first'
	previous_tab(mut editor)
	assert editor.document().text() == 'new second'
	// On case-insensitive filesystems a second spelling can survive real_path.
	alternate_case := os.join_path(*root, 'FIRST.TXT')
	if os.exists(alternate_case) {
		open_tab(mut editor, &alternate_case)
		assert editor.document().text() == 'edited first'
		next_tab(mut editor)
		assert editor.document().text() == 'new second'
	}

	// The close button on an inactive tab identifies the document it would close.
	click_tab(mut editor, editor.tab_close_x(0))
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edited first'
	send(mut editor, platform.key_escape, 0, ''.to_owned())
	click_tab(mut editor, editor.tab_x(1, 26.0 / 184))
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
	next_tab(mut editor)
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

fn close_other_tabs_from_palette(mut editor editorui.Editor) {
	open_command_palette(mut editor, 'close other tabs')
	send(mut editor, platform.key_enter, 0, '')
}

fn check_close_other_tabs(root &string) ! {
	left := os.join_path(*root, 'close-others-left.txt')
	keep := os.join_path(*root, 'close-others-keep.txt')
	right := os.join_path(*root, 'close-others-right.txt')
	scratch := os.join_path(*root, 'close-others-scratch.txt')
	os.write_file(left, 'left')!
	os.write_file(keep, 'keep')!
	os.write_file(right, 'right')!
	mut editor := editorui.new_editor(editorapp.open_document(left.clone())!, platform.headless(680, 359)!, 680, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	close_other_tabs_from_palette(mut editor)
	assert editor.running && editor.prompt == .none && editor.status == 'No other tabs to close.'
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(keep.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `a`, control, '')
	editor.open_path(right.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'untitled edits')
	editor.open_path(keep.clone())!
	close_other_tabs_from_palette(mut editor)
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit left'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit right'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'untitled edits'
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.status == 'Close Other Tabs canceled.'
	assert editor.document().text() == 'untitled edits' && !os.exists(scratch)
	editor.open_path(left.clone())!
	assert editor.document().text() == 'edit left' && editor.document().is_dirty()
	editor.open_path(right.clone())!
	assert editor.document().text() == 'edit right' && editor.document().is_dirty()

	editor.open_path(keep.clone())!
	close_other_tabs_from_palette(mut editor)
	assert editor.prompt == .confirm_discard && editor.document().path == os.real_path(left)
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().path == os.real_path(right)
	assert os.read_file(left)! == 'edit left'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'untitled edits'
	send(mut editor, `s`, 0, '')
	submit_save_path(mut editor, &scratch)
	assert editor.running && editor.prompt == .none && editor.document().path == os.real_path(keep)
	assert editor.document().selected_text() == 'edit keep' && editor.document().is_dirty()
	next_tab(mut editor)
	assert editor.document().path == os.real_path(keep) && os.read_file(keep)! == 'keep'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(left) && editor.document().text() == 'edit left'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(right) && editor.document().text() == 'right'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(scratch) && editor.document().text() == 'untitled edits'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(left)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(keep)
	println('editor integration: Close Other Tabs preserves edits on cancel and restores closed files in tab order')
}

fn check_close_tabs_to_right(root &string) ! {
	left := os.join_path(*root, 'close-right-left.txt')
	anchor := os.join_path(*root, 'close-right-anchor.txt')
	right := os.join_path(*root, 'close-right-saved.txt')
	scratch := os.join_path(*root, 'close-right-scratch.txt')
	os.write_file(left, 'left')!
	os.write_file(anchor, 'anchor')!
	os.write_file(right, 'right')!
	mut editor := editorui.new_editor(editorapp.open_document(left.clone())!, platform.headless(820, 359)!, 820, 359)!
	control := platform.mod_control
	shift := control | platform.mod_shift
	enter := platform.key_enter
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `a`, control, '')
	editor.open_path(anchor.clone())!
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(right.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'untitled edit')
	open_command_palette(mut editor, 'close tabs to the right')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status == 'No tabs to the right.'
	assert editor.document().text() == 'untitled edit'

	editor.open_path(left.clone())!
	// Use the second tab as the anchor while keeping the first tab active.
	anchor_click := platform.Event{ kind: .mouse_down, button: 3, x: editor.tab_x(1, 26.0 / 184), y: 48 }
	editor.handle_event(&anchor_click)!
	// Zed's menu opens without a selection and lists Close Others and Close
	// Left before Close Right.
	for _ in 0 .. $if macos { 4 } $else { 2 } { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().path == os.real_path(right)
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'untitled edit'
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.status == 'Close Tabs to the Right canceled.'
	assert editor.document().text() == 'untitled edit' && !os.exists(scratch)
	editor.open_path(right.clone())!
	assert editor.document().text() == 'edit right' && editor.document().is_dirty()

	editor.open_path(left.clone())!
	editor.handle_event(&anchor_click)!
	// Zed's menu opens without a selection and lists Close Others and Close
	// Left before Close Right.
	for _ in 0 .. $if macos { 4 } $else { 2 } { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().path == os.real_path(right)
	send(mut editor, `d`, 0, '')
	send(mut editor, `s`, 0, '')
	submit_save_path(mut editor, &scratch)
	assert editor.prompt == .none && editor.document().path == os.real_path(left)
	assert editor.document().selected_text() == 'edit left' && editor.document().is_dirty()
	next_tab(mut editor)
	assert editor.document().path == os.real_path(anchor) && editor.document().text() == 'edit anchor'
	assert os.read_file(left)! == 'left' && os.read_file(anchor)! == 'anchor'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(left)
	send(mut editor, `t`, shift, '')
	assert editor.document().path == os.real_path(right) && editor.document().text() == 'right'
	send(mut editor, `t`, shift, '')
	assert editor.document().path == os.real_path(scratch) && editor.document().text() == 'untitled edit'

	editor.open_path(anchor.clone())!
	open_command_palette(mut editor, 'close tabs to the right')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(anchor)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(left)
	println('editor integration: Close Tabs to the Right keeps earlier edits and active tabs, supports cancel, and preserves reopen order')
}

fn check_close_tabs_to_left(root &string) ! {
	first := os.join_path(*root, 'close-left-first.txt')
	scratch := os.join_path(*root, 'close-left-scratch.txt')
	anchor := os.join_path(*root, 'close-left-anchor.txt')
	right := os.join_path(*root, 'close-left-right.txt')
	os.write_file(first, 'first')!
	os.write_file(anchor, 'anchor')!
	os.write_file(right, 'right')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(820, 359)!, 820, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	open_command_palette(mut editor, 'close tabs to the left')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.status == 'No tabs to the left.'
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch edit')
	editor.open_path(anchor.clone())!
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(right.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `a`, control, '')

	editor.open_path(anchor.clone())!
	open_command_palette(mut editor, 'close tabs to the left')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit first'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'scratch edit'
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.status == 'Close Tabs to the Left canceled.'
	assert editor.document().text() == 'scratch edit' && editor.document().is_dirty()
	editor.open_path(first.clone())!
	assert editor.document().text() == 'edit first' && editor.document().is_dirty()

	editor.open_path(right.clone())!
	anchor_click := platform.Event{ kind: .mouse_down, button: 3, x: editor.tab_x(2, 24.0 / 184), y: 48 }
	editor.handle_event(&anchor_click)!
	for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit first'
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'scratch edit'
	send(mut editor, `s`, 0, '')
	submit_save_path(mut editor, &scratch)
	assert editor.prompt == .none && editor.document().path == os.real_path(right)
	assert editor.document().selected_text() == 'edit right' && editor.document().is_dirty()
	next_tab(mut editor)
	assert editor.document().path == os.real_path(anchor) && editor.document().is_dirty()

	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(first) && editor.document().text() == 'edit first'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(scratch) && editor.document().text() == 'scratch edit'
	// Restored tabs keep their order, so the anchor is in the third slot again.
	editor.handle_event(&platform.Event{ ...anchor_click, x: editor.tab_x(2, 24.0 / 184) })!
	for _ in 0 .. 3 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(anchor)
	assert editor.document().text() == 'edit anchor'
	println('editor integration: Close Tabs to the Left preserves edits on cancel, restores closed tabs, and selects a surviving tab')
}

fn check_cancel_close_viewport() ! {
	mut editor := navigation_view_editor(480, 359)!
	control := platform.mod_control
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 8, wheel_x: 4 })!
	scrolled := navigation_view_checksum(mut editor, 480, 359)!
	for window_close in [false, true] {
		if window_close {
			editor.handle_event(&platform.Event{ kind: .close })!
		} else {
			send(mut editor, `w`, control, '')
		}
		assert editor.prompt == .confirm_discard
		editor.frame()!
		send(mut editor, platform.key_escape, 0, '')
		assert editor.running && editor.prompt == .none && editor.document().is_dirty()
		assert editor.document().selected_text() == 'r'
		assert navigation_view_checksum(mut editor, 480, 359)! == scrolled
	}

	// Close All visits the second dirty tab after Discard on the first.
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'second tab\n'.repeat(60))
	send(mut editor, platform.key_home, control, '')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .scroll, x: 200, y: 224, wheel_y: 6 })!
	second := navigation_view_checksum(mut editor, 480, 359)!
	open_command_palette(mut editor, 'Close All Tabs')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().selected_text() == 'r'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text().starts_with('second tab')
	send(mut editor, `c`, 0, '')
	assert editor.running && editor.prompt == .none && editor.status == 'Close All Tabs canceled.'
	assert navigation_view_checksum(mut editor, 480, 359)! == second
	next_tab(mut editor)
	assert editor.document().is_dirty() && editor.document().selected_text() == 'r'
	println('editor integration: canceling tab, window and batch closes preserves manual scrolling')
}

fn check_close_all_tabs(root &string) ! {
	check_cancel_close_viewport()!
	first := os.join_path(*root, 'close-all-first.txt')
	second := os.join_path(*root, 'close-all-second.txt')
	scratch := os.join_path(*root, 'close-all-scratch.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(second.clone())!
	send(mut editor, 0, 0, 'edit ')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch edit')

	open_command_palette(mut editor, 'close all tabs')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit first'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit second'
	send(mut editor, `s`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'scratch edit'
	send(mut editor, `s`, 0, '')
	submit_save_path(mut editor, &second)
	assert editor.prompt == .save_as && editor.status.contains('already open')
	send(mut editor, platform.key_escape, 0, '')
	assert editor.running && editor.prompt == .none && editor.status == 'Close All Tabs canceled.'
	assert editor.document().text() == 'scratch edit' && editor.document().is_dirty()
	next_tab(mut editor)
	assert editor.document().text() == 'edit first' && editor.document().is_dirty()
	assert os.read_file(first)! == 'first'
	next_tab(mut editor)
	assert editor.document().text() == 'edit second' && !editor.document().is_dirty()
	assert os.read_file(second)! == 'edit second'

	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: editor.tab_x(0, 36.0 / 184), y: 48 })!
	assert editor.prompt == .tab_menu
	// Zed's Close All follows Close Others, Close Right and Close Clean;
	// Close Left is disabled on the first tab.
	for _ in 0 .. $if macos { 5 } $else { 4 } { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().path == os.real_path(first)
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .confirm_discard && editor.document().text() == 'scratch edit'
	send(mut editor, `s`, 0, '')
	submit_save_path(mut editor, &scratch)
	assert editor.running && editor.prompt == .none && editor.document().path.len == 0
	assert !editor.document().is_dirty() && editor.document().text() == ''
	next_tab(mut editor)
	assert editor.document().path.len == 0

	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(first) && editor.document().text() == 'first'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(second) && editor.document().text() == 'edit second'
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(scratch) && editor.document().text() == 'scratch edit'
	println('editor integration: Close All Tabs preserves buffers on cancel, keeps the window open, and restores saved tabs')
}

fn check_tab_menu(root &string) ! {
	project := os.join_path(*root, 'tab-menu')
	os.mkdir(project)!
	first := os.join_path(project, 'first.txt')
	second := os.join_path(project, 'second.txt')
	third := os.join_path(project, 'third.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(third, 'third')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
	send(mut editor, 0, 0, 'edited ')
	editor.open_path(project.clone())!
	editor.open_path(second.clone())!
	editor.open_path(third.clone())!
	// With the sidebar and overflow arrows visible, the first visible tab is the second file.
	overflow_x := $if macos { 300 } $else { 650 }
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: overflow_x, y: 48 })!
	assert editor.prompt == .none && editor.document().path == os.real_path(third)
	secondary := platform.Event{ kind: .mouse_down, button: 3, x: editor.tab_x(0, 24.0 / 184), y: 48 }
	editor.handle_event(&secondary)!
	assert editor.prompt == .tab_menu && editor.document().path == os.real_path(third)
	editor.frame()!
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(third)
	editor.handle_event(&secondary)!
	// The menu opens at the pointer; its second action, Close Other Tabs or
	// Zed's Close Others, is just below it.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: secondary.x + 14, y: 91 })!
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edited first'
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(second)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(second)

	send(mut editor, platform.key_f10, platform.mod_shift, '')
	assert editor.prompt == .tab_menu
	$if macos {
		// Zed's tab menu has no Reopen Closed Tab.
		send(mut editor, platform.key_escape, 0, '')
		open_command_palette(mut editor, 'reopen closed tab')
	} $else {
		send(mut editor, platform.key_end, 0, '')
		for _ in 0 .. 2 { send(mut editor, platform.key_up, 0, '') }
	}
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(first) && editor.document().text() == 'first'
	send(mut editor, `t`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().path == os.real_path(third)
	editor.handle_event(&secondary)!
	// Zed's menu needs a selection; Down selects Close.
	$if macos { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(third)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(first)
	println('editor integration: the tab context menu targets inactive tabs and supports mouse and keyboard actions')
	$if macos {
		check_keep_preview_tab(root)!
		check_tab_switcher(root)!
	}
}

// check_tab_switcher follows Zed's tab switcher: Ctrl+Tab lists the tabs by
// recent use with the previous one selected and shown, Tab moves on while
// Control is held, releasing it activates the selection, and Escape
// returns to the tab that was active.
fn check_tab_switcher(root &string) ! {
	project := os.join_path(*root, 'tab switcher')
	os.mkdir_all(project)!
	mut paths := []string{}
	for name in ['a.txt', 'b.txt', 'c.txt'] {
		path := os.join_path(project, name)
		os.write_file(path, name)!
		paths << os.real_path(path)
	}
	mut editor := editorui.new_editor(editorapp.open_document(paths[0].clone())!, platform.headless(760, 429)!, 760, 429)!
	editor.open_path(paths[1].clone())!
	editor.open_path(paths[2].clone())!
	send(mut editor, `1`, platform.mod_super, '')
	assert editor.document().path == paths[0]
	// Recent use: a, c, b.
	send(mut editor, platform.key_tab, platform.mod_control, '')
	assert editor.prompt == .tab_switcher && editor.document().path == paths[2]
	editor.frame()!
	send(mut editor, platform.key_tab, platform.mod_control, '')
	assert editor.document().path == paths[1]
	editor.handle_event(&platform.Event{ kind: .key_up, modifiers: 0 })!
	assert editor.prompt == .none && editor.document().path == paths[1]

	// Losing focus can send the Control release to another application.
	// Discard the preview even if a delayed release arrives after refocus.
	send(mut editor, platform.key_tab, platform.mod_control, '')
	assert editor.prompt == .tab_switcher && editor.document().path == paths[0]
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	assert editor.prompt == .none && editor.document().path == paths[1]
	editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
	editor.handle_event(&platform.Event{ kind: .key_up, modifiers: 0 })!
	assert editor.prompt == .none && editor.document().path == paths[1]

	// b is still the most recent, then a.
	send(mut editor, platform.key_tab, platform.mod_control, '')
	assert editor.document().path == paths[0]
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().path == paths[1]

	// Zed's Cmd+} and Cmd+{ move through the tabs in order.
	send(mut editor, `]`, platform.mod_super | platform.mod_shift, '')
	assert editor.document().path == paths[2]
	send(mut editor, `[`, platform.mod_super | platform.mod_shift, '')
	assert editor.document().path == paths[1]
	println('editor integration: the tab switcher previews recent tabs, confirms on release, and restores on Escape or focus loss')
}

fn check_keep_preview_tab(root &string) ! {
	project := os.join_path(*root, 'keep preview tab')
	os.mkdir_all(project)!
	for name in ['a.txt', 'b.txt', 'c.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	enter := platform.key_enter
	editor.open_path(project.clone())!
	click_project_file(mut editor, 0, 1)!
	assert editor.document().text() == 'a.txt'
	send(mut editor, `1`, platform.mod_super, '')
	open_command_palette(mut editor, 'Keep Preview Tab')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .command_palette && editor.document().path.len == 0
	send(mut editor, platform.key_escape, 0, '')

	// Zed's tab menu has no Keep Preview Tab: a double click keeps the
	// second tab, and the first becomes active again.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, click_count: 2, x: editor.tab_x(1, 24.0 / 184), y: 48 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: editor.tab_x(1, 24.0 / 184), y: 48 })!
	send(mut editor, `1`, platform.mod_super, '')
	assert editor.prompt == .none && editor.document().path.len == 0
	click_project_file(mut editor, 1, 1)!
	assert editor.document().text() == 'b.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'a.txt'

	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt'
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, 'Keep Preview Tab')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'b.txt'
	click_project_file(mut editor, 2, 1)!
	assert editor.document().text() == 'c.txt'
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().text() == 'b.txt' && editor.document().selected_text() == 'b.txt'
	println('editor integration: Keep Preview Tab works from the palette and by double-clicking an inactive tab')
}

fn check_middle_click_close(root &string) ! {
	project := os.join_path(*root, 'middle-click')
	os.mkdir(project)!
	first := os.join_path(project, 'first.txt')
	second := os.join_path(project, 'second.txt')
	third := os.join_path(project, 'third.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(third, 'third')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
	editor.open_path(project.clone())!
	editor.open_path(second.clone())!
	send(mut editor, 0, 0, 'edit ')
	editor.open_path(third.clone())!

	// The sidebar, overflow arrows and document area are outside the tab cells.
	pane_left := $if macos { 0 } $else { 236 }
	overflow_x := $if macos { 300 } $else { 650 }
	for event in [
		platform.Event{ kind: .mouse_down, button: 2, x: project_left(editor.window.width) + 30, y: 48 },
		platform.Event{ kind: .mouse_down, button: 2, x: overflow_x, y: 48 },
		platform.Event{ kind: .mouse_down, button: 2, x: pane_left + 24, y: 124 },
	] {
		editor.handle_event(event)!
		assert editor.prompt == .none && editor.document().text() == 'third'
	}
	middle := platform.Event{ kind: .mouse_down, button: 2, x: editor.tab_x(0, 24.0 / 184), y: 48 }
	editor.handle_event(&middle)!
	assert editor.prompt == .confirm_discard && editor.document().text() == 'edit second'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().is_dirty()
	editor.open_path(third.clone())!
	editor.handle_event(&middle)!
	send(mut editor, `d`, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(third)

	editor.handle_event(&middle)!
	assert editor.prompt == .none && editor.document().path == os.real_path(third)
	send(mut editor, `t`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().path == os.real_path(first)
	println('editor integration: middle-click targets visible tabs, preserves dirty edits on cancel, and keeps a clean inactive close in history')
}

fn check_move_tabs(root &string) ! {
	first := os.join_path(*root, 'move-tab-first.txt')
	second := os.join_path(*root, 'move-tab-second.txt')
	third := os.join_path(*root, 'move-tab-third.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(third, 'third')!
	// macOS tabs fit their labels. This width shows the last two in overflow.
	width := $if macos { 520 } $else { 480 }
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(width, 359)!, width, 359)!
	control := platform.mod_control
	enter := platform.key_enter
	editor.open_path(second.clone())!
	editor.open_path(third.clone())!
	send(mut editor, 0, 0, 'edited ')
	send(mut editor, `a`, control, '')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch edits')
	send(mut editor, `a`, control, '')
	open_command_palette(mut editor, 'move tab right')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.status == 'This is already the last tab.'

	// In overflow, the first visible tab is the third file. Move it past the active scratch tab.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 3, x: editor.tab_x(0, 30.0 / 184), y: 48 })!
	assert editor.prompt == .tab_menu && editor.document().selected_text() == 'scratch edits'
	$if macos {
		// Zed's tab menu has no Move Tab Right: move the third tab from the
		// palette and return to the scratch tab.
		send(mut editor, platform.key_escape, 0, '')
		previous_tab(mut editor)
		open_command_palette(mut editor, 'move tab right')
		send(mut editor, enter, 0, '')
		previous_tab(mut editor)
	} $else {
		send(mut editor, platform.key_end, 0, '')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, platform.key_up, 0, '')
		send(mut editor, enter, 0, '')
	}
	assert editor.prompt == .none && editor.document().path == '' && editor.document().is_dirty()
	assert editor.document().selected_text() == 'scratch edits'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(third) && editor.document().selected_text() == 'edited third'
	open_command_palette(mut editor, 'move tab left')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(third) && editor.document().selected_text() == 'edited third'
	send(mut editor, `z`, control, '')
	assert editor.document().text() == 'third' && !editor.document().is_dirty()
	next_tab(mut editor)
	assert editor.document().path == '' && editor.document().selected_text() == 'scratch edits'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(first)
	open_command_palette(mut editor, 'move tab left')
	send(mut editor, enter, 0, '')
	assert editor.status == 'This is already the first tab.'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(second)
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.status == 'No closed file tabs to reopen.'
	open_command_palette(mut editor, 'move tab right')
	send(mut editor, enter, 0, '')
	send(mut editor, `w`, control, '')
	assert editor.document().path == '' && editor.document().selected_text() == 'scratch edits'
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().path == os.real_path(second)
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(third)
	println('editor integration: moving tabs preserves unsaved edits, selections and undo state, and changes cycling order')
}

fn send_tab_pointer(mut editor editorui.Editor, kind platform.EventKind, x f64, y f64) ! {
	editor.handle_event(&platform.Event{ kind: kind, button: 1, x: x, y: y })!
}

fn check_tab_drag(root &string) ! {
	first := os.join_path(*root, 'drag-first.txt')
	second := os.join_path(*root, 'drag-second.txt')
	third := os.join_path(*root, 'drag-third.txt')
	fourth := os.join_path(*root, 'drag-fourth.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(third, 'third')!
	os.write_file(fourth, 'fourth')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(820, 359)!, 820, 359)!
	control := platform.mod_control
	editor.open_path(second.clone())!
	editor.open_path(third.clone())!
	send(mut editor, 0, 0, 'edited ')
	send(mut editor, `a`, control, '')
	editor.open_path(fourth.clone())!

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(2, 32.0 / 184), 48)!
	assert editor.document().path == os.real_path(third)
	editor.frame()!
	before := editor.window.pixel_checksum()!
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(0, 42.0 / 184), 48)!
	editor.frame()!
	assert editor.window.pixel_checksum()! != before
	send(mut editor, platform.key_escape, 0, '')
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(0, 42.0 / 184), 48)!
	next_tab(mut editor)
	assert editor.document().path == os.real_path(fourth)

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(2, 32.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(0, 42.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(0, 42.0 / 184), 48)!
	assert editor.document().path == os.real_path(third)
	assert editor.document().is_dirty() && editor.document().selected_text() == 'edited third'
	next_tab(mut editor)
	assert editor.document().path == os.real_path(first)

	// Pressing the first visible overflow tab must leave the other drop target visible.
	editor.open_path(fourth.clone())!
	// Two macOS tabs fit in overflow at this width, as two Linux tabs do at 480.
	overflow_width := $if macos { 600 } $else { 480 }
	editor.handle_event(&platform.Event{ kind: .resize, width: overflow_width, height: 320 })!
	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(0, 32.0 / 184), 48)!
	assert editor.document().path == os.real_path(second)
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(1, 166.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(1, 166.0 / 184), 48)!
	assert editor.document().path == os.real_path(second)
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(fourth)

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(1, 26.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(0, 20.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_up, 20, 119)!
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(first)
	println('editor integration: tab dragging shows insertion feedback, preserves edits, and handles overflow and canceled drops')
}

fn hold_tab_drag_arrow(mut editor editorui.Editor, x f64) ! {
	send_tab_pointer(mut editor, .mouse_move, x, 48)!
	for _ in 0 .. 2 {
		time.sleep(220 * time.millisecond)
		editor.handle_event(&platform.Event{})!
	}
}

fn check_tab_drag_autoscroll(root &string) ! {
	first := os.join_path(*root, 'scroll-drag-first.txt')
	second := os.join_path(*root, 'scroll-drag-second.txt')
	third := os.join_path(*root, 'scroll-drag-third.txt')
	fourth := os.join_path(*root, 'scroll-drag-fourth.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(third, 'third')!
	os.write_file(fourth, 'fourth')!
	// Two tabs are visible in overflow on both platforms.
	width := $if macos { 700 } $else { 480 }
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(width, 359)!, width, 359)!
	control := platform.mod_control
	send(mut editor, 0, 0, 'unsaved ')
	send(mut editor, `a`, control, '')
	editor.open_path(second.clone())!
	editor.open_path(third.clone())!
	editor.open_path(fourth.clone())!
	editor.open_path(first.clone())!

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(0, 32.0 / 184), 48)!
	hold_tab_drag_arrow(mut editor, editor.tab_control_x(1))!
	assert editor.document().path == os.real_path(first)
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(1, 166.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(1, 166.0 / 184), 48)!
	assert editor.document().selected_text() == 'unsaved first' && editor.document().is_dirty()
	previous_tab(mut editor)
	assert editor.document().path == os.real_path(fourth)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(first)

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(1, 26.0 / 184), 48)!
	hold_tab_drag_arrow(mut editor, editor.tab_control_x(0))!
	send_tab_pointer(mut editor, .mouse_move, editor.tab_x(0, 32.0 / 184), 48)!
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(0, 32.0 / 184), 48)!
	next_tab(mut editor)
	assert editor.document().path == os.real_path(second)

	send_tab_pointer(mut editor, .mouse_down, editor.tab_x(0, 32.0 / 184), 48)!
	hold_tab_drag_arrow(mut editor, editor.tab_control_x(1))!
	send_tab_pointer(mut editor, .mouse_up, editor.tab_x(2, 70.0 / 184), 48)!
	next_tab(mut editor)
	assert editor.document().path == os.real_path(second)
	println('editor integration: tab drags scroll both ways, preserve unsaved edits, and cancel when released over an arrow')
}

fn check_switch_tab(root &string) ! {
	project := os.join_path(*root, 'switch-tabs')
	north := os.join_path(project, 'north')
	south := os.join_path(project, 'south')
	os.mkdir_all(north)!
	os.mkdir_all(south)!
	first := os.join_path(north, 'report.txt')
	last := os.join_path(south, 'report.txt')
	os.write_file(first, 'north')!
	os.write_file(last, 'south')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	send(mut editor, 0, 0, 'unsaved ')
	send(mut editor, `a`, control, '')
	send(mut editor, `n`, control, '')
	send(mut editor, 0, 0, 'scratch')
	editor.open_path(last.clone())!
	editor.open_path(project.clone())!

	open_command_palette(mut editor, 'switch tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .tab_picker
	editor.frame()!
	send(mut editor, 0, 0, 'no such tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .tab_picker && editor.document().text() == 'south'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'south'

	open_command_palette(mut editor, 'switch tab')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'NORTH/report')
	assert editor.document().text() == 'south'
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	assert editor.document().is_dirty() && editor.document().selected_text() == 'unsaved north'

	open_command_palette(mut editor, 'switch tab')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path.len == 0
	assert editor.document().is_dirty() && editor.document().text() == 'scratch'

	click_tab(mut editor, editor.tab_control_x(0))
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	click_tab(mut editor, editor.tab_control_x(1))
	assert editor.prompt == .none && editor.document().text() == 'scratch'
	click_tab(mut editor, editor.tab_control_x(2))
	assert editor.prompt == .tab_picker && editor.document().text() == 'scratch'
	send(mut editor, platform.key_escape, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'scratch'
	click_tab(mut editor, editor.tab_control_x(2))
	assert editor.prompt == .tab_picker
	send(mut editor, 0, 0, 'south/report')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 82, y: 160 })!
	assert editor.prompt == .none && editor.document().path == os.real_path(last)
	next_tab(mut editor)
	assert editor.document().path == os.real_path(first)
	editor.handle_event(&platform.Event{ kind: .resize, width: 1000, height: 320 })!
	click_tab(mut editor, editor.tab_x(5, 66.0 / 184))
	assert editor.prompt == .none && editor.document().path == os.real_path(first)
	println('editor integration: switching tabs by path, keyboard, and mouse preserves tab order and supports overflow')
	$if macos {
		check_switch_tab_preview_style(root)!
		check_switch_tab_keeps_preview(root)!
	}
}

fn check_switch_tab_preview_style(root &string) ! {
	project := os.join_path(*root, 'preview switcher')
	folder := os.join_path(project, 'notes')
	name := 'Wide Preview Sample.txt'
	path := os.join_path(folder, name)
	os.mkdir_all(folder)!
	os.write_file(path, 'A document in the preview tab')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 499)!, 760, 499)!
	editor.open_path(project.clone())!
	click_project_file(mut editor, 0, 1)!
	click_project_file(mut editor, 1, 1)!
	assert editor.document().path == os.real_path(path)
	send(mut editor, platform.key_escape, 0, '')
	preview := switch_tab_raster(mut editor)!
	send(mut editor, 0, 0, name.clone())
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(path)

	open_command_palette(mut editor, 'Keep Preview Tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none
	regular := switch_tab_raster(mut editor)!
	assert preview != regular
	println('editor integration: Switch Tab shows a preview filename in a different type style while keeping it searchable')
}

fn switch_tab_raster(mut editor editorui.Editor) !u64 {
	open_command_palette(mut editor, 'Switch Tab')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .tab_picker
	// Select Untitled so the footer is the same in both renders.
	send(mut editor, platform.key_up, 0, '')
	editor.frame()!
	// Compare the picker after masking the tab bar's own preview styling.
	editor.window.fill_rect(platform.Rect{ x: 0, y: 0, width: 760, height: 48 }, platform.Color{})!
	return editor.window.pixel_checksum()
}

fn check_switch_tab_keeps_preview(root &string) ! {
	project := os.join_path(*root, 'keep preview from switcher')
	os.mkdir_all(project)!
	for name in ['a.txt', 'b.txt', 'c.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 429)!, 760, 429)!
	enter := platform.key_enter
	shift := platform.mod_shift
	editor.open_path(project.clone())!
	click_project_file(mut editor, 0, 1)!
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_end, shift, '')
	send(mut editor, `1`, platform.mod_super, '')
	open_command_palette(mut editor, 'Switch Tab')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'no such file')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .tab_picker && editor.document().path.len == 0
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, 0, 0, 'a.txt')
	send(mut editor, enter, shift, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'a.txt'

	click_project_file(mut editor, 1, 1)!
	assert editor.document().text() == 'b.txt'
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().text() == 'a.txt' && editor.document().selected_text() == 'a.txt'
	open_command_palette(mut editor, 'Switch Tab')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, 'b.txt')
	send(mut editor, enter, 0, '')
	assert editor.document().text() == 'b.txt'
	click_project_file(mut editor, 2, 1)!
	send(mut editor, `3`, platform.mod_super, '')
	assert editor.document().text() == 'c.txt'
	println('editor integration: Shift+Enter keeps the filtered preview tab and Enter switches without keeping it')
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
	mut editor := editorui.new_editor(document, platform.headless(540, 359)!, 540, 359)!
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
	next_tab(mut editor)
	assert editor.document().text() == 'third'

	// Reopening a path already open through an alias preserves its live edits.
	editor.open_path(second.clone())!
	send(mut editor, `w`, close_key, '')
	editor.open_path(alias)!
	send(mut editor, platform.key_home, close_key, '')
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
	for live in [false, true] {
		check_reopen_retargeted_tab(root, live)!
	}
	check_reopen_closed_tab_viewport(root)!
	check_reopen_closed_selections(root)!
	check_reopen_read_only_tab(root)!
	check_reopen_closed_tab_search(root)!
	check_reopen_closed_tab_bookmarks(root)!
	check_open_restores_recent_tab(root)!
}

fn check_reopen_retargeted_tab(root &string, live bool) ! {
	older := os.join_path(*root, 'older-tab.txt')
	target := os.join_path(*root, 'target-tab.txt')
	source := os.join_path(*root, 'source-tab.txt')
	os.write_file(older, 'older')!
	os.write_file(target, 'target')!
	os.write_file(source, 'source')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	for path in [older.clone(), target.clone(), source.clone()] {
		editor.open_path(path.clone())!
		send(mut editor, `w`, control, '')
	}
	os.rm(source)!
	os.symlink(target, source)!
	defer { os.rm(source) or {} }
	if live {
		editor.open_path(target.clone())!
		send(mut editor, 0, 0, 'edited ')
	}
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().text() == if live { 'edited target' } else { 'target' }
	// The resolved target should not consume a second reopen command.
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().text() == 'older'
}

fn check_reopen_closed_selections(root &string) ! {
	path := os.join_path(*root, 'reopen-selections.txt')
	os.write_file(path, 'first\nsecond\nthird')!
	mut doc := editorapp.open_document(path.clone())!
	ranges := [
		editorapp.SelectionState{ anchor: doc.offset_at(2, 4), cursor: doc.offset_at(2, 4), id: 1 },
		editorapp.SelectionState{ anchor: doc.offset_at(1, 1), cursor: doc.offset_at(1, 5), id: 2 },
		editorapp.SelectionState{ anchor: doc.offset_at(0, 4), cursor: doc.offset_at(0, 1), id: 3 },
	]
	doc.set_selections(&ranges)
	mut editor := editorui.new_editor(doc, platform.headless(480, 359)!, 480, 359)!
	send(mut editor, `n`, platform.mod_control, '')
	previous_tab(mut editor)
	send(mut editor, `w`, platform.mod_control, '')
	assert editor.document().path.len == 0
	os.write_file(path, '文🙂abc\néxy\nlast')!
	send(mut editor, `t`, platform.mod_control | platform.mod_shift, '')
	assert editor.document().selected_text() == '🙂ab'
	assert editor.document().cursor < editor.document().anchor
	restored := editor.document().selections()
	assert restored.len == 3 && restored[0].id == 3
	assert restored[1].anchor == editor.document().offset_at(1, 1)
	assert restored[1].cursor == editor.document().line_end(1)
	assert restored[2].cursor == editor.document().len() && restored[2].anchor == restored[2].cursor
	send(mut editor, `w`, platform.mod_control, '')
	editor.open_path(path.clone())!
	assert editor.document().selections() == restored
	send(mut editor, `w`, platform.mod_control, '')
	os.write_file(path, '文🙂abc\néxy')!
	open_command_palette(mut editor, 'Recently Closed Tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selection_count() == 2 && editor.document().selected_text() == '🙂ab'
	send(mut editor, `w`, platform.mod_control, '')
	editor.open_path(path + ':2:2')!
	assert editor.document().selection_count() == 1 && editor.document().cursor == editor.document().offset_at(1, 1)
	println('editor integration: reopening restores multiple directed selections across Unicode edits and honors explicit locations')
}

fn check_reopen_closed_tab_viewport(root &string) ! {
	width := 480
	height := 359
	path := os.join_path(*root, 'reopen-viewport.txt')
	content := '0123456789abcdef'.repeat(20)
	mut rows := []string{cap: 60}
	for line in 1 .. 61 { rows << 'row ${line} ${content}' }
	os.write_file(path, rows.join('\n'))!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(width, height)!, width, height)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	editor.open_path(path.clone())!
	initial := navigation_view_checksum(mut editor, width, height)!
	scroll := platform.Event{ kind: .scroll, x: 200, y: 224, wheel_x: 2, wheel_y: 5 }
	editor.handle_event(&scroll)!
	saved := navigation_view_checksum(mut editor, width, height)!
	assert initial != saved && editor.document().cursor == 0
	send(mut editor, `w`, control, '')
	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(path) && editor.document().cursor == 0
	assert navigation_view_checksum(mut editor, width, height)! == saved

	// Closing before the next frame still saves the view after a caret move.
	send(mut editor, platform.key_end, control, '')
	send(mut editor, `w`, control, '')
	send(mut editor, `t`, reopen, '')
	assert editor.document().cursor == editor.document().len()
	at_end := navigation_view_checksum(mut editor, width, height)!
	send(mut editor, platform.key_end, control, '')
	assert navigation_view_checksum(mut editor, width, height)! == at_end

	send(mut editor, `w`, control, '')
	short := 'start\nshort'
	os.write_file(path, short)!
	open_command_palette(mut editor, 'Recently Closed Tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == short && editor.document().cursor == short.len
	shortened := navigation_view_checksum(mut editor, width, height)!
	send(mut editor, platform.key_home, control, '')
	editor.frame()!
	send(mut editor, platform.key_end, control, '')
	assert navigation_view_checksum(mut editor, width, height)! == shortened
	println('editor integration: reopened tabs preserve a view away from the caret and recover from shorter files')
}

fn check_reopen_read_only_tab(root &string) ! {
	path := os.join_path(*root, 'reopen-read-only.txt')
	os.write_file(path, 'original')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	history := control | platform.mod_alt
	enter := platform.key_enter
	editor.open_path(path.clone())!
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, enter, 0, '')
	assert editor.document().read_only
	send(mut editor, `w`, control, '')
	assert editor.document().path.len == 0 && !editor.document().read_only

	send(mut editor, `t`, reopen, '')
	assert editor.document().path == os.real_path(path) && editor.document().read_only
	send(mut editor, 0, 0, 'blocked')
	assert editor.document().text() == 'original' && editor.status == 'The document is read-only.'

	send(mut editor, `[`, history, '')
	assert editor.document().path.len == 0
	previous_tab(mut editor)
	send(mut editor, `w`, control, '')
	os.write_file(path, 'updated')!
	send(mut editor, `]`, history, '')
	assert editor.document().path == os.real_path(path) && editor.document().read_only
	send(mut editor, platform.key_delete, 0, '')
	assert editor.document().text() == 'updated' && editor.status == 'The document is read-only.'

	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, enter, 0, '')
	open_command_palette(mut editor, 'Recently Closed Tabs')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(path) && !editor.document().read_only
	send(mut editor, 0, 0, 'editable ')
	assert editor.document().text() == 'editable updated'
	println('editor integration: reopened tabs retain read-only mode and reuse the setting of an already-open file')
}

fn check_reopen_closed_tab_search(root &string) ! {
	path := os.join_path(*root, 'reopen-search.txt')
	original := 'Straße STRASSE Straßen'
	os.write_file(path, original)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	history := control | platform.mod_alt
	enter := platform.key_enter
	editor.open_path(path.clone())!
	send(mut editor, `h`, control, '')
	$if macos {
		// Zed seeds the query with the word at the caret and moves to the
		// replacement; go back to the query to type another.
		send(mut editor, platform.key_tab, platform.mod_shift, '')
		send(mut editor, `a`, control, '')
	}
	send(mut editor, 0, 0, 'strasse')
	send(mut editor, `w`, reopen, '')
	// Zed's search bar moves to the replacement with Tab.
	send(mut editor, $if macos { platform.key_tab } $else { enter }, 0, '')
	send(mut editor, 0, 0, 'road')
	send(mut editor, enter, control, '')
	assert editor.document().text() == 'road road Straßen'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `z`, control, '')
	assert editor.document().text() == original && !editor.document().is_dirty()
	send(mut editor, platform.key_home, control, '')
	send(mut editor, `w`, control, '')

	updated := 'Straßen STRASSE Straße'
	os.write_file(path, updated)!
	send(mut editor, `t`, reopen, '')
	assert editor.document().text() == updated
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'STRASSE'
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.document().selected_text() == 'Straße'
	send(mut editor, `h`, control, '')
	$if macos {
		// The seeded query sends the keyboard to the kept replacement.
		assert editor.prompt == .find
	} $else {
		send(mut editor, enter, 0, '')
		assert editor.prompt == .replace_value
	}
	send(mut editor, enter, control, '')
	assert editor.document().text() == 'Straßen road road'
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `z`, control, '')
	assert editor.document().text() == updated && !editor.document().is_dirty()

	send(mut editor, platform.key_home, control, '')
	send(mut editor, `[`, history, '')
	assert editor.document().path.len == 0
	previous_tab(mut editor)
	send(mut editor, `w`, control, '')
	send(mut editor, `]`, history, '')
	assert editor.document().path == os.real_path(path)
	send(mut editor, `g`, find_step_modifier, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'STRASSE'
	println('editor integration: reopened tabs retain their Find query, replacement, and search options')
}

fn check_reopen_closed_tab_bookmarks(root &string) ! {
	path := os.join_path(*root, 'reopen-bookmarks.txt')
	os.write_file(path, 'first\nmiddle\nlast')!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	reopen := control | platform.mod_shift
	history := control | platform.mod_alt
	enter := platform.key_enter
	label := 'Résumé checkpoint'
	editor.open_path(path.clone())!
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	editor.go_to_location(editorapp.FileLocation{ line: 2 })
	open_command_palette(mut editor, 'Toggle Bookmark With Label')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, label.clone())
	send(mut editor, enter, 0, '')
	editor.go_to_location(editorapp.FileLocation{ line: 3 })
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, enter, 0, '')
	assert editor.document().bookmark_rows() == [0, 1, 2] && !editor.document().is_dirty()

	send(mut editor, platform.key_home, control, '')
	send(mut editor, `w`, control, '')
	send(mut editor, `t`, reopen, '')
	assert editor.document().bookmark_rows() == [0, 1, 2]

	send(mut editor, `[`, history, '')
	assert editor.document().path.len == 0
	previous_tab(mut editor)
	send(mut editor, `w`, control, '')
	short := 'first\nupdated middle'
	os.write_file(path, short)!
	send(mut editor, `]`, history, '')
	assert editor.document().text() == short && editor.document().bookmark_rows() == [0, 1]
	open_command_palette(mut editor, 'View Bookmarks')
	send(mut editor, enter, 0, '')
	send(mut editor, 0, 0, label.clone())
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().line_start(1)
	assert (editor.document().bookmark_label_at_caret() or { panic('Expected a bookmark label') }) == label
	send(mut editor, platform.key_home, control, '')
	send(mut editor, 0, 0, 'prefix\n')
	assert editor.document().bookmark_rows() == [1, 2]
	println('editor integration: reopened tabs restore bookmarks and labels and skip removed rows')
}

fn check_open_restores_recent_tab(root &string) ! {
	path := os.join_path(*root, 'open-closed-state.txt')
	alias := os.join_path(*root, 'open-closed-state-alias.txt')
	os.write_file(path, 'before\nalpha\nend')!
	os.symlink(path, alias)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	editor.open_path(path + ':2:1')!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	open_command_palette(mut editor, 'Toggle Bookmark')
	send(mut editor, platform.key_enter, 0, '')
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().read_only && editor.document().selected_text() == 'alpha'
	send(mut editor, `w`, control, '')

	updated := 'before\nbravo\nend'
	os.write_file(path, updated)!
	open_tab(mut editor, &alias)
	assert editor.document().path == os.real_path(path) && editor.document().text() == updated
	assert editor.document().read_only && editor.document().selected_text() == 'bravo'
	assert editor.document().bookmark_rows() == [1]

	send(mut editor, `w`, control, '')
	editor.open_path(alias + ':3:2')!
	assert editor.document().read_only && editor.document().bookmark_rows() == [1]
	assert editor.document().position(editor.document().cursor) == editorapp.Position{ row: 2, column: 1 }
	assert !editor.document().has_selection()

	send(mut editor, `w`, control, '')
	os.rm(path)!
	editor.open_path(path.clone())!
	assert !editor.document().has_saved_file() && !editor.document().read_only
	assert editor.document().text() == '' && editor.document().bookmark_rows().len == 0
	send(mut editor, 0, 0, 'new text')
	assert editor.document().text() == 'new text'
	println('editor integration: ordinary open restores recent tab state, gives explicit locations precedence, and keeps missing files editable')
}

fn check_switch_last_active_tab(root &string) ! {
	first := os.join_path(*root, 'last-active-first.txt')
	middle := os.join_path(*root, 'last-active-middle.txt')
	last := os.join_path(*root, 'last-active-last.txt')
	os.write_file(first, 'north')!
	os.write_file(middle, 'middle')!
	os.write_file(last, 'south')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(680, 359)!, 680, 359)!
	enter := platform.key_enter
	shortcut := platform.mod_control | platform.mod_alt
	send(mut editor, `p`, shortcut, '')
	assert editor.status == 'No other tab is open.'

	editor.open_path(middle.clone())!
	editor.open_path(last.clone())!
	editor.open_path(first.clone())!
	send(mut editor, 0, 0, 'draft ')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().selected_text() == 'n'
	cursor := editor.document().cursor
	anchor := editor.document().anchor
	open_command_palette(mut editor, 'Switch to Last Active Tab')
	send(mut editor, enter, 0, '')
	assert editor.document().path == os.real_path(last)
	for _ in 0 .. 2 {
		open_command_palette(mut editor, 'Move Tab Left')
		send(mut editor, enter, 0, '')
	}
	send(mut editor, `p`, shortcut, '')
	assert editor.document().path == os.real_path(first)
	assert editor.document().cursor == cursor && editor.document().anchor == anchor
	assert editor.document().text() == 'draft north' && editor.document().is_dirty()
	send(mut editor, `p`, shortcut, '')
	assert editor.document().path == os.real_path(last)
	send(mut editor, `w`, platform.mod_control, '')
	assert editor.document().path == os.real_path(first)
	send(mut editor, `p`, shortcut, '')
	assert editor.document().path == os.real_path(middle)
	send(mut editor, `p`, shortcut, '')
	assert editor.document().path == os.real_path(first) && editor.document().selected_text() == 'n'

	open_command_palette(mut editor, 'Close Other Tabs')
	send(mut editor, enter, 0, '')
	send(mut editor, `p`, shortcut, '')
	assert editor.status == 'No other tab is open.' && editor.document().text() == 'draft north'
	println('editor integration: switching to the last active tab follows activation order after moves and closures')
}

fn check_numbered_tabs(root &string) ! {
	folder := os.join_path(*root, 'numbered-tabs')
	os.mkdir_all(folder)!
	mut paths := []string{cap: 10}
	for number in 1 .. 11 {
		path := os.join_path(folder, 'tab-${number}.txt')
		os.write_file(path, 'tab ${number}')!
		paths << path
	}
	mut editor := editorui.new_editor(editorapp.open_document(paths[0].clone())!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	control := platform.mod_control
	editor.open_path(paths[1].clone())!
	send(mut editor, `1`, control, '')
	assert editor.document().text() == 'tab 1'
	send(mut editor, `8`, control, '')
	assert editor.document().text() == 'tab 2'

	for index in 2 .. paths.len {
		editor.open_path(paths[index].clone())!
	}
	send(mut editor, `1`, control, '')
	editor.open_path(folder.clone())!
	send(mut editor, `1`, control, '')
	send(mut editor, 0, 0, 'draft ')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	assert editor.document().selected_text() == 't'
	for number in 2 .. 9 {
		send(mut editor, u64(`0`) + u64(number), control, '')
		assert editor.document().text() == 'tab ${number}'
	}
	send(mut editor, `9`, control, '')
	assert editor.document().text() == 'tab 10'
	send(mut editor, `1`, control, '')
	assert editor.document().text() == 'draft tab 1' && editor.document().selected_text() == 't'

	open_command_palette(mut editor, 'Move Tab Right')
	send(mut editor, enter, 0, '')
	open_command_palette(mut editor, 'Switch to First Tab')
	send(mut editor, enter, 0, '')
	assert editor.document().text() == 'tab 2'
	send(mut editor, `2`, control, '')
	assert editor.document().is_dirty() && editor.document().selected_text() == 't'
	open_command_palette(mut editor, 'Switch to Last Tab')
	send(mut editor, enter, 0, '')
	assert editor.document().text() == 'tab 10'
	println('editor integration: numbered tab actions include hidden tabs, follow reordering, and preserve edits and selection')
}

fn check_recently_closed_tab_picker(root &string) ! {
	project := os.join_path(*root, 'recent-tabs')
	north := os.join_path(project, 'north', 'report.txt')
	south := os.join_path(project, 'south', 'report.txt')
	keep := os.join_path(project, 'keep.txt')
	os.mkdir_all(os.dir(north))!
	os.mkdir_all(os.dir(south))!
	os.write_file(north, 'north')!
	os.write_file(south, 'south')!
	os.write_file(keep, 'keep')!
	mut editor := editorui.new_editor(editorapp.open_document(keep.clone())!, platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	editor.open_path(project.clone())!
	open_command_palette(mut editor, 'recently closed tabs')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .closed_tab_picker
	editor.frame()!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .closed_tab_picker && editor.document().text() == 'keep'
	send(mut editor, platform.key_escape, 0, '')

	editor.open_path(north.clone())!
	send(mut editor, `a`, control, '')
	send(mut editor, `w`, control, '')
	editor.open_path(south.clone())!
	send(mut editor, `w`, control, '')
	os.write_file(north, 'fresh')!
	open_command_palette(mut editor, 'recently closed tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'north/report')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(north)
	assert editor.document().selected_text() == 'fresh'

	send(mut editor, `w`, control, '')
	os.rm(north)!
	open_command_palette(mut editor, 'recently closed tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .closed_tab_picker && editor.status.contains('report.txt')
	assert editor.document().text() == 'keep'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 82, y: 186 })!
	assert editor.prompt == .none && editor.document().path == os.real_path(south)

	os.write_file(north, 'again')!
	editor.open_path(north.clone())!
	send(mut editor, platform.key_home, control, '')
	send(mut editor, 0, 0, 'unsaved ')
	editor.open_path(south.clone())!
	open_command_palette(mut editor, 'recently closed tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'unsaved again'
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.status.contains('No closed file tabs')
	for live in [false, true] {
		check_closed_picker_alias_retry(&project, live)!
	}
	println('editor integration: Recently Closed Tabs filters by path, restores selections, and preserves history on failed open')
}

fn check_closed_picker_alias_retry(project &string, live bool) ! {
	source := os.join_path(*project, 'picker-source.txt')
	target := os.join_path(*project, 'picker-target.txt')
	older := os.join_path(*project, 'picker-older.txt')
	alias := os.join_path(*project, 'picker-alias.txt')
	hardlink := os.join_path(*project, 'picker-hardlink.txt')
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(480, 359)!, 480, 359)!
	control := platform.mod_control
	// The filtered source precedes the target in history, with another tab between them.
	for name in ['older', 'alias', 'source', 'newer', 'hardlink', 'target'] {
		path := os.join_path(*project, 'picker-${name}.txt')
		os.write_file(path, name.clone())!
		editor.open_path(path.clone())!
		if name == 'target' { send(mut editor, `a`, control, '') }
		send(mut editor, `w`, control, '')
	}
	if live {
		// The older tab keeps its own edit even if its path later points at target.
		editor.open_path(older.clone())!
		send(mut editor, 0, 0, 'my ')
		editor.open_path(target.clone())!
		send(mut editor, 0, 0, 'edited')
		send(mut editor, platform.key_home, platform.mod_shift, '')
		next_tab(mut editor)
		assert editor.document().path.len == 0
	}
	os.rm(source)!
	open_command_palette(mut editor, 'Recently Closed Tabs')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'picker-source')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .closed_tab_picker && editor.status.contains('picker-source.txt')

	// Paths on both sides of the filtered match now lead to the same tab.
	os.rm(alias)!
	os.rm(hardlink)!
	os.link(target, hardlink)!
	os.symlink(source, alias)!
	os.symlink(target, source)!
	if live {
		os.rm(older)!
		os.symlink(target, older)!
	}
	defer {
		os.rm(alias) or {}
		os.rm(hardlink) or {}
		os.rm(source) or {}
	}
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(target)
	if live {
		assert editor.document().selected_text() == 'edited' && editor.document().is_dirty()
		assert editor.document().cursor < editor.document().anchor
		send(mut editor, `z`, control, '')
		assert editor.document().text() == 'target' && !editor.document().is_dirty()
	} else {
		assert editor.document().selected_text() == 'target'
	}
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().text() == 'newer'
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.document().text() == if live { 'my older' } else { 'older' }
	send(mut editor, `t`, control | platform.mod_shift, '')
	assert editor.status.contains('No closed file tabs')
}

fn check_recently_opened_files(root &string) ! {
	project := os.join_path(*root, 'recent-files')
	north := os.join_path(project, 'north', 'report.txt')
	south := os.join_path(project, 'south', 'report.txt')
	keep := os.join_path(project, 'keep.txt')
	proposed := os.join_path(project, 'proposed.txt')
	os.mkdir_all(os.dir(north))!
	os.mkdir_all(os.dir(south))!
	os.write_file(north, 'north')!
	os.write_file(south, 'south')!
	os.write_file(keep, 'keep')!
	mut editor := editorui.new_editor(editorapp.open_document(keep.clone())!, platform.headless(480, 359)!, 480, 359)!
	enter := platform.key_enter
	control := platform.mod_control
	editor.open_path(project.clone())!
	editor.open_path(proposed.clone())!
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .recent_file_picker
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(keep)

	editor.open_path(north.clone())!
	send(mut editor, 0, 0, 'unsaved ')
	editor.open_path(south.clone())!
	send(mut editor, platform.key_end, platform.mod_shift, '')
	send(mut editor, `w`, control, '')
	os.write_file(south, 'fresh')!
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(south)
	assert editor.document().text() == 'fresh' && editor.document().selected_text() == 'fresh'

	send(mut editor, `w`, control, '')
	os.rm(south)!
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .recent_file_picker && editor.status.contains('report.txt')
	assert !os.exists(south)
	send(mut editor, 0, 0, 'north/report')
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 82, y: 162 })!
	assert editor.prompt == .none && editor.document().path == os.real_path(north)
	assert editor.document().text() == 'unsaved north' && editor.document().is_dirty()

	editor.open_path(proposed.clone())!
	send(mut editor, 0, 0, 'first save')
	send(mut editor, `s`, control, '')
	send(mut editor, `w`, control, '')
	open_command_palette(mut editor, 'Recently Opened Files')
	send(mut editor, enter, 0, '')
	send(mut editor, enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(proposed)
	assert editor.document().text() == 'first save'
	println('editor integration: Recently Opened Files orders and filters paths, preserves live edits, and opens files from disk')
}

// Zed's tab bar: Go Back and Go Forward, New, Split and Zoom, and close
// buttons that appear while a tab is hovered.
fn check_tab_bar_buttons(root &string) ! {
	project := os.join_path(*root, 'tab-bar-buttons')
	os.mkdir(project)!
	first := os.join_path(project, 'first.txt')
	second := os.join_path(project, 'second.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, platform.headless(760, 359)!, 760, 359)!
	editor.open_path(project.clone())!
	editor.open_path(second.clone())!
	y := 51.0
	back_x, forward_x := 17.0, 43.0
	pane_right := project_left(editor.window.width)
	new_x, split_x, zoom_x := pane_right - 69, pane_right - 43, pane_right - 17
	click_tab(mut editor, back_x)
	assert editor.document().path == os.real_path(first)
	click_tab(mut editor, forward_x)
	assert editor.document().path == os.real_path(second)
	click_tab(mut editor, forward_x)
	assert editor.document().path == os.real_path(second) && editor.prompt == .none

	// Enabled buttons show Zed's hover background; Go Forward is disabled here.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 400, y: 200 })!
	editor.frame()!
	away := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: forward_x, y: y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == away
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: new_x, y: y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != away
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 400, y: 200 })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == away

	// A tab shows its close button only while the pointer is over it.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 400, y: 200 })!
	editor.frame()!
	idle := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.tab_x(0, 0.5), y: y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != idle
	editor.handle_event(&platform.Event{ kind: .mouse_leave })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == idle

	// A window can lose focus without receiving a pointer-leave event.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.tab_x(0, 0.5), y: y })!
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: editor.tab_x(0, 0.5), y: y })!
	editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
	editor.frame()!
	assert editor.window.pixel_checksum()! == idle

	// Zoom hides the project panel until it is toggled again.
	click_tab(mut editor, zoom_x)
	editor.frame()!
	zoomed := editor.window.pixel_checksum()!
	assert zoomed != idle
	// The zoomed pane spans the window, so its Zoom button is at the right edge.
	click_tab(mut editor, editor.window.width - 17)
	editor.frame()!
	assert editor.window.pixel_checksum()! == idle

	// A resting pointer shows Zed's tooltip after half a second. Moving away
	// hides it.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: new_x, y: y, timestamp_ms: 1000 })!
	assert editor.button_tooltip_text() == ''
	editor.advance_tooltips(1499)
	assert editor.button_tooltip_text() == ''
	editor.advance_tooltips(1500)
	assert editor.button_tooltip_text() == 'New…'
	editor.frame()!
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: 400, y: 200, timestamp_ms: 1600 })!
	assert editor.button_tooltip_text() == ''

	// Focus loss dismisses an open tooltip. Background motion cannot rearm it.
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: new_x, y: y, timestamp_ms: 2000 })!
	editor.advance_tooltips(2500)
	assert editor.button_tooltip_text() == 'New…'
	editor.handle_event(&platform.Event{ kind: .focus, focused: false })!
	assert editor.button_tooltip_text() == ''
	editor.handle_event(&platform.Event{ kind: .mouse_move, x: new_x, y: y, timestamp_ms: 3000 })!
	editor.handle_event(&platform.Event{ kind: .focus, focused: true })!
	editor.advance_tooltips(3500)
	assert editor.button_tooltip_text() == ''

	click_tab(mut editor, split_x)
	assert editor.document().path == os.real_path(second) && editor.status.contains('Split')
	click_tab(mut editor, new_x)
	assert editor.document().path.len == 0 && editor.document().text().len == 0
	send(mut editor, `w`, platform.mod_control, '')
	assert editor.document().path == os.real_path(second)
	println('editor integration: macOS tab bar navigation, new tab, split, zoom, and hover close buttons')
}

// Zed's toolbar buttons, counted from the right edge of the pane. Markdown
// files add a preview button before Search.
fn check_toolbar(root &string) ! {
	notes := os.join_path(*root, 'toolbar-notes.md')
	plain := os.join_path(*root, 'toolbar-plain.txt')
	os.write_file(notes, '# Notes\nfind me\n')!
	os.write_file(plain, 'plain\n')!
	mut editor := editorui.new_editor(editorapp.open_document(notes.clone())!, platform.headless(760, 359)!, 760, 359)!
	y := 89.0
	search_x := f64(editor.window.width) - 26 - 3 * 23 + 7
	preview_x := search_x - 23
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: search_x, y: y })!
	assert editor.prompt == .find
	send(mut editor, platform.key_escape, 0, '')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: preview_x, y: y })!
	assert editor.prompt == .none && editor.status.contains('Markdown preview')

	editor.open_path(plain.clone())!
	editor.status = ''
	editor.frame()!
	before := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: preview_x, y: y })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: preview_x, y: y })!
	assert editor.prompt == .none && editor.status.len == 0
	editor.frame()!
	assert editor.window.pixel_checksum()! == before
	// Selection Controls opens Zed's menu below its button; its entries run
	// the editor's commands.
	selections_x := f64(editor.window.width) - 26 - 23 + 7
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selections_x, y: y })!
	assert editor.prompt == .selections_menu
	editor.frame()!
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().selected_text() == 'plain\n'
	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selections_x, y: y })!
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().selections().len == 2
	send(mut editor, platform.key_escape, 0, '')
	// Editor Controls toggles the tab's line numbers and the Selection Menu
	// setting, which hides the Selections button for the others to take
	// its place.
	settings_x := f64(editor.window.width) - 26 + 7
	editor.frame()!
	numbered := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: settings_x, y: y })!
	assert editor.prompt == .editor_controls_menu
	editor.frame()!
	for _ in 0 .. 5 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	editor.frame()!
	assert editor.prompt == .none && editor.window.pixel_checksum()! != numbered
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: settings_x, y: y })!
	for _ in 0 .. 6 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	editor.status = ''
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: selections_x, y: y })!
	assert editor.prompt == .none && editor.status.contains('Inline assist')
	println('editor integration: macOS toolbar opens Find and shows Markdown preview only for Markdown files')
}

// Zed's status bar: the Project panel button reflects and toggles the panel,
// Search opens project search, and the cursor position opens Go to Line.
fn check_zed_status_bar(root &string) ! {
	project := os.join_path(*root, 'zed-status-bar')
	os.mkdir(project)!
	notes := os.join_path(project, 'notes.md')
	os.write_file(notes, '# Notes\n')!
	mut editor := editorui.new_editor(editorapp.open_document(notes.clone())!, platform.headless(760, 359)!, 760, 359)!
	editor.open_path(project.clone())!
	y := f64(editor.window.height) - 16
	project_x := f64(editor.window.width) - 22 + 7
	editor.frame()!
	shown := editor.window.pixel_checksum()!
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: project_x, y: y })!
	editor.frame()!
	assert editor.window.pixel_checksum()! != shown
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: project_x, y: y })!
	editor.status = ''
	editor.frame()!
	assert editor.window.pixel_checksum()! == shown

	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 68 + 7, y: y })!
	assert editor.prompt == .project_search
	send(mut editor, platform.key_escape, 0, '')
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: editor.status_position_x()!, y: y })!
	assert editor.prompt == .go_to_line
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: macOS status bar toggles the project panel and opens project search and Go to Line')

	// The status bar's language opens Zed's language selector, which sets the
	// buffer's language for its highlighting and the status bar.
	$if macos {
		plain := os.join_path(project, 'code.txt')
		os.write_file(plain, 'fn main() { let x = 1; }\n')!
		editor.open_path(plain.clone())!
		editor.frame()!
		language_x, language_y, mut language := editor.status_language_point()!
		assert language == 'Plain Text'
		before := editor.window.pixel_checksum()!
		editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: language_x, y: language_y })!
		assert editor.prompt == .language_selector
		editor.frame()!
		send(mut editor, 0, 0, 'rust')
		send(mut editor, platform.key_enter, 0, '')
		editor.frame()!
		_, _, language = editor.status_language_point()!
		assert editor.prompt == .none && language == 'Rust'
		assert editor.window.pixel_checksum()! != before
		// V files are V, as with Zed's V extension.
		v_file := os.join_path(project, 'main.v')
		os.write_file(v_file, 'fn main() {}\n')!
		editor.open_path(v_file.clone())!
		_, _, language = editor.status_language_point()!
		assert language == 'V'
	}

	// The toolchain accessors are macOS-only.
	$if macos {
		// A Python file shows the project's virtual environment as its toolchain,
		// as Zed's ActiveToolchain does, and other files show none.
		python_project := os.join_path(project, 'python')
		os.mkdir_all(os.join_path(python_project, '.venv'))!
		os.write_file(os.join_path(python_project, '.venv', 'pyvenv.cfg'), 'home = /usr/bin\nuv = 0.5.1\nversion_info = 3.12.7\n')!
		script := os.join_path(python_project, 'main.py')
		os.write_file(script, 'print(1)\n')!
		mut python := editorui.new_editor(editorapp.open_document(script.clone())!, platform.headless(760, 359)!, 760, 359)!
		python.open_path(python_project.clone())!
		assert python.status_toolchain() == 'Python 3.12.7 (.venv; uv)'
		python.open_path(notes.clone())!
		assert python.status_toolchain() == ''
		assert editorui.python_version_from_cellar('/opt/homebrew/Cellar/python@3.12/3.12.1_1/Frameworks/Python.framework/Versions/3.12/bin/python3.12') == '3.12.1'
		println("editor integration: a Python file shows Zed's active toolchain in the status bar")
	}

	source := os.join_path(project, 'main.rs')
	os.write_file(source, 'use std::env;\n\nconst LIMIT: usize = 42;\n')!
	mut selecting := editorui.new_editor(editorapp.open_document(source.clone())!, platform.headless(760, 359)!, 760, 359)!
	assert selecting.cursor_position_label() == '1:1'
	send(mut selecting, platform.key_right, platform.mod_shift, '')
	assert selecting.cursor_position_label() == '1:2 (1 character)'
	send(mut selecting, platform.key_down, platform.mod_shift, '')
	// A selection that ends at a line start does not count that line.
	assert selecting.cursor_position_label() == '2:1 (14 characters)'
	send(mut selecting, platform.key_down, platform.mod_shift, '')
	send(mut selecting, platform.key_end, platform.mod_shift, '')
	assert selecting.cursor_position_label() == '3:25 (3 lines, 39 characters)'

	// Zed keeps APCA contrast 45 over highlights: One's constant color
	// darkens over the selection, while the foreground already contrasts.
	background := platform.Color{ r: 250.0 / 255, g: 250.0 / 255, b: 250.0 / 255 }
	alpha := f64(0x3d) / 255
	selection := platform.Color{
		r: background.r * (1 - alpha) + f64(0x5c) / 255 * alpha
		g: background.g * (1 - alpha) + f64(0x78) / 255 * alpha
		b: background.b * (1 - alpha) + f64(0xe2) / 255 * alpha
	}
	assert editorui.highlight_text_rgb(0xc18401, selection) == 0xa87914
	assert editorui.highlight_text_rgb(0x242529, selection) == 0x242529
	println('editor integration: macOS status bar counts selected lines and characters, and selected text keeps Zed contrast')
}

// check_cmd_k_chords follows Zed's two-keystroke bindings after Cmd+K: the
// second keystroke runs its binding within a second, any other keystroke
// acts on its own, and Cmd+K alone does nothing.
fn check_cmd_k_chords() ! {
	$if macos {
		mut editor := editorui.new_editor(editorapp.new_untitled(), platform.headless(760, 359)!, 760, 359)!
		cmd := platform.mod_super
		send(mut editor, `k`, cmd, '')
		send(mut editor, `z`, 0, 'z')
		assert editor.status == 'Soft wrap on' && editor.document().text() == ''
		send(mut editor, `k`, cmd, '')
		send(mut editor, `x`, 0, 'x')
		assert editor.document().text() == 'x'
		send(mut editor, `k`, cmd, '')
		send(mut editor, `m`, 0, 'm')
		assert editor.prompt == .language_selector
		send(mut editor, platform.key_escape, 0, '')
		send(mut editor, `k`, cmd, '')
		time.sleep(1100 * time.millisecond)
		send(mut editor, `z`, 0, 'z')
		assert editor.document().text() == 'xz' && editor.status != 'Soft wrap off'
	}
	println('editor integration: Cmd+K starts two-keystroke bindings that run within a second, as in Zed')
}
