// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.application.editorapp
import modules.platform.native.editorplatform as platform
import modules.application.editorui
import math
import os
import time

#flag darwin @VMODROOT/tests/desktop/editor_app/live_appkit.m
#include "@VMODROOT/tests/desktop/editor_app/live_appkit.h"

fn C.zp_test_png_region_matches(&char, &char, int, int, int, int, int, int) int
fn C.zp_test_post_key(&char, u32, int) int
fn C.zp_test_post_click(f64, f64, int, int) int
fn C.zp_test_post_drag(f64, f64) int
fn C.zp_test_post_mouse_move(f64, f64) int
fn C.zp_test_send_primary_click(f64, f64, int, int) int
fn C.zp_test_send_primary_drag(f64, f64, int) int
fn C.zp_test_send_scroll(int, int, f64, f64) int
fn C.zp_test_send_trackpad_scroll(int, int, int, f64, f64) int
fn C.zp_test_end_touch() int
fn C.zp_test_begin_momentum(int, int, f64, f64) int
fn C.zp_test_continue_momentum(int, f64, f64) int
fn C.zp_test_cancel_scroll() int
fn C.zp_test_end_momentum(int) int
fn C.zp_test_cycle_window_focus() int
fn C.zp_test_post_right_click(f64, f64) int
fn C.zp_test_clipboard_text() &char
fn C.zp_test_post_middle_click(f64, f64, int) int
fn C.zp_test_request_close() int
fn C.zp_test_set_dark_appearance(int) int
fn C.zp_test_use_private_clipboard()
fn C.zp_test_clipboard_matches(&char) int
fn C.zp_test_release_private_clipboard()
fn C.zp_test_capture_finder_selection()
fn C.zp_test_finish_finder_selection(&char) int
fn C.zp_test_capture_default_app_open(int)
fn C.zp_test_finish_default_app_open(&char) int
fn C.zp_test_schedule_open_cancel()
fn C.zp_test_did_cancel_open_panel() int
fn C.zp_test_select_open_paths(&char, &char, &char)
fn C.zp_test_finish_open_selection(&char) int
fn C.zp_test_schedule_save_cancel()
fn C.zp_test_did_cancel_save_panel() int
fn C.zp_test_select_save_paths(&char, &char, int)
fn C.zp_test_finish_save_selection(&char, &char, int) int
fn C.zp_test_schedule_alert_cancel()
fn C.zp_test_did_cancel_alert() int
fn C.zp_test_answer_alerts(int, int)
fn C.zp_test_finish_alerts(&char, &char, int, int) int
fn C.zp_test_restore_trashed_fixture(&char) int

fn pump_appkit(mut editor editorui.Editor, kind platform.EventKind) {
	pump_appkit_until(mut editor, &platform.Event{ kind: kind })
}

// Post one native key and wait for the corresponding platform event.
fn appkit_key(mut editor editorui.Editor, characters string, virtual_key u32, modifiers u32) {
	mut flags := 0
	if modifiers & platform.mod_super != 0 { flags |= 1 }
	if modifiers & platform.mod_shift != 0 { flags |= 2 }
	if modifiers & platform.mod_alt != 0 { flags |= 4 }
	if modifiers & platform.mod_control != 0 { flags |= 8 }
	key := match characters {
		'\x7f' { platform.key_backspace }
		'\r' { platform.key_enter }
		'\t', '\x19' { platform.key_tab }
		'\x1b' { platform.key_escape }
		'\uf700' { platform.key_up }
		'\uf701' { platform.key_down }
		'\uf702' { platform.key_left }
		'\uf703' { platform.key_right }
		'\uf708' { platform.key_f5 }
		'\uf70d' { platform.key_f10 }
		'\uf729' { platform.key_home }
		'\uf72b' { platform.key_end }
		else { if characters.len == 1 { u64(characters[0]) } else { u64(0) } }
	}
	assert C.zp_test_post_key(characters.str, virtual_key, flags) != 0
	// insertText commits the shifted character itself. Only a direct space
	// retains its modifiers for sidebar commands.
	committed := key < 0xff00 && modifiers & (platform.mod_super | platform.mod_control) == 0
	expected := if committed && key != ` ` { u32(0) } else { modifiers }
	pump_appkit_until(mut editor, &platform.Event{ kind: .key_down, key: key, modifiers: expected, text: characters.clone() })
}

@[params]
struct AppKitPointer {
	button int = 1
	count int = 1
	option bool
	posted bool
}

fn appkit_pointer(mut editor editorui.Editor, kind platform.EventKind, x f64, y f64, opts AppKitPointer) {
	pressed := int(kind == .mouse_down)
	sent := match opts.button {
		0 { C.zp_test_post_mouse_move(x, y) }
		2 { C.zp_test_post_middle_click(x, y, pressed) }
		3 { C.zp_test_post_right_click(x, y) }
		else {
			if opts.posted {
				if kind == .mouse_move { C.zp_test_post_drag(x, y) } else { C.zp_test_post_click(x, y, opts.count, pressed) }
			} else if kind == .mouse_move {
				C.zp_test_send_primary_drag(x, y, int(opts.option))
			} else {
				C.zp_test_send_primary_click(x, y, pressed, int(opts.option))
			}
		}
	}
	assert sent != 0
	pump_appkit_until(mut editor, &platform.Event{
		kind: kind
		x: x
		y: y
		button: opts.button
		click_count: if kind == .mouse_down { opts.count } else { 0 }
		modifiers: if opts.option { platform.mod_alt } else { 0 }
	})
}

@[params]
struct AppKitScrollLocation {
	x f64 = 120
	y f64 = 150
}

fn appkit_scroll(mut editor editorui.Editor, horizontal int, vertical int, at AppKitScrollLocation) {
	assert C.zp_test_send_scroll(horizontal, vertical, at.x, at.y) != 0
	pump_appkit_until(mut editor, &platform.Event{
		kind: .scroll
		x: at.x
		y: at.y
		wheel_x: horizontal
		wheel_y: vertical
	})
}

// The bridge calls scrollWheel: synchronously. Dispatch earlier input in
// order, but paint only once the requested scroll has reached the editor.
fn pump_queued_scroll(mut editor editorui.Editor, expected &platform.Event) {
	mut seen := 0
	mut last := platform.Event{}
	for {
		event := editor.window.poll(0) or { panic(err) }
		if event.kind == .none { break }
		editor.handle_event(&event) or { panic(err) }
		if event.kind != .scroll { continue }
		if event.wheel_x == expected.wheel_x && event.wheel_y == expected.wheel_y
			&& math.abs(event.x - expected.x) <= 0.5 && math.abs(event.y - expected.y) <= 0.5 {
			if editor.running { editor.frame() or { panic(err) } }
			return
		}
		seen++
		last = platform.Event{ x: event.x, y: event.y, wheel_x: event.wheel_x, wheel_y: event.wheel_y }
	}
	missing := 'Missing AppKit scroll: horizontal=${expected.wheel_x} vertical=${expected.wheel_y} at (${expected.x}, ${expected.y})'
	if seen == 0 { panic('${missing}, no scroll queued') }
	panic('${missing}, saw ${seen}, last horizontal=${last.wheel_x} vertical=${last.wheel_y} at (${last.x}, ${last.y})')
}

// Dispatch intervening events until the requested input reaches the editor.
fn pump_appkit_until(mut editor editorui.Editor, expected &platform.Event) {
	if expected.kind == .scroll {
		pump_queued_scroll(mut editor, expected)
		return
	}
	deadline := time.sys_mono_now() + 5_000_000_000
	for time.sys_mono_now() < deadline {
		event := editor.window.poll(10) or { panic(err) }
		editor.handle_event(&event) or { panic(err) }
		if editor.running { editor.frame() or { panic(err) } }
		if event.kind != expected.kind { continue }
		if event.kind == .key_down {
			if event.key != expected.key || event.modifiers != expected.modifiers { continue }
			if event.key == 0 && event.text != expected.text { continue }
		} else if event.kind in [.mouse_down, .mouse_up, .mouse_move] {
			if math.abs(event.x - expected.x) > 0.5 || math.abs(event.y - expected.y) > 0.5 { continue }
			if event.button != expected.button || event.modifiers != expected.modifiers
				|| event.click_count != expected.click_count { continue }
		}
		return
	}
	panic('Missing AppKit event: ${expected.kind} key=${expected.key} text=${expected.text.bytes()} modifiers=${expected.modifiers} button=${expected.button} clicks=${expected.click_count} at (${expected.x}, ${expected.y})')
}

fn check_line_paste(mut editor editorui.Editor, reference &string, expected &string) {
	editor.window.set_clipboard(reference) or { panic(err) }
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, `v`, platform.mod_super, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, `c`, platform.mod_super, '')
	assert live_clipboard() == *expected
	send(mut editor, platform.key_escape, 0, '')
}

fn check_scroll_after_interruption(mut editor editorui.Editor) {
	assert C.zp_test_send_trackpad_scroll(0, 12, 0, 180, 160) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 180, y: 160, wheel_y: 1.0 / 3.0 })
}

fn check_live_selection_drag_scroll(mut editor editorui.Editor, path &string) {
	fixture := os.join_path(os.dir(*path), 'appkit-drag in @scroll.txt:42')
	long_line := '0123456789'.repeat(16)
	os.write_file(fixture, '${long_line}\n' + 'scroll row\n'.repeat(40)) or { panic(err) }
	editor.open_path(fixture.clone()) or { panic(err) }
	editor.frame() or { panic(err) }
	bottom := f64(editor.window.height - 40)
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 1, 123)
	// Queue a drag at the anchor before the one at the bottom edge.
	assert C.zp_test_send_primary_drag(editor.text_left() + 1, 123, 0) != 0
	appkit_pointer(mut editor, .mouse_move, editor.text_left() + 1, bottom)
	before := editor.document().cursor
	assert before > 0
	time.sleep(130 * time.millisecond)
	pump_appkit(mut editor, .none)
	assert editor.document().cursor > before && editor.document().anchor == 0
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 1, bottom)

	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.frame() or { panic(err) }
	right := f64(editor.window.width - 10)
	y := 112 + editor.row_height() * 0.75
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 1, y)
	appkit_pointer(mut editor, .mouse_move, right, y)
	horizontal_before := editor.document().cursor
	time.sleep(130 * time.millisecond)
	pump_appkit(mut editor, .none)
	assert editor.document().cursor > horizontal_before && editor.document().position(editor.document().cursor).row == 0
	appkit_pointer(mut editor, .mouse_up, right, y)

	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.frame() or { panic(err) }
	// A net 16 trackpad pixels moves the text by half a 40-point wheel step.
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 21, y)
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 21, y)
	expected_column := editor.document().cursor
	assert expected_column > 0
	assert C.zp_test_send_trackpad_scroll(24, 4, 1, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_x: 0.75 })
	assert C.zp_test_send_trackpad_scroll(-8, 4, 0, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_x: -0.25 })
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 1, y)
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 1, y)
	assert editor.document().cursor == expected_column

	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.frame() or { panic(err) }
	appkit_scroll(mut editor, 100, 0)
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 1, y)
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 1, y)
	assert editor.document().cursor > long_line.len / 2 && editor.document().cursor < long_line.len

	send(mut editor, platform.key_home, platform.mod_control, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	editor.frame() or { panic(err) }
	bar_y := f64(editor.window.height - 34)
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 10, bar_y)
	appkit_pointer(mut editor, .mouse_move, right + 6, bar_y)
	appkit_pointer(mut editor, .mouse_up, right + 6, bar_y)
	assert editor.document().cursor == 1 && editor.document().selected_text() == '0'
	// Past the line's end, left of the 15-point vertical scrollbar.
	appkit_pointer(mut editor, .mouse_down, right - 12, y)
	appkit_pointer(mut editor, .mouse_up, right - 12, y)
	assert editor.document().cursor == long_line.len

	selected := editor.document().selected_text()
	cursor := editor.document().cursor
	scrollbar_x := f64(editor.window.width - 4)
	appkit_pointer(mut editor, .mouse_down, scrollbar_x, 123)
	appkit_pointer(mut editor, .mouse_move, scrollbar_x, bottom)
	appkit_pointer(mut editor, .mouse_up, scrollbar_x, bottom)
	assert editor.document().cursor == cursor && editor.document().selected_text() == selected
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	scrollbar_row := editor.document().position(editor.document().cursor).row
	assert scrollbar_row > 20
	send(mut editor, platform.key_home, platform.mod_control, '')
	editor.frame() or { panic(err) }
	// A smaller queued wheel event must not finish the wait. Hit-test
	// synchronously so another poll cannot consume a missed scroll.
	assert C.zp_test_send_scroll(0, 1, 120, 150) != 0
	appkit_scroll(mut editor, 0, 100)
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: 36, y: 123 }) or { panic(err) }
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: 36, y: 123 }) or { panic(err) }
	assert editor.document().position(editor.document().cursor).row == scrollbar_row
	appkit_scroll(mut editor, 0, -100)
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().selected_text() == long_line + '\n'
	// A partial row up must leave the next wheel step at three rows down.
	assert C.zp_test_send_trackpad_scroll(0, -8, 1, 120, 150) != 0
	appkit_scroll(mut editor, 0, 1)
	// The next two eight-pixel movements should accumulate one fresh row.
	assert C.zp_test_send_trackpad_scroll(0, 8, 0, 120, 150) != 0
	assert C.zp_test_send_trackpad_scroll(0, 8, 0, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_y: 1.0 / 3.0 })
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().anchor).row == 4
	// A new gesture must not inherit the remaining half row down.
	assert C.zp_test_send_trackpad_scroll(0, -12, 1, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_y: -1.0 / 3.0 })
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().anchor).row == 3
	// Momentum needs the eighth of a row left by the 12-pixel gesture.
	assert C.zp_test_end_touch() != 0
	assert C.zp_test_begin_momentum(0, -10, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_y: -1.0 / 3.0 })
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().anchor).row == 2
	// Deliver the final whole row at the gesture origin before clearing it.
	assert C.zp_test_end_momentum(-18) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_y: -1.0 / 3.0 })
	// A changed event can arrive without a local begin. After interruption
	// it must use its own location and start with no fractional row.
	check_scroll_after_interruption(mut editor)
	assert C.zp_test_send_trackpad_scroll(0, -8, 1, 120, 150) != 0
	assert C.zp_test_end_touch() != 0
	check_scroll_after_interruption(mut editor)
	assert C.zp_test_send_trackpad_scroll(0, -8, 1, 120, 150) != 0
	assert C.zp_test_cancel_scroll() != 0
	check_scroll_after_interruption(mut editor)
	assert C.zp_test_send_trackpad_scroll(0, -8, 1, 120, 150) != 0
	assert C.zp_test_cycle_window_focus() != 0
	check_scroll_after_interruption(mut editor)
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().anchor).row == 5
	// Only the third delta completes a row. Momentum still belongs to the
	// original location even after the pointer moves.
	assert C.zp_test_send_trackpad_scroll(0, -4, 1, 120, 150) != 0
	assert C.zp_test_end_touch() != 0
	assert C.zp_test_begin_momentum(0, -6, 180, 160) != 0
	assert C.zp_test_continue_momentum(-8, 180, 160) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_y: -1.0 / 3.0 })
	// Direct input interrupts momentum without an explicit end or begin.
	check_scroll_after_interruption(mut editor)
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().anchor).row == 5
	appkit_scroll(mut editor, 0, 100)
	appkit_pointer(mut editor, .mouse_down, 36, 123)
	appkit_pointer(mut editor, .mouse_up, 36, 123)
	assert editor.document().position(editor.document().cursor).row == scrollbar_row
	status_x := editor.status_position_x() or { panic(err) }
	status_y := f64(editor.window.height - 13)
	appkit_pointer(mut editor, .mouse_down, status_x, status_y)
	appkit_pointer(mut editor, .mouse_up, status_x, status_y)
	assert editor.prompt == .go_to_line
	appkit_key(mut editor, '2', 19, 0)
	appkit_key(mut editor, '-', 27, 0)
	appkit_key(mut editor, '3', 20, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().selected_text() == 'scroll row\nscroll row\n'
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, 0, 0, '4:2')
	send(mut editor, `a`, platform.mod_super, '')
	C.zp_test_use_private_clipboard()
	defer { C.zp_test_release_private_clipboard() }
	for rejected in [' \t\r\n', '2:1\n3:2', '\x1b[31m \x1b[0m', '\x1b[1m2\n3\x1b[m',
		'\x1b]8;;file:///tmp/a\x07\x1b]8;;\x07', '\x1b]8;;a\nb\x07notes.txt:1:3'] {
		editor.window.set_clipboard(&rejected) or { panic(err) }
		send(mut editor, `v`, platform.mod_super, '')
		pump_appkit(mut editor, .clipboard)
		assert editor.status.contains('one nonempty line')
	}
	address := '\r\n  5:3\t\r\n'
	editor.window.set_clipboard(&address) or { panic(err) }
	send(mut editor, `v`, platform.mod_super, '')
	pump_appkit(mut editor, .clipboard)
	assert editor.status == '' && editor.document().selected_text() == 'scroll row\nscroll row\n'
	send(mut editor, `z`, platform.mod_super, '')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(3, 1)
	send(mut editor, `l`, platform.mod_control, '')
	send(mut editor, `v`, platform.mod_super, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == editor.document().offset_at(4, 2)
	println('editor integration: AppKit pastes one address and preserves the draft on rejected input')
	send(mut editor, `l`, platform.mod_control, '')
	other := '${fixture}.other:8:3'
	editor.window.set_clipboard(&other) or { panic(err) }
	send(mut editor, `v`, platform.mod_super, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .go_to_line && editor.document().cursor == editor.document().offset_at(4, 2)
	send(mut editor, `a`, platform.mod_super, '')
	link := editorapp.local_file_url(&fixture, editorapp.FileLocation{ line: 6, end_line: 7 }) or { panic(err) }
	editor.window.set_clipboard(&link) or { panic(err) }
	send(mut editor, `v`, platform.mod_super, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().cursor == editor.document().line_start(5)
	assert editor.document().anchor == editor.document().line_start(7)
	println('editor integration: AppKit extracts active file locations from local links')
	base := editorapp.local_file_url(&fixture, none) or { panic(err) }
	for pair in [
		[base + '#L8C1', '8:1'],
		[base + '#L8', '8'],
		['at async run (${base}:8:1)', '8:1'],
		['at ${base}:5:3', '5:3'],
		['at ${base}:5', '5'],
		['run@${base}:8', '8'],
		['run@${base}:8:1', '8:1'],
		['run@${fixture}:8:1', '8:1'],
		['run@${fixture}:8', '8'],
		['at App.Run() in ${fixture}:line 8', '8'],
		['thrown in ${fixture} on line 8', '8'],
		['PHP Notice: missing in ${fixture} on line 9', '9'],
		['@${base}:5:3', '5:3'],
		['run@${base}.other:8:1', 'run@${base}.other:8:1'],
		['at ${base}.other:8:1', 'at ${base}.other:8:1'],
		['"${base}#L8C1"', '8:1'],
		['"${fixture}":8:3', '8:3'],
		[base + '#L8%431', '8:1'],
		['${fixture}#L6-L7', '6-7'],
		['${fixture}:8:1:\tnote: see here', '8:1'],
		['${fixture}.other#L8C1', '${fixture}.other#L8C1'],
	] {
		check_line_paste(mut editor, &pair[0], &pair[1])
	}
	println('editor integration: AppKit preserves explicit first columns in pasted local links')
	appkit_key(mut editor, 'w', 13, platform.mod_super)
}

fn check_live_macos_appearance(mut editor editorui.Editor, directory &string) ! {
	narrow := 'iiii'
	wide := 'MMMM'
	size := editorui.default_editor_font_size
	// Zed's 1.618 line height, rounded to whole points like its rows.
	assert size == 15 && editor.row_height() == 24
	assert editor.window.measure_text(&narrow, size)!.width == editor.window.measure_text(&wide, size)!.width
	assert editor.window.measure_ui_text(&narrow, size)!.width < editor.window.measure_ui_text(&wide, size)!.width
	assert C.zp_test_set_dark_appearance(0) != 0
	assert !editor.window.prefers_dark_appearance()
	editor.frame()!
	light := os.join_path(*directory, 'light.png')
	editor.window.save_png(&light)!
	assert C.zp_test_set_dark_appearance(1) != 0
	assert editor.window.prefers_dark_appearance()
	editor.frame()!
	dark := os.join_path(*directory, 'dark.png')
	editor.window.save_png(&dark)!
	assert os.read_bytes(dark)! != os.read_bytes(light)!
	assert C.zp_test_set_dark_appearance(-1) != 0
	editor.frame()!
	println('editor integration: AppKit switches light and dark editor appearance and uses distinct buffer and UI fonts')
}

fn check_live_project_cut_paste(directory &string) ! {
	project := os.join_path(*directory, 'AppKit project cut')
	folder := os.join_path(project, 'target')
	os.mkdir_all(folder)!
	original := os.join_path(project, 'notes.txt')
	os.write_file(original, 'notes')!
	window := platform.open('Zed V project cut test', 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' draft')
	reveal_active_project_file(mut editor)
	editor.frame()!
	C.zp_test_use_private_clipboard()
	defer { C.zp_test_release_private_clipboard() }
	appkit_key(mut editor, 'x', 7, platform.mod_super)
	canonical := os.real_path(original.clone())
	assert os.exists(original), editor.status
	assert C.zp_test_clipboard_matches(canonical.str) != 0, 'expected ${canonical}, got ${live_clipboard()} (${editor.status})'
	send(mut editor, platform.key_home, 0, '')
	appkit_key(mut editor, 'v', 9, platform.mod_super)
	moved := os.join_path(folder, 'notes.txt')
	assert editor.document().path == os.real_path(moved) && editor.document().is_dirty()
	assert editor.document().text() == 'notes draft' && !os.exists(original)
	revised_stem := os.file_name(directory.clone()) + '-revised'
	send(mut editor, platform.key_f2, 0, '')
	send(mut editor, 0, 0, revised_stem.clone())
	send(mut editor, platform.key_enter, 0, '')
	revised := os.join_path(folder, revised_stem + '.txt')
	assert editor.document().path == os.real_path(revised) && editor.document().is_dirty()
	appkit_key(mut editor, 's', 1, platform.mod_super)
	assert os.read_file(revised.clone())! == 'notes draft'
	reveal_active_project_file(mut editor)
	for path in [&moved, &original] {
		appkit_key(mut editor, 'z', 6, platform.mod_super)
		assert editor.document().path == os.real_path((*path).clone()), editor.status
		assert os.read_file((*path).clone())! == 'notes draft'
	}
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' saved again')
	appkit_key(mut editor, 's', 1, platform.mod_super)
	reveal_active_project_file(mut editor)
	for path in [&moved, &revised] {
		appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
		assert editor.document().path == os.real_path((*path).clone()), editor.status
		assert os.read_file((*path).clone())! == 'notes draft saved again'
	}
	appkit_key(mut editor, '\x7f', 51, platform.mod_super)
	assert !os.exists(revised)
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert os.exists(revised), editor.status
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert !os.exists(revised) && os.read_file(moved)! == 'notes draft saved again'
	send(mut editor, platform.key_f2, 0, '')
	send(mut editor, 0, 0, 'kept')
	send(mut editor, platform.key_enter, 0, '')
	appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
	assert editor.status == 'No project action to redo.'
	assert editor.document().path == os.real_path(os.join_path(folder, 'kept.txt'))
	println('editor integration: AppKit Undo and Redo interleave Cut and Paste, Rename, Save, and Trash without losing edits')
}

fn check_live_project_trash(directory &string) ! {
	project := os.join_path(*directory, 'AppKit project trash')
	unique := os.file_name(directory.clone())
	folder := os.join_path(project, '${unique}-café folder')
	file := os.join_path(project, '${unique}-file.txt')
	nested := os.join_path(folder, 'nested.txt')
	os.mkdir_all(folder)!
	os.write_file(file, 'file')!
	os.write_file(nested, 'folder')!
	os.write_file(os.join_path(folder, 'closed.txt'), 'folder')!
	defer {
		if !os.exists(file) { C.zp_test_restore_trashed_fixture(file.str) }
		if !os.exists(folder) { C.zp_test_restore_trashed_fixture(folder.str) }
	}
	window := platform.open('Zed V project Trash test', 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	find_project_text(mut editor, 'folder')
	original_matches := editor.project_match_paths()
	assert original_matches.len == 2
	send(mut editor, `1`, platform.mod_super, '')
	editor.open_path(file.clone())!
	reveal_active_project_file(mut editor)
	editor.frame()!
	C.zp_test_answer_alerts(0, 0)
	appkit_key(mut editor, '\x7f', 51, 0)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0
	assert os.exists(file)
	appkit_key(mut editor, '\x7f', 51, platform.mod_super)
	assert !os.exists(file) && editor.document().disk_status() == .missing
	os.write_file(file, 'new occupant')!
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.status.contains('Cannot restore'), editor.status
	assert os.read_file(file.clone())! == 'new occupant'
	os.rm(file)!
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert os.exists(file), editor.status
	assert os.read_file(file.clone())! == 'file'
	assert editor.document().disk_status() == .current
	C.zp_test_answer_alerts(0, 0)
	appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0 && os.exists(file)
	C.zp_test_answer_alerts(1, 0)
	appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0 && !os.exists(file)

	editor.open_path(nested.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' draft')
	editor.frame()!
	// The folder's row, below the root's header row and the title bar.
	appkit_pointer(mut editor, .mouse_down, project_left(editor.window.width) + 55, 85, button: 3)
	assert editor.prompt == .project_menu
	// Zed's folder menu ends with Trash, Delete, Expand All and Collapse All.
	send(mut editor, platform.key_end, 0, '')
	for _ in 0 .. 3 { send(mut editor, platform.key_up, 0, '') }
	C.zp_test_answer_alerts(1, 0)
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0
	assert !os.exists(folder) && editor.document().disk_status() == .missing
	settle_project_search(mut editor)
	assert editor.project_match_paths() == [original_matches[1]]
	assert editor.document().is_dirty() && editor.document().text() == 'folder draft'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert os.exists(nested), editor.status
	settle_project_search(mut editor)
	assert editor.project_match_paths() == original_matches
	assert os.read_file(nested.clone())! == 'folder'
	assert editor.document().disk_status() == .current && editor.document().text() == 'folder draft'
	assert !os.exists(file)
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert os.read_file(file.clone())! == 'file'
	println('editor integration: AppKit Trash, Undo, and Redo preserve open edits and refuse to overwrite existing files')
}

fn check_live_creation_history(directory &string) ! {
	project := os.join_path(*directory, 'AppKit creation history')
	os.mkdir_all(project.clone())!
	folder := os.join_path(project, 'drafts')
	file := os.join_path(folder, 'note.txt')
	copy := os.join_path(folder, 'note copy.txt')
	defer {
		if !os.exists(folder) { C.zp_test_restore_trashed_fixture(folder.str) }
		if !os.exists(file) { C.zp_test_restore_trashed_fixture(file.str) }
		if !os.exists(copy) { C.zp_test_restore_trashed_fixture(copy.str) }
	}
	window := platform.open('Zed V creation history', 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	open_command_palette(mut editor, 'new folder in project')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'drafts')
	send(mut editor, platform.key_enter, 0, '')
	assert os.is_dir(folder), editor.status
	send(mut editor, `n`, platform.mod_super, '')
	send(mut editor, 0, 0, 'note.txt')
	send(mut editor, platform.key_enter, 0, '')
	assert os.exists(file), editor.status
	send(mut editor, 0, 0, 'draft')
	send(mut editor, `s`, platform.mod_super, '')
	reveal_active_project_file(mut editor)
	send(mut editor, `d`, platform.mod_super, '')
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry && os.exists(copy)
	send(mut editor, platform.key_escape, 0, '')
	// Save the original through its tab and the closed copy through the
	// search buffer. Both writes must keep creation history usable.
	editor.focus_document()
	assert editor.document().path == os.real_path(copy)
	send(mut editor, `w`, platform.mod_super, '')
	find_project_text(mut editor, 'draft')
	send(mut editor, `h`, platform.mod_super | platform.mod_shift, '')
	send(mut editor, 0, 0, 'revised')
	send(mut editor, platform.key_enter, platform.mod_super, '')
	send(mut editor, `s`, platform.mod_super, '')
	assert os.read_file(file)! == 'revised' && os.read_file(copy)! == 'revised'
	send(mut editor, `1`, platform.mod_super, '')
	send(mut editor, `e`, platform.mod_control | platform.mod_shift, '')
	editor.frame()!
	for path in [copy, file, folder] {
		C.zp_test_answer_alerts(1, 0)
		appkit_key(mut editor, 'z', 6, platform.mod_super)
		assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0
		assert !os.exists(path), editor.status
	}
	for path in [folder, file, copy] {
		appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
		assert os.exists(path), editor.status
	}
	assert os.read_file(file)! == 'revised' && os.read_file(copy)! == 'revised'
}

fn check_live_project_paste(directory &string) ! {
	project := os.join_path(*directory, 'AppKit project paste')
	destination := os.join_path(project, 'target')
	os.mkdir_all(destination)!
	original := os.join_path(project, 'notes.txt')
	os.write_file(original, 'saved notes')!
	window := platform.open('Zed V project paste test', 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.open_path(original.clone())!
	reveal_active_project_file(mut editor)
	editor.frame()!
	C.zp_test_use_private_clipboard()
	defer { C.zp_test_release_private_clipboard() }
	// Queue End first. It selects notes.txt, the last entry, and must
	// not satisfy the wait for Copy.
	assert C.zp_test_post_key(c'\uf72b', 119, 0) != 0
	appkit_key(mut editor, 'c', 8, platform.mod_super)
	canonical := os.real_path(original)
	assert C.zp_test_clipboard_matches(canonical.str) != 0, 'expected ${canonical}, got ${live_clipboard()} (${editor.status})'
	send(mut editor, platform.key_home, 0, '')
	appkit_key(mut editor, 'v', 9, platform.mod_super)
	assert editor.project_duplicate_pending()
	wait_for_project_duplicate(mut editor)!
	pasted := os.join_path(destination, 'notes.txt')
	defer {
		if !os.exists(pasted) { C.zp_test_restore_trashed_fixture(pasted.str) }
	}
	assert os.read_file(pasted)! == 'saved notes'
	// Saving replaces the inode. Undo must still target the copy.
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' edited')
	send(mut editor, `s`, platform.mod_super, '')
	// Save As to the same path replaces the copy's inode again.
	send(mut editor, 0, 0, ' again')
	C.zp_test_select_save_paths(pasted.str, unsafe { nil }, 1)
	appkit_key(mut editor, 's', 1, platform.mod_super | platform.mod_shift)
	parent := os.real_path(destination)
	assert C.zp_test_finish_save_selection(parent.str, c'notes.txt', 1) != 0
	assert os.read_file(pasted)! == 'saved notes edited again'
	reveal_active_project_file(mut editor)
	C.zp_test_answer_alerts(0, 0)
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0 && os.exists(pasted)
	C.zp_test_answer_alerts(1, 0)
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0 && !os.exists(pasted)
	assert os.read_file(original)! == 'saved notes'
	appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
	assert os.read_file(pasted)! == 'saved notes edited again'
	// Overwriting the copy from a different tab must keep Undo on the destination.
	editor.focus_document()
	send(mut editor, `w`, platform.mod_super, '')
	editor.open_path(original.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' replacement')
	C.zp_test_select_save_paths(pasted.str, unsafe { nil }, 1)
	appkit_key(mut editor, 's', 1, platform.mod_super | platform.mod_shift)
	root := os.real_path(project)
	assert C.zp_test_finish_save_selection(root.str, c'notes.txt', 1) != 0
	assert os.read_file(pasted)! == 'saved notes replacement'
	reveal_active_project_file(mut editor)
	C.zp_test_answer_alerts(1, 0)
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert C.zp_test_finish_alerts(c'Trash', c'', 1, 1) != 0
	assert !os.exists(pasted), editor.status
	assert os.read_file(original)! == 'saved notes'
	appkit_key(mut editor, 'Z', 6, platform.mod_super | platform.mod_shift)
	assert os.read_file(pasted)! == 'saved notes replacement'
	println('editor integration: native AppKit project Copy and Paste copy a file into the selected folder')
}

fn check_live_copy_paths(directory &string) ! {
	project := os.join_path(*directory, 'AppKit path at clipboard project')
	os.mkdir(project)!
	root := os.real_path(project)
	source := os.join_path(root, 'src')
	folder := os.join_path(source, '資料')
	os.mkdir_all(folder)!
	file := os.join_path(folder, 'report #50%.txt')
	active := os.join_path(root, 'notes.txt')
	os.write_file(file, 'report')!
	os.write_file(active, 'notes')!
	window := platform.open('Zed V copy paths test', 1000, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 1000, 420)!
	defer { editor.window.drop() }
	editor.open_path(root.clone())!
	editor.open_path(file.clone())!
	editor.open_path(active.clone())!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' draft')
	editor.frame()!
	C.zp_test_use_private_clipboard()
	defer { C.zp_test_release_private_clipboard() }

	for pair in [
		['./notes.txt:1-3', '1-3'],
		['In file included from ${active}:12:3,', '12:3'],
		['In file included from ./notes.txt:7:', '7'],
		['                 from notes.txt:5:2:', '5:2'],
		['from notes.txt:42,', '42'],
		['from notes.txt:0:', 'from notes.txt:0:'],
		['from notes.txt:7:0,', 'from notes.txt:7:0,'],
		['from notes.txt:5', 'from notes.txt:5'],
		['In file included from other.txt:2:', 'In file included from other.txt:2:'],
		["from notes.txt:5:in 'run': failed,", '5'],
		['[ERROR] ${active}:[12,3] cannot find symbol', '12:3'],
		['[12:34:56] [WARNING]\t./notes.txt:[7,1] deprecated', '7:1'],
		['notes.txt:[2,4]', '2:4'],
		['[ERROR] other.txt:[3,2]', '[ERROR] other.txt:[3,2]'],
		['notes.txt:[0,2]', 'notes.txt:[0,2]'],
		['notes.txt:[3,4294967296]', 'notes.txt:[3,4294967296]'],
		['notes.txt:[3,]', 'notes.txt:[3,]'],
		['notes.txt:[3,2]extra', 'notes.txt:[3,2]extra'],
		['1>notes.txt(12,3): error CS1002: missing', '12:3'],
		['[12:34:56] ./notes.txt:7:1: warning: unused', '7:1'],
		['[00:00:00]\t12>  "${active}":3:2', '3:2'],
		['[23:59:59] --> notes.txt:4:1', '4:1'],
		['[24:00:00] notes.txt:3', '[24:00:00] notes.txt:3'],
		['[10:60:00] notes.txt:3', '[10:60:00] notes.txt:3'],
		['[build] notes.txt:3', '[build] notes.txt:3'],
		['1>other.txt:3:2', '1>other.txt:3:2'],
		['2>notes.txt:0', '2>notes.txt:0'],
		['\x1b[1;34mnotes.txt\x1b[0m:\x1b[32m12:3\x1b[m: error: missing', '12:3'],
		['\x1b[38:2::1:2:3m  #L8C1  \x1b[0m', '#L8C1'],
		['\x1b[31mother.txt:1:2\x1b[0m', 'other.txt:1:2'],
		['\x1b]8;id=7;file:///tmp/other\x07notes.txt:12:3\x1b]8;;\x07', '12:3'],
		['\x1b]8;;https://example.org\x1b\\\x1b[34mnotes.txt\x1b[m\x1b]8;;\x1b\\:7:2', '7:2'],
		['\x1b]8;;file://${active}#L3\x07other.txt:2\x1b]8;;\x07', 'other.txt:2'],
		['\x1b]8;;unfinished', '\x1b]8;;unfinished'],
		['\x1b]8;bad\x07', '\x1b]8;bad\x07'],
		['\x1b[31', '\x1b[31'],
		['\x1b[2Knotes.txt:1:2', '\x1b[2Knotes.txt:1:2'],
		['Breakpoint 1: where = app`main + 12 at notes.txt:2:5, address = 0x100000334', '2:5'],
		['  1.2: where = app`run(s=" at ") at ${active}:7, address = app[0x123], unresolved, hit count = 0', '7'],
		['Breakpoint 1: where = f at other.txt:3, address = 0x12', 'Breakpoint 1: where = f at other.txt:3, address = 0x12'],
		['1.: where = f at notes.txt:7, address = 0x12', '1.: where = f at notes.txt:7, address = 0x12'],
		['1.2: where = f at notes.txt:0, address = 0x12', '1.2: where = f at notes.txt:0, address = 0x12'],
		['Breakpoint 1: where = f at notes.txt:2:5', 'Breakpoint 1: where = f at notes.txt:2:5'],
		['Line 3 of "${active}" starts at address 0x768 <main> and ends at 0x76c <main+4>.', '3'],
		['Line 2 of "./notes.txt" is at address 0x768 <main> but contains no code.', '2'],
		['Line 0 of "notes.txt" starts at address 0x1', 'Line 0 of "notes.txt" starts at address 0x1'],
		['Line 7 of "notes.txt.old" is at address 0x1', 'Line 7 of "notes.txt.old" is at address 0x1'],
		['Line 7 of "notes.txt" is at address 0x1Z', 'Line 7 of "notes.txt" is at address 0x1Z'],
		['Line 7 of "notes.txt" is blank', 'Line 7 of "notes.txt" is blank'],
		['Breakpoint 1 at 0x768: file ${active}, line 42.', '42'],
		['Temporary breakpoint 2 at 0xABC: file ./notes.txt, line 7.', '7'],
		['1.1                         y   0x0000000000000768 in run at ${active}:1', '1'],
		['1.2\tn\t0x788 in run at notes.txt:7', '7'],
		['12.34  y-  0xABC in run at ./notes.txt:42', '42'],
		['1 breakpoint keep y <MULTIPLE>', '1 breakpoint keep y <MULTIPLE>'],
		['1.2 y 0x788 in run at other.txt:1', '1.2 y 0x788 in run at other.txt:1'],
		['1. y 0x788 in run at notes.txt:1', '1. y 0x788 in run at notes.txt:1'],
		['1.2 x 0x788 in run at notes.txt:1', '1.2 x 0x788 in run at notes.txt:1'],
		['1 y 0x788 in run at notes.txt:1', '1 y 0x788 in run at notes.txt:1'],
		['1       breakpoint     keep y   0x0000000000000768 in main at ${active}:2', '2'],
		['2\tbreakpoint\tdel  n   0x768 in run at notes.txt:9', '9'],
		['Breakpoint 1 at 0x: file notes.txt, line 2.', 'Breakpoint 1 at 0x: file notes.txt, line 2.'],
		['Breakpoint 1 at 0x1: file notes.txt, line 0.', 'Breakpoint 1 at 0x1: file notes.txt, line 0.'],
		['Breakpoint 1 at 0x1: file other.txt, line 2.', 'Breakpoint 1 at 0x1: file other.txt, line 2.'],
		['1 breakpoint keep y 0x1 in f at other.txt:2', '1 breakpoint keep y 0x1 in f at other.txt:2'],
		['1 breakpoint keep y 0xZ in f at notes.txt:2', '1 breakpoint keep y 0xZ in f at notes.txt:2'],
		['Breakpoint 1, main () at ${active}:42', '42'],
		['Temporary breakpoint 2, run () at ./notes.txt:7', '7'],
		['Thread 2 "my worker" hit Breakpoint 1.3, run (s=" at ") at ${active}:8:2', '8:2'],
		['Thread 1 hit Temporary breakpoint 3, main () at notes.txt:9', '9'],
		['Breakpoint 1, run () at other.txt:2', 'Breakpoint 1, run () at other.txt:2'],
		['Breakpoint 1., run () at notes.txt:2', 'Breakpoint 1., run () at notes.txt:2'],
		['Breakpoint 1 run () at notes.txt:2', 'Breakpoint 1 run () at notes.txt:2'],
		['Thread x hit Breakpoint 1, f () at notes.txt:2', 'Thread x hit Breakpoint 1, f () at notes.txt:2'],
		['#0  main () at ${active}:42', '42'],
		['#12  0x123 in run (s=" at ") at ./notes.txt:7:2', '7:2'],
		['* frame #0: 0x123 app`main at notes.txt:12:3', '12:3'],
		['  frame #1: app`run() at ${active}:7', '7'],
		['frame #0: run(s=") at ", f(2)) at ${active}:8:3', '8:3'],
		['frame #0: run at other at notes.txt:7', 'frame #0: run at other at notes.txt:7'],
		['#1 run () at other() at notes.txt:2', '#1 run () at other() at notes.txt:2'],
		['#1 run () at other.txt:2', '#1 run () at other.txt:2'],
		['#1 message at notes.txt:2', '#1 message at notes.txt:2'],
		['frame #x: run at notes.txt:2', 'frame #x: run at notes.txt:2'],
		['frame #1 run at notes.txt:2', 'frame #1 run at notes.txt:2'],
		['frame #1: run at notes.txt:0', 'frame #1: run at notes.txt:0'],
		['#0 ${active}(42): run()', '42'],
		['#12  ./notes.txt(7): App->run()', '7'],
		['  thrown in ${active} on line 12', '12'],
		['PHP Warning:  missing key in array in ${active} on line 42', '42'],
		['Parse error: unexpected token in ./notes.txt on line 7', '7'],
		['PHP Fatal error: failed in notes.txt on line 3', '3'],
		['Warning: bad in notes.txt on line 0', 'Warning: bad in notes.txt on line 0'],
		['Notice: bad in other.txt on line 4', 'Notice: bad in other.txt on line 4'],
		['See code in notes.txt on line 3', 'See code in notes.txt on line 3'],
		['#x notes.txt(7): run()', '#x notes.txt(7): run()'],
		['#1 other.txt(7): run()', '#1 other.txt(7): run()'],
		['#1 notes.txt(0): run()', '#1 notes.txt(0): run()'],
		['thrown in notes.txt.old on line 7', 'thrown in notes.txt.old on line 7'],
		['thrown in notes.txt on line 7x', 'thrown in notes.txt on line 7x'],
		["\tfrom ${active}:42:in `run'", '42'],
		["from ./notes.txt:5:in 'block in run'", '5'],
		["notes.txt:7:in 'run': failed (RuntimeError)", '7'],
		["notes.txt:0:in 'run'", "notes.txt:0:in 'run'"],
		["notes.txt:3:in 'run", "notes.txt:3:in 'run"],
		["from other.txt:2:in 'run'", "from other.txt:2:in 'run'"],
		["from notes.txt.old:2:in 'run'", "from notes.txt.old:2:in 'run'"],
		['\t${active}:42 +0x1af', '42'],
		['./notes.txt:7\t+0xA0', '7'],
		['notes.txt:0 +0x1', 'notes.txt:0 +0x1'],
		['notes.txt:3 +0x', 'notes.txt:3 +0x'],
		['notes.txt:3 +0x1g', 'notes.txt:3 +0x1g'],
		['notes.txt:3+0x1', 'notes.txt:3+0x1'],
		['other.txt:3 +0x1', 'other.txt:3 +0x1'],
		['notes.txt:3:2: error: invalid +0x', '3:2'],
		['    at run (${active}:12:3)', '12:3'],
		['at ./notes.txt:1:4', '1:4'],
		['at run (${active}:12)', '12'],
		['at app.Main.run(notes.txt:12)', '12'],
		['   at App.Run(String name) in ${active}:line 42', '42'],
		['at App.Run() in ./notes.txt:line 7', '7'],
		['at App.Run() in other.txt:line 7', 'at App.Run() in other.txt:line 7'],
		['at App.Run() in notes.txt:line 0', 'at App.Run() in notes.txt:line 0'],
		['at App.Run() in notes.txt:line 7:2', 'at App.Run() in notes.txt:line 7:2'],
		['at App.Run() in notes.txt:line ', 'at App.Run() in notes.txt:line'],
		['at ./notes.txt:4', '4'],
		['@notes.txt:2', '2'],
		['at notes.txt:0', 'at notes.txt:0'],
		['at notes.txt:1:', 'at notes.txt:1:'],
		['at app.Main.run(other.txt:12)', 'at app.Main.run(other.txt:12)'],
		['at async notes.txt:2:1', '2:1'],
		['global code@${active}:3:1', '3:1'],
		['app.run@./notes.txt:4:2', '4:2'],
		['@notes.txt:2:1', '2:1'],
		['run@notes.txt:2:0', 'run@notes.txt:2:0'],
		['run@other.txt:2:1', 'run@other.txt:2:1'],
		['src/@notes.txt:2:1', 'src/@notes.txt:2:1'],
		['https://example.org/@notes.txt:2:1', 'https://example.org/@notes.txt:2:1'],
		['at run (notes.txt:1:0)', 'at run (notes.txt:1:0)'],
		['at run (notes.txt:1:2', 'at run (notes.txt:1:2'],
		['at notes.txt.old:1:3', 'at notes.txt.old:1:3'],
		['at run (other.txt:1:3)', 'at run (other.txt:1:3)'],
		['  File "${active}", line 12, in <module>', '12'],
		['File "./notes.txt", line 4', '4'],
		['File "notes.txt", line 0', 'File "notes.txt", line 0'],
		['File "notes.txt", line 3x', 'File "notes.txt", line 3x'],
		['File "notes.txt.old", line 3', 'File "notes.txt.old", line 3'],
		['  --> notes.txt:1:3', '1:3'],
		[':::  ./notes.txt:1:4', '1:4'],
		['-->\t"${active}":1:1', '1:1'],
		['--> other.txt:1:3', '--> other.txt:1:3'],
		['-->notes.txt:1:3', '-->notes.txt:1:3'],
		['::: notes.txt:1:0', '::: notes.txt:1:0'],
		['notes.txt(5)', '5'],
		['./notes.txt(1,3): error TS123: unknown name', '1:3'],
		['"${active}"(1:1) : warning: unused', '1:1'],
		['notes.txt:(1,2)', '1:2'],
		['notes.txt(1,２)', 'notes.txt(1,２)'],
		['notes.txt(1,0)', 'notes.txt(1,0)'],
		['notes.txt(4294967296)', 'notes.txt(4294967296)'],
		['notes.txt(1,2).bak', 'notes.txt(1,2).bak'],
		['notes.txt(1,2', 'notes.txt(1,2'],
		['other.txt(1,2)', 'other.txt(1,2)'],
		['"${active}":1:3: error: unknown "name"', '1:3'],
		['"./notes.txt:1-3"', '1-3'],
		["'notes.txt'#L1C2", '1:2'],
		['`notes.txt:1:4`', '1:4'],
		['"notes.txt:1:3', '"notes.txt:1:3'],
		['"other.txt":1:2', '"other.txt":1:2'],
		['./notes.txt:1:3: error: unknown name', '1:3'],
		['notes.txt:5: warning: unused variable', '5'],
		['notes.txt:1:4:', '1:4'],
		['notes.txt:1:0: error', 'notes.txt:1:0: error'],
		['notes.txt:1:2:3: error', 'notes.txt:1:2:3: error'],
		['other.txt:1:2: error', 'other.txt:1:2: error'],
		['./notes.txt#L1C1', '1:1'],
		['../notes.txt:1:2', '../notes.txt:1:2'],
		['./notes.txt.old#L1', './notes.txt.old#L1'],
	] {
		check_line_paste(mut editor, &pair[0], &pair[1])
	}

	// The compact "src / 資料" row, below the root's header row and the
	// 35-point title bar.
	appkit_pointer(mut editor, .mouse_down, project_left(editor.window.width) + 55, 85, button: 3)
	assert editor.prompt == .project_menu
	assert editor.project_focused()
	send(mut editor, platform.key_escape, 0, '')
	assert editor.project_focused()
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt)
	assert C.zp_test_clipboard_matches(source.str) != 0, live_clipboard()
	// A queued absolute copy must not satisfy the relative copy's wait.
	assert C.zp_test_post_key(c'c', 8, 5) != 0
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src') != 0, live_clipboard()

	appkit_pointer(mut editor, .mouse_down, f64(editor.window.width) - 14, 85, button: 3)
	send(mut editor, platform.key_escape, 0, '')
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src/資料') != 0, live_clipboard()

	// The report's tab, between the untitled one and the active notes, below
	// the 35-point title bar.
	report_tab_x := editor.tab_x(1, 0.5)
	for item in [1, 2] {
		appkit_pointer(mut editor, .mouse_down, report_tab_x, 51, button: 3)
		assert editor.prompt == .tab_menu
		// Zed's menu ends with Reveal in Finder, Pin Tab, Reveal In Project
		// Panel and Open in Terminal after the two Copy entries.
		send(mut editor, platform.key_end, 0, '')
		for _ in 0 .. item + 3 { send(mut editor, platform.key_up, 0, '') }
		appkit_key(mut editor, '\r', 36, 0)
		expected := if item == 1 { c'src/資料/report #50%.txt' } else { &char(file.str) }
		assert C.zp_test_clipboard_matches(expected) != 0, live_clipboard()
		assert editor.document().path == active && editor.document().text() == 'notes draft'
		assert editor.document().is_dirty()
	}
	println('editor integration: macOS copy shortcuts and inactive tab menus put the selected paths on the pasteboard without switching tabs')

	appkit_key(mut editor, 'p', 35, platform.mod_super)
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, 'report:1:2')
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt)
	assert C.zp_test_clipboard_matches(file.str) != 0
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src/資料/report #50%.txt') != 0
	appkit_key(mut editor, 'a', 0, platform.mod_super)
	appkit_key(mut editor, 'c', 8, platform.mod_super)
	assert C.zp_test_clipboard_matches(c'report:1:2') != 0
	assert editor.prompt == .file_picker && editor.document().path == active && editor.document().is_dirty()
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: native AppKit Find File copies paths and keeps ordinary query copy')

	open_picker(mut editor, './notes.txt:1-3')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, 0, 0, 'report:1:2')
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, platform.key_up, platform.mod_alt, '')
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_shift)
	expected := '${file}\n${active}'
	assert C.zp_test_clipboard_matches(expected.str) != 0, live_clipboard()
	appkit_key(mut editor, 'r', 15, platform.mod_super | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src/資料/report #50%.txt\nnotes.txt') != 0, live_clipboard()
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, 0, 0, './src/')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	send(mut editor, platform.key_tab, platform.mod_shift, '')
	appkit_key(mut editor, 'r', 15, platform.mod_super | platform.mod_shift)
	assert editor.status.contains('outside the Find File search folder') && editor.status.contains('notes.txt')
	assert C.zp_test_clipboard_matches(c'src/資料/report #50%.txt\nnotes.txt') != 0, live_clipboard()
	println('editor integration: AppKit copies relative marks and preserves the clipboard outside the current scope')
	appkit_key(mut editor, 'l', 37, platform.mod_super | platform.mod_shift)
	locations := '資料/report #50%.txt:1:2\n${active}:1-3'
	assert C.zp_test_clipboard_matches(locations.str) != 0, live_clipboard()
	println('editor integration: AppKit copies marked columns and ranges across search folders')
	send(mut editor, platform.key_escape, platform.mod_shift, '')
	assert C.zp_test_post_key(c'v', 9, 3) != 0
	pump_appkit(mut editor, .clipboard)
	send(mut editor, `l`, platform.mod_super | platform.mod_shift, '')
	assert C.zp_test_clipboard_matches(locations.str) != 0, live_clipboard()
	os.write_file(os.join_path(source, 'extra.txt'), 'extra')!
	bad_list := 'extra.txt:1:3\n./missing.txt'
	editor.window.set_clipboard(&bad_list)!
	send(mut editor, `v`, platform.mod_super | platform.mod_shift, '')
	pump_appkit(mut editor, .clipboard)
	assert editor.status.contains('line 2') && editor.status.contains('missing.txt'), editor.status
	send(mut editor, `l`, platform.mod_super | platform.mod_shift, '')
	assert C.zp_test_clipboard_matches(locations.str) != 0, live_clipboard()
	more := '資料/report #50%.txt:1:5\r\n\r\nextra.txt:1:3\r\n./extra.txt:1:4'
	editor.window.set_clipboard(&more)!
	send(mut editor, `v`, platform.mod_super | platform.mod_shift, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, `l`, platform.mod_super | platform.mod_shift, '')
	appended := '${locations}\nextra.txt:1:3'
	assert C.zp_test_clipboard_matches(appended.str) != 0, live_clipboard()
	send(mut editor, platform.key_tab, 0, '')
	send(mut editor, platform.key_home, 0, '')
	println('editor integration: AppKit pastes marked locations and preserves the batch on an invalid line')
	appkit_key(mut editor, 'u', 32, platform.mod_super | platform.mod_shift)
	links := live_clipboard()
	assert links.starts_with('file://') && links.contains('/report%20%2350%25.txt#L1C2\nfile://'), links
	assert links.ends_with('/notes.txt#L1-L3'), links
	send(mut editor, platform.key_escape, platform.mod_shift, '')
	send(mut editor, `v`, platform.mod_super | platform.mod_shift, '')
	pump_appkit(mut editor, .clipboard)
	send(mut editor, `l`, platform.mod_super | platform.mod_shift, '')
	assert C.zp_test_clipboard_matches(locations.str) != 0, live_clipboard()
	println('editor integration: AppKit round-trips marked file links with escaped names, columns and ranges')
	assert editor.prompt == .file_picker && editor.document().path == active && editor.document().is_dirty()
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.document().path == file && editor.document().cursor == 1
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == active && editor.document().is_dirty()
	println('editor integration: AppKit copies marked paths in review order and retains their locations')

	caret_file := os.join_path(root, 'caret #1.txt')
	os.write_file(caret_file, 'first\n文🙂end')!
	editor.open_path(caret_file.clone())!
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	send(mut editor, platform.key_right, platform.mod_shift, '')
	offset := 'first\n文🙂'.len
	assert editor.document().cursor == offset
	open_command_palette(mut editor, 'Copy Caret Location')
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_clipboard_matches(c'caret #1.txt:2:3') != 0, live_clipboard()
	assert editor.document().cursor == offset && editor.document().anchor == 6
	open_command_palette(mut editor, 'Copy Local Link to Caret')
	send(mut editor, platform.key_enter, 0, '')
	caret_link := live_clipboard()
	assert caret_link.ends_with('/caret%20%231.txt#L2C3'), caret_link
	assert editor.document().cursor == offset && editor.document().anchor == 6
	send(mut editor, platform.key_left, 0, '')
	assert editor.document().cursor != offset
	open_picker(mut editor, caret_link)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().cursor == offset && editor.document().anchor == offset
	println('editor integration: AppKit copies and reopens the exact Unicode caret column')
	send(mut editor, platform.key_up, platform.mod_super | platform.mod_alt, '')
	assert editor.document().selection_count() == 2
	before := editor.document().selections()
	open_command_palette(mut editor, 'Copy Caret Location')
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_clipboard_matches(c'caret #1.txt:1:3\ncaret #1.txt:2:3') != 0, live_clipboard()
	assert editor.document().selections() == before
	open_command_palette(mut editor, 'Copy Local Link to Caret')
	send(mut editor, platform.key_enter, 0, '')
	caret_links := live_clipboard()
	assert caret_links.contains('/caret%20%231.txt#L1C3\nfile://'), caret_links
	assert caret_links.ends_with('/caret%20%231.txt#L2C3'), caret_links
	assert editor.document().selections() == before
	println('editor integration: AppKit copies every caret in document order without changing selections')
	open_command_palette(mut editor, 'Copy File Location')
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_clipboard_matches(c'caret #1.txt:1\ncaret #1.txt:2') != 0, live_clipboard()
	open_command_palette(mut editor, 'Copy Local File Link')
	send(mut editor, platform.key_enter, 0, '')
	line_links := live_clipboard()
	assert line_links.contains('/caret%20%231.txt#L1\nfile://') && line_links.ends_with('/caret%20%231.txt#L2')
	assert editor.document().selections() == before
	println('editor integration: AppKit copies file locations and links for every selected line')
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.document().path != caret_file
	appkit_key(mut editor, 't', 17, platform.mod_super | platform.mod_shift)
	assert editor.document().path == caret_file && editor.document().selections() == before
	println('editor integration: AppKit Cmd+W and Cmd+Shift+T preserve all carets')
}

fn check_live_reveal_in_finder(directory &string) ! {
	project := os.join_path(*directory, 'finder project')
	os.mkdir(project)!
	root := os.real_path(project)
	mut editor := editorui.new_editor(editorapp.new_untitled(), platform.open('Reveal in Finder', 1000, 400)!, 1000, 400)!
	editor.open_path(root.clone())!
	editor.frame()!
	C.zp_test_capture_finder_selection()
	appkit_key(mut editor, 'r', 15, platform.mod_super | platform.mod_alt)
	assert C.zp_test_finish_finder_selection(root.str) != 0

	folder := os.join_path(root, 'src', '資料')
	os.mkdir_all(folder)!
	first := os.join_path(folder, 'report #50%.txt')
	second := os.join_path(root, 'notes.txt')
	os.write_file(first, 'report')!
	os.write_file(second, 'notes')!
	editor.check_disk_changes()
	editor.open_path(first.clone())!
	editor.open_path(second.clone())!
	editor.frame()!
	// The report's tab, between the untitled one and the active notes, below
	// the 35-point title bar.
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(1, 0.5), 51, button: 3)
	assert editor.prompt == .tab_menu
	C.zp_test_capture_finder_selection()
	// Reveal in Finder is three above the end of Zed's menu.
	send(mut editor, platform.key_end, 0, '')
	for _ in 0 .. 3 { send(mut editor, platform.key_up, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_finder_selection(first.str) != 0
	assert editor.document().path == second

	open_command_palette(mut editor, 'Reveal in Finder')
	C.zp_test_capture_finder_selection()
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_finder_selection(second.str) != 0

	// The expanded compact folder occupies the row after the root's.
	appkit_pointer(mut editor, .mouse_down, f64(editor.window.width) - 14, 76, button: 3)
	assert editor.prompt == .project_menu
	C.zp_test_capture_finder_selection()
	send(mut editor, platform.key_home, 0, '')
	for _ in 0 .. 2 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_finder_selection(folder.str) != 0
	assert editor.document().path == second
	println('editor integration: Reveal in Finder sends the project root, nested folder, active file, and clicked tab path to AppKit')
}

fn check_live_open_in_default_app(directory &string) ! {
	project := os.join_path(*directory, 'default app project')
	os.mkdir(project)!
	root := os.real_path(project)
	notes := os.join_path(root, 'notes.txt')
	os.write_file(notes, 'saved')!
	mut editor := editorui.new_editor(editorapp.open_document(notes.clone())!, platform.open('Open in Default App', 760, 390)!, 760, 390)!
	send(mut editor, platform.key_end, 0, '')
	send(mut editor, 0, 0, ' and edited')
	editor.open_path(root.clone())!
	editor.frame()!
	C.zp_test_capture_default_app_open(1)
	appkit_key(mut editor, '\r', 36, platform.mod_shift | platform.mod_control)
	assert C.zp_test_finish_default_app_open(notes.str) != 0
	assert editor.document().text() == 'saved and edited' && editor.document().is_dirty()
	assert os.read_file(notes.clone())! == 'saved'

	folder := os.join_path(root, 'src', '資料')
	os.mkdir_all(folder)!
	asset := os.join_path(folder, 'report #50%.pdf')
	os.write_file(asset, 'fixture')!
	editor.check_disk_changes()
	send(mut editor, platform.key_home, 0, '')
	send(mut editor, platform.key_right, 0, '')
	editor.frame()!
	// The report's row, below the title bar.
	appkit_pointer(mut editor, .mouse_down, project_left(editor.window.width) + 54, 109, button: 3)
	assert editor.prompt == .project_menu
	C.zp_test_capture_default_app_open(1)
	// Zed's menu opens without a selection; Open in Default App is its fourth item.
	for _ in 0 .. 4 { send(mut editor, platform.key_down, 0, '') }
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_default_app_open(asset.str) != 0
	assert editor.document().path == notes && editor.document().is_dirty()

	open_command_palette(mut editor, 'Open in Default App')
	C.zp_test_capture_default_app_open(0)
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_default_app_open(asset.str) != 0
	assert editor.status.contains(asset) && editor.status.contains('macOS could not open this item')

	os.rm(asset.clone())!
	C.zp_test_capture_default_app_open(1)
	send(mut editor, platform.key_enter, platform.mod_control | platform.mod_shift, '')
	assert C.zp_test_finish_default_app_open(unsafe { nil }) != 0
	assert editor.status.contains(asset)
	println('editor integration: Open in Default App passes sidebar paths to AppKit, preserves edits, and reports unavailable files and failed launches')
}

fn check_live_open_panel(directory &string) ! {
	seed := os.join_path(*directory, 'open-panel-seed.txt')
	folder := os.join_path(*directory, 'open panel project')
	nested := os.join_path(folder, 'nested')
	os.mkdir_all(nested)!
	init_project_test_repository(&folder)!
	first := os.join_path(nested, '東京:2.txt')
	last := os.join_path(folder, 'last.txt')
	os.write_file(seed, 'original')!
	os.write_file(first, 'first chosen file')!
	os.write_file(last, 'last chosen file')!
	window := platform.open('Zed V Open panel test'.to_owned(), 480, 320)!
	mut editor := editorui.new_editor(editorapp.open_document(seed.clone())!, window, 480, 320)!
	send(mut editor, 0, 0, 'unsaved ')
	cursor := editor.document().cursor
	editor.frame()!

	C.zp_test_schedule_open_cancel()
	appkit_key(mut editor, 'o', 31, platform.mod_super)
	assert C.zp_test_did_cancel_open_panel() != 0
	assert editor.prompt == .none && editor.document().is_dirty()
	assert editor.document().cursor == cursor && editor.document().text() == 'unsaved original'

	C.zp_test_select_open_paths(folder.str, first.str, last.str)
	appkit_key(mut editor, 'o', 31, platform.mod_super)
	initial_directory := os.real_path(*directory)
	assert C.zp_test_finish_open_selection(initial_directory.str) != 0
	assert editor.prompt == .none && editor.document().path == os.real_path(last)
	send(mut editor, `2`, platform.mod_super, '')
	assert editor.document().path == os.real_path(first) && editor.document().text() == 'first chosen file'
	send(mut editor, `1`, platform.mod_super, '')
	assert editor.document().text() == 'unsaved original' && editor.document().is_dirty()
	assert os.read_file(seed)! == 'original'
	send(mut editor, `p`, platform.mod_super, '')
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, 'last.txt')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(last)

	missing := os.join_path(folder, 'removed:4')
	C.zp_test_select_open_paths(folder.str, missing.str, first.str)
	open_command_palette(mut editor, 'Open File or Folder')
	send(mut editor, platform.key_enter, 0, '')
	assert C.zp_test_finish_open_selection(folder.str) != 0
	assert editor.document().path == os.real_path(first) && editor.status.contains('removed:4')
	open_command_palette(mut editor, 'Open or Create by Path')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .open
	send(mut editor, 0, 0, '../last.txt:1:2')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().path == os.real_path(last) && editor.document().cursor == 1

	// Reopen a collapsed branch by activating its tab with AppKit input.
	send(mut editor, `e`, platform.mod_super | platform.mod_shift, '')
	send(mut editor, platform.key_f5, 0, '')
	appkit_key(mut editor, '2', 19, platform.mod_super)
	assert editor.document().path == os.real_path(first)
	appkit_key(mut editor, 'e', 14, platform.mod_super | platform.mod_shift)
	appkit_key(mut editor, '\uf701', 125, 0)
	appkit_key(mut editor, ' ', 49, 0)
	assert editor.document().path == os.real_path(last)
	println('editor integration: the macOS Open panel cancels cleanly and opens literal file and folder selections')
}

fn check_live_project_folder_folding(directory &string) ! {
	project := os.join_path(*directory, 'AppKit manual folder folding')
	folder := os.join_path(project, 'core', '資料')
	os.mkdir_all(folder)!
	file := os.join_path(folder, 'notes.txt')
	os.write_file(file, 'nested notes')!
	window := platform.open('Zed V folder folding test', 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.frame()!
	x := project_left(editor.window.width) + 20
	appkit_pointer(mut editor, .mouse_down, x, 85, button: 3)
	assert editor.prompt == .project_menu
	// Unfold Directory follows New File, New Folder, Reveal in Finder, Open in
	// Default App, Open in Terminal and Find in Folder in Zed's menu.
	for _ in 0 .. 7 { send(mut editor, platform.key_down, 0, '') }
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none
	appkit_pointer(mut editor, .mouse_down, x, 109)
	appkit_pointer(mut editor, .mouse_up, x, 109)
	appkit_pointer(mut editor, .mouse_down, x, 133)
	appkit_pointer(mut editor, .mouse_up, x, 133)
	assert editor.document().path == os.real_path(file)
	println('editor integration: AppKit unfolds a compact directory from its menu and opens a file in the expanded rows')
}

fn check_live_compact_project(directory &string) ! {
	project := os.join_path(*directory, 'AppKit compact folders')
	nested := os.join_path(project, 'core', 'mac', 'window')
	os.mkdir_all(nested)!
	peer := os.join_path(project, 'docs.txt')
	os.write_file(peer, 'docs')!
	file := os.join_path(nested, 'preview.txt')
	os.write_file(file, 'preview')!
	window := platform.open('Zed V compact project test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.frame()!
	left := project_left(editor.window.width)
	appkit_pointer(mut editor, .mouse_down, left + 20, 85)
	appkit_pointer(mut editor, .mouse_up, left + 20, 85)
	appkit_pointer(mut editor, .mouse_down, left + 20, 109)
	appkit_pointer(mut editor, .mouse_up, left + 20, 109)
	assert editor.document().path == os.real_path(file)

	appkit_pointer(mut editor, .mouse_down, left + 15, 109, option: true)
	appkit_pointer(mut editor, .mouse_up, left + 15, 109, option: true)
	assert editor.document().path == os.real_path(file)
	send(mut editor, platform.key_down, 0, '')
	send(mut editor, ` `, 0, ' ')
	assert editor.document().path == os.real_path(peer)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .rename_project_entry
	appkit_key(mut editor, 'x', 7, 0)
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none && os.exists(peer)
	appkit_key(mut editor, '\r', 36, 0)
	appkit_key(mut editor, 'x', 7, 0)
	appkit_key(mut editor, '\r', 36, 0)
	renamed_peer := os.join_path(project, 'x.txt')
	assert !os.exists(peer) && editor.document().path == os.real_path(renamed_peer)
	editor.open_path(file.clone())!

	// The compact row's first component, "core".
	appkit_pointer(mut editor, .mouse_down, left + 55, 85, button: 3)
	assert editor.prompt == .project_menu
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, platform.key_f2, 0, '')
	assert editor.prompt == .rename_project_entry
	send(mut editor, 0, 0, 'platform')
	send(mut editor, platform.key_enter, 0, '')
	updated := os.join_path(project, 'platform', 'mac', 'window', 'preview.txt')
	assert editor.prompt == .none && os.exists(updated) && !os.exists(file)
	assert editor.document().path == os.real_path(updated)
	appkit_key(mut editor, 'n', 45, platform.mod_super | platform.mod_alt)
	assert editor.prompt == .new_project_folder
	send(mut editor, 0, 0, 'tools')
	appkit_key(mut editor, '\r', 36, 0)
	tools := os.join_path(project, 'platform', 'tools')
	assert editor.prompt == .none && os.is_dir(tools)
	appkit_key(mut editor, 'n', 45, platform.mod_super)
	assert editor.prompt == .new_project_file
	send(mut editor, 0, 0, 'fixtures/unit/created.txt')
	appkit_key(mut editor, '\r', 36, 0)
	created := os.join_path(tools, 'fixtures', 'unit', 'created.txt')
	assert editor.document().path == os.real_path(created) && os.exists(created)
	appkit_key(mut editor, 'e', 14, platform.mod_super | platform.mod_shift)
	appkit_key(mut editor, 'n', 45, platform.mod_super)
	assert editor.prompt == .new_project_file
	send(mut editor, 0, 0, 'examples/資料/')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(created)
	assert os.is_dir(os.join_path(tools, 'fixtures', 'unit', 'examples', '資料'))
	reveal_active_project_file(mut editor)
	appkit_key(mut editor, 'n', 45, platform.mod_super)
	assert editor.prompt == .new_project_file
	send(mut editor, 0, 0, 'created.txt')
	assert editor.status.contains('already exists')
	editor.frame()!
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none && editor.status.len == 0
	assert editor.document().path == os.real_path(created) && os.read_file(created)! == ''
	appkit_key(mut editor, 'd', 2, platform.mod_super)
	appkit_key(mut editor, 'd', 2, platform.mod_super)
	assert editor.project_duplicate_progress() == 'Copying 2 project entries…'
	wait_for_project_duplicate(mut editor)!
	assert editor.prompt == .rename_project_entry
	unnumbered_copy := os.join_path(os.dir(created), 'created copy.txt')
	numbered_copy := os.join_path(os.dir(created), 'created copy 1.txt')
	assert os.exists(unnumbered_copy) && os.exists(numbered_copy)
	assert editor.document().path in [os.real_path(unnumbered_copy), os.real_path(numbered_copy)]
	send(mut editor, 0, 0, 'snapshot')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(os.join_path(os.dir(created), 'snapshot.txt'))
	assert os.exists(created)
	assert os.exists(unnumbered_copy) != os.exists(numbered_copy)
	println('editor integration: native AppKit accepts overlapping duplicate commands and opens one rename field')
	editor.open_path(created.clone())!
	reveal_active_project_file(mut editor)
	os.rm(created)!
	appkit_key(mut editor, 'd', 2, platform.mod_super)
	wait_for_project_duplicate(mut editor)!
	failure := editor.project_copy_failure()
	assert editor.prompt == .none && failure.contains('Cannot duplicate') && failure.contains('created.txt')
	editor.frame()!
	lines := editor.window.wrap_ui_starts(&failure, 13, 400)!
	close_y := editor.window.height - 31 - 12 - (lines.len * 17 + 24) + 16
	close_x := editor.window.width - 28
	appkit_pointer(mut editor, .mouse_down, close_x, close_y)
	appkit_pointer(mut editor, .mouse_up, close_x, close_y)
	assert editor.project_copy_failure().len == 0
	println('editor integration: native AppKit dismisses a background copy failure without opening another entry')
	println('editor integration: AppKit creates nested files and folders in the inline name field')
	println('editor integration: AppKit clicks open compact rows, collapse guides, and target individual folders')
}

fn appkit_region_matches(window &platform.Window, first &string, second &string, area platform.Rect) !bool {
	result := C.zp_test_png_region_matches(first.str, second.str, window.width, window.height,
		int(area.x), int(area.y), int(area.width), int(area.height))
	if result < 0 { return error('Cannot compare screenshot regions in ${*first} and ${*second}') }
	return result == 1
}

fn check_live_project_horizontal_scroll(directory &string) ! {
	project := os.join_path(*directory, 'AppKit wide sidebar')
	os.mkdir_all(project)!
	os.write_file(os.join_path(project, 'long-document-name-for-project-sidebar.txt'), '')!
	window := platform.open('Zed V project scrollbar test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_document('editor text')!, window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	send(mut editor, platform.key_escape, 0, '')
	send(mut editor, `a`, platform.mod_super, '')
	editor.frame()!
	initial := os.join_path(*directory, 'sidebar-before-drag.png')
	editor.window.save_png(&initial)!
	left := project_left(editor.window.width)
	// Move the pointer into the document during a sidebar swipe. The drag
	// and momentum together should pan the sidebar by one wheel step.
	x := left + 52
	assert C.zp_test_send_trackpad_scroll(16, 0, 1, x, 129) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: x, y: 129, wheel_x: 0.5 })
	assert C.zp_test_send_trackpad_scroll(8, 0, 0, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: x, y: 129, wheel_x: 0.25 })
	assert C.zp_test_end_touch() != 0
	assert C.zp_test_begin_momentum(8, 0, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: x, y: 129, wheel_x: 0.25 })
	swiped := os.join_path(*directory, 'sidebar-swipe.png')
	editor.window.save_png(&swiped)!
	// Compare the filename itself, away from title bar, caret and scrollbar changes.
	row := platform.Rect{ x: left + 40, y: 62, width: editor.window.width - left - 56, height: 26 }
	assert !appkit_region_matches(&editor.window, &initial, &swiped, row)!
	// A fresh swipe over the short document must leave the sidebar alone.
	assert C.zp_test_send_trackpad_scroll(-32, 0, 1, 120, 150) != 0
	pump_appkit_until(mut editor, &platform.Event{ kind: .scroll, x: 120, y: 150, wheel_x: -1 })
	document_swipe := os.join_path(*directory, 'sidebar-after-document-swipe.png')
	editor.window.save_png(&document_swipe)!
	assert appkit_region_matches(&editor.window, &swiped, &document_swipe, row)!

	// Return to the left edge and independently reproduce the swipe with one wheel step.
	appkit_scroll(mut editor, -1, 0, x: x, y: 129)
	restored := os.join_path(*directory, 'sidebar-restored.png')
	editor.window.save_png(&restored)!
	assert appkit_region_matches(&editor.window, &initial, &restored, row)!
	appkit_scroll(mut editor, 1, 0, x: x, y: 129)
	wheeled := os.join_path(*directory, 'sidebar-wheel.png')
	editor.window.save_png(&wheeled)!
	assert appkit_region_matches(&editor.window, &swiped, &wheeled, row)!
	appkit_scroll(mut editor, -1, 0, x: x, y: 129)
	y := f64(editor.window.height - 35)
	end := f64(editor.window.width - 12)
	appkit_pointer(mut editor, .mouse_down, left + 14, y)
	appkit_pointer(mut editor, .mouse_move, end, y)
	appkit_pointer(mut editor, .mouse_up, end, y)
	panned := os.join_path(*directory, 'sidebar-after-drag.png')
	editor.window.save_png(&panned)!
	assert !appkit_region_matches(&editor.window, &initial, &panned, row)!
	assert editor.document().selected_text() == 'editor text'
	send(mut editor, 0, 0, 'still focused')
	assert editor.document().text() == 'still focused'
	println('editor integration: AppKit sidebar scrollbar drags preserve editor focus and selection')
}

fn check_live_project_tooltip(directory &string) ! {
	project := os.join_path(*directory, 'AppKit project path tooltip')
	nested := os.join_path(project, 'source tree with an intentionally long directory name', 'nested')
	os.mkdir_all(nested)!
	os.write_file(os.join_path(nested, 'note.txt'), 'note')!
	window := platform.open('Zed V project tooltip test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.frame()!
	before := os.join_path(*directory, 'project-before-hover.png')
	editor.window.save_png(&before)!
	left := project_left(editor.window.width)
	appkit_pointer(mut editor, .mouse_move, left + 52, 85, button: 0)
	time.sleep(1600 * time.millisecond)
	editor.run_step()!
	visible := os.join_path(*directory, 'project-path-tooltip.png')
	editor.window.save_png(&visible)!
	// This long tooltip flips left over the document. Sample below the
	// hovered row, away from the title bar and the blinking caret.
	tooltip := platform.Rect{ x: left - 200, y: 110, width: 200, height: 100 }
	assert !appkit_region_matches(&editor.window, &before, &visible, tooltip)!
	// Into the text, below the toolbar, whose buttons highlight on hover.
	appkit_pointer(mut editor, .mouse_move, left - 200, 160, button: 0)
	after := os.join_path(*directory, 'project-after-hover.png')
	editor.window.save_png(&after)!
	assert appkit_region_matches(&editor.window, &before, &after, tooltip)!
	assert editor.document().path.len == 0 && editor.prompt == .none
	println('editor integration: AppKit pointer motion shows and dismisses the project path tooltip')
}

fn check_live_project_sticky_rows(directory &string) ! {
	project := os.join_path(*directory, 'AppKit pinned parents')
	source := os.join_path(project, 'source', 'tooling')
	os.mkdir_all(source)!
	for index in 0 .. 20 {
		os.write_file(os.join_path(source, 'file${index}.txt'), 'entry ${index}')!
	}
	window := platform.open('Zed V pinned project test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	left := project_left(editor.window.width)
	// Expand through AppKit and scroll several rows out of view.
	appkit_pointer(mut editor, .mouse_down, left + 52, 85)
	appkit_pointer(mut editor, .mouse_up, left + 52, 85)
	// Identical deltas over the document and title bar differ from the
	// sidebar target in just one coordinate each.
	assert C.zp_test_send_scroll(0, 2, 120, 129) != 0
	assert C.zp_test_send_scroll(0, 2, left + 52, 12) != 0
	appkit_scroll(mut editor, 0, 2, x: left + 52, y: 129)
	// Hit-test before another poll could deliver a missed sidebar scroll.
	editor.handle_event(&platform.Event{ kind: .mouse_down, button: 1, x: left + 52, y: 85 })!
	editor.handle_event(&platform.Event{ kind: .mouse_up, button: 1, x: left + 52, y: 85 })!
	assert editor.document().path.len == 0
	appkit_pointer(mut editor, .mouse_down, left + 52, 109)
	appkit_pointer(mut editor, .mouse_up, left + 52, 109)
	assert editor.document().text() == 'entry 0'
	appkit_pointer(mut editor, .mouse_down, left + 52, 157)
	appkit_pointer(mut editor, .mouse_up, left + 52, 157)
	assert editor.document().text() == 'entry 2'
	println('editor integration: AppKit clicks return from a pinned folder to its naturally ordered files')
}

fn check_live_recursive_project_expansion(directory &string) ! {
	project := os.join_path(*directory, 'AppKit expand folders')
	folder := os.join_path(project, 'source')
	nested := os.join_path(folder, 'nested')
	os.mkdir_all(nested)!
	file := os.join_path(nested, 'example.txt')
	os.write_file(file, 'nested file')!
	os.write_file(os.join_path(folder, 'shallow.txt'), '')!
	window := platform.open('Zed V recursive project test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.frame()!
	appkit_key(mut editor, '\uf703', 124, platform.mod_super)
	wait_for_project_expansion(mut editor)!
	left := project_left(editor.window.width)
	appkit_pointer(mut editor, .mouse_down, left + 72, 133)
	appkit_pointer(mut editor, .mouse_up, left + 72, 133)
	assert editor.document().path == os.real_path(file)
	println('editor integration: native Cmd+Right opens nested project folders')
}

fn check_live_project_preview_tabs(directory &string) ! {
	project := os.join_path(*directory, 'AppKit preview tabs')
	os.mkdir_all(project)!
	for name in ['a.txt', 'b.txt', 'c.txt'] {
		os.write_file(os.join_path(project, name), name)!
	}
	window := platform.open('Zed V project preview test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	editor.open_path(os.join_path(project, 'a.txt'))!
	send(mut editor, `a`, platform.mod_control, '')
	send(mut editor, `w`, platform.mod_control, '')
	left := project_left(editor.window.width)
	selections := ['a.txt', '']
	for index, y in [85.0, 109.0] {
		appkit_pointer(mut editor, .mouse_down, left + 60, y)
		appkit_pointer(mut editor, .mouse_up, left + 60, y)
		assert editor.document().selected_text() == selections[index]
	}
	appkit_key(mut editor, '2', 19, platform.mod_super)
	assert editor.document().text() == 'b.txt'
	appkit_key(mut editor, '-', 27, platform.mod_control)
	assert editor.document().selected_text() == 'a.txt'
	appkit_key(mut editor, '2', 19, platform.mod_super)
	assert editor.document().text() == 'a.txt'
	appkit_key(mut editor, '_', 27, platform.mod_shift | platform.mod_control)
	assert editor.document().text() == 'b.txt', editor.status
	appkit_key(mut editor, 'e', 14, platform.mod_super | platform.mod_shift)
	appkit_key(mut editor, '\uf701', 125, 0)
	appkit_key(mut editor, ' ', 49, platform.mod_shift)
	assert editor.document().text() == 'b.txt'
	appkit_key(mut editor, ' ', 49, 0)
	assert editor.document().text() == 'c.txt'
	appkit_key(mut editor, '2', 19, platform.mod_super)
	assert editor.document().text() == 'c.txt'
	appkit_key(mut editor, ' ', 49, platform.mod_shift)
	assert editor.document().text() == ' c.txt'
	println('editor integration: AppKit clicks, Space, and navigation history reuse the project preview tab')
	for name in ['a.txt', 'b.txt'] {
		appkit_key(mut editor, 'p', 35, platform.mod_super)
		assert editor.prompt == .file_picker
		path := if name == 'a.txt' { os.join_path(project, name) } else { './${name}' }
		query := if name == 'a.txt' { '${path}:1:2' } else { '"${path}":1:2' }
		send(mut editor, 0, 0, query)
		appkit_key(mut editor, '\r', 36, platform.mod_alt)
		assert editor.prompt == .none && editor.document().text() == name
		assert editor.document().cursor == 1
	}
	appkit_key(mut editor, '3', 20, platform.mod_super)
	assert editor.document().text() == 'b.txt'
	println('editor integration: native AppKit Option+Enter previews quoted Find File paths at their locations')
	appkit_key(mut editor, '1', 18, platform.mod_super)
	assert editor.document().path.len == 0
	appkit_key(mut editor, 'p', 35, platform.mod_super)
	assert editor.prompt == .file_picker
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'b.txt'
	println('editor integration: native AppKit Find File reopens the newest recent file with an empty query')
	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, 'a.txt')
	appkit_key(mut editor, '\r', 36, platform.mod_shift)
	assert editor.prompt == .file_picker && editor.document().text() == 'a.txt'
	appkit_key(mut editor, 'a', 0, platform.mod_super)
	send(mut editor, 0, 0, 'b.txt')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'b.txt'
	println('editor integration: native AppKit Shift+Enter keeps Find File open for the next query')
	os.write_file(os.join_path(project, 'batch-a.txt'), 'first marked file')!
	os.write_file(os.join_path(project, 'batch-b.txt'), 'second marked file')!
	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, 'batch-b')
	appkit_key(mut editor, '\t', 48, 0)
	appkit_key(mut editor, 'a', 0, platform.mod_super)
	send(mut editor, 0, 0, os.join_path(project, 'batch-a.txt'))
	appkit_key(mut editor, '\t', 48, 0)
	assert editor.prompt == .file_picker && editor.document().text() == 'b.txt'
	appkit_key(mut editor, '\t', 48, platform.mod_shift)
	appkit_key(mut editor, '\uf701', 125, 0)
	appkit_key(mut editor, '\x1b', 53, 0)
	appkit_key(mut editor, '\t', 48, platform.mod_shift)
	appkit_key(mut editor, '\uf700', 126, platform.mod_alt)
	appkit_key(mut editor, '\uf72b', 119, platform.mod_alt)
	appkit_key(mut editor, '\uf729', 115, 0)
	appkit_key(mut editor, '\uf72b', 119, 0)
	marked_path := os.join_path(project, 'batch-a.txt')
	os.rm(marked_path)!
	appkit_key(mut editor, '\r', 36, platform.mod_alt)
	assert editor.prompt == .file_picker && editor.status.contains('batch-a.txt')
	assert editor.document().text() == 'b.txt'
	os.symlink(os.join_path(project, 'batch-b.txt'), marked_path)!
	appkit_key(mut editor, '\r', 36, platform.mod_alt)
	assert editor.prompt == .file_picker && editor.status.contains('points elsewhere')
	assert editor.document().text() == 'b.txt'
	os.rm(marked_path)!
	os.write_file(marked_path, 'first marked file')!
	appkit_key(mut editor, '\r', 36, platform.mod_shift)
	assert editor.prompt == .file_picker && editor.document().text() == 'first marked file'
	println('editor integration: AppKit resumes the second mark after Escape and keeps it through Option+Up and a failed preview')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'second marked file'
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.document().text() == 'first marked file'
	println('editor integration: native AppKit Shift+Tab reviews marked Find File results')

	failed_path := os.join_path(project, 'batch-retry.txt')
	os.write_file(failed_path, 'initial')!
	open_picker(mut editor, 'batch-retry.txt:1:3')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(failed_path)!
	os.symlink(marked_path, failed_path)!
	appkit_key(mut editor, '\r', 36, platform.mod_alt)
	assert editor.prompt == .file_picker && editor.status.contains('points elsewhere')
	os.rm(failed_path)!
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .file_picker && editor.status.contains('batch-retry.txt')
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .file_picker
	os.write_file(failed_path, 'restored')!
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'restored'
	assert editor.document().cursor == 2
	println('editor integration: AppKit Escape returns from automatic mark review after a batch failure')
}

fn check_live_save_panel(directory &string) ! {
	project := os.join_path(*directory, 'save panel project')
	os.mkdir_all(project)!
	root := os.real_path(project)
	first := os.join_path(root, '東京.txt')
	replacement := os.join_path(root, 'replace.txt')
	batch := os.join_path(root, 'batch.txt')
	closed := os.join_path(root, 'saved-on-close.txt')
	os.write_file(replacement, 'previous bytes')!
	window := platform.open('Zed V Save panel test'.to_owned(), 480, 320)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 480, 320)!
	editor.open_path(project.clone())!
	send(mut editor, platform.key_escape, 0, '')
	command := platform.mod_super
	send(mut editor, `n`, command, '')
	send(mut editor, 0, 0, 'unsaved text')
	editor.frame()!

	C.zp_test_schedule_save_cancel()
	appkit_key(mut editor, 's', 1, platform.mod_super)
	assert C.zp_test_did_cancel_save_panel() != 0
	assert editor.prompt == .none && editor.document().path.len == 0
	assert editor.document().text() == 'unsaved text' && editor.document().is_dirty()

	C.zp_test_select_save_paths(first.str, unsafe { nil }, 1)
	appkit_key(mut editor, 's', 1, platform.mod_super)
	assert C.zp_test_finish_save_selection(root.str, c'Untitled', 1) != 0
	assert editor.document().path == os.real_path(first) && !editor.document().is_dirty()
	assert os.read_file(first)! == 'unsaved text'

	send(mut editor, 0, 0, ' updated')
	C.zp_test_select_save_paths(replacement.str, unsafe { nil }, 1)
	appkit_key(mut editor, 's', 1, platform.mod_super | platform.mod_shift)
	filename := os.file_name(first.clone())
	assert C.zp_test_finish_save_selection(root.str, filename.str, 1) != 0
	assert editor.prompt == .none && editor.document().path == os.real_path(replacement)
	assert os.read_file(first)! == 'unsaved text' && os.read_file(replacement)! == 'unsaved text updated'

	send(mut editor, `n`, command, '')
	send(mut editor, 0, 0, 'batch edit')
	C.zp_test_select_save_paths(replacement.str, unsafe { nil }, 1)
	send(mut editor, `s`, command, '')
	assert C.zp_test_finish_save_selection(root.str, c'Untitled', 1) != 0
	assert editor.prompt == .save_as && editor.status.contains('already open in another tab')
	assert os.read_file(replacement)! == 'unsaved text updated' && editor.document().is_dirty()
	send(mut editor, platform.key_escape, 0, '')

	send(mut editor, `n`, command, '')
	send(mut editor, 0, 0, 'close edit')
	C.zp_test_select_save_paths(batch.str, unsafe { nil }, 2)
	send(mut editor, `s`, command | platform.mod_alt, '')
	assert C.zp_test_finish_save_selection(root.str, c'Untitled', 2) != 0
	assert editor.prompt == .none && editor.status == 'Save All canceled. Saved 1 file.'
	assert os.read_file(batch)! == 'batch edit' && editor.document().text() == 'close edit'
	assert editor.document().path.len == 0 && editor.document().is_dirty()

	send(mut editor, `w`, command, '')
	assert editor.prompt == .confirm_discard
	C.zp_test_select_save_paths(closed.str, unsafe { nil }, 1)
	send(mut editor, `s`, 0, '')
	assert C.zp_test_finish_save_selection(root.str, c'Untitled', 1) != 0
	assert editor.prompt == .none && editor.document().path == os.real_path(batch)
	assert os.read_file(closed)! == 'close edit'
	println('editor integration: the macOS Save panel handles first save, Save As, Save All, and saving on close')
}

fn check_project_icon_rendering() ! {
	mut window := platform.headless(48, 48)!
	defer { window.drop() }
	light := platform.Color{ r: 1, g: 1, b: 1 }
	dark := platform.Color{ r: 0.1, g: 0.1, b: 0.1 }
	file := 'main.v'
	document := 'README.md'
	folder := 'src'
	window.begin_frame(light)!
	window.draw_project_icon(&file, false, false, 6, 6, dark)!
	ink := window.ink_pixels()!
	assert ink > 0 && ink < 16 * 16
	source_icon := window.pixel_checksum()!

	window.begin_frame(light)!
	window.draw_project_icon(&document, false, false, 6, 6, dark)!
	assert window.ink_pixels()! > 0 && window.pixel_checksum()! != source_icon
	window.begin_frame(light)!
	window.draw_project_icon(&folder, true, false, 6, 6, dark)!
	assert window.ink_pixels()! > 0
	closed_icon := window.pixel_checksum()!
	window.begin_frame(light)!
	window.draw_project_icon(&folder, true, true, 6, 6, dark)!
	assert window.ink_pixels()! > 0 && window.pixel_checksum()! != closed_icon

	window.begin_frame(light)!
	window.draw_project_icon(&file, false, false, 6, 6, light)!
	assert window.ink_pixels()! == 0
	window.push_clip(platform.Rect{ x: 24, y: 24, width: 16, height: 16 })!
	window.draw_project_icon(&file, false, false, 6, 6, dark)!
	window.pop_clip()!
	assert window.ink_pixels()! == 0
	window.draw_project_icon(&file, false, false, 6, 6, dark)!
	assert window.pixel_checksum()! == source_icon
	println('editor integration: macOS project file and folder icons render, tint, and clip correctly')
}

fn check_live_file_confirmations(directory &string) ! {
	project := os.join_path(*directory, 'confirmation project')
	os.mkdir_all(project)!
	first := os.join_path(os.real_path(project), 'first.txt')
	second := os.join_path(os.real_path(project), 'second.txt')
	destination := os.join_path(os.real_path(project), 'destination.txt')
	os.write_file(first, 'first')!
	os.write_file(second, 'second')!
	os.write_file(destination, 'existing bytes')!
	window := platform.open('Zed V confirmation test'.to_owned(), 480, 320)!
	mut editor := editorui.new_editor(editorapp.open_document(first.clone())!, window, 480, 320)!
	command := platform.mod_super
	send(mut editor, 0, 0, 'edited ')
	send(mut editor, `w`, command, '')
	assert editor.prompt == .confirm_discard
	C.zp_test_schedule_alert_cancel()
	editor.run_step()!
	assert C.zp_test_did_cancel_alert() != 0
	assert editor.running && editor.prompt == .none && editor.document().is_dirty()
	assert editor.document().text() == 'edited first' && os.read_file(first)! == 'first'

	editor.open_path(second.clone())!
	send(mut editor, 0, 0, 'edited ')
	open_command_palette(mut editor, 'Close All Tabs')
	send(mut editor, platform.key_enter, 0, '')
	C.zp_test_answer_alerts(2, 0)
	editor.run_step()!
	assert editor.prompt == .confirm_discard
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Save', c"Don't Save", 2, 0) != 0
	assert editor.running && editor.prompt == .none && editor.status == 'Close All Tabs canceled.'
	editor.open_path(first.clone())!
	assert editor.document().text() == 'edited first' && os.read_file(first)! == 'first'
	editor.open_path(second.clone())!
	assert editor.document().text() == 'edited second' && os.read_file(second)! == 'second'

	send(mut editor, `w`, command, '')
	C.zp_test_answer_alerts(1, 0)
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Save', c"Don't Save", 1, 0) != 0
	assert editor.prompt == .none && editor.document().path == first
	assert os.read_file(second)! == 'edited second'

	os.write_file(first, 'changed on disk')!
	send(mut editor, `r`, command | platform.mod_shift, '')
	C.zp_test_answer_alerts(1, 0)
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Reload', c'', 1, 1) != 0
	assert editor.prompt == .none && editor.document().text() == 'changed on disk'
	assert !editor.document().is_dirty()

	open_command_palette(mut editor, 'Save to a Path')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .save_as
	send(mut editor, `a`, command, '')
	send(mut editor, 0, 0, destination.clone())
	send(mut editor, platform.key_enter, 0, '')
	C.zp_test_answer_alerts(2, 0)
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Replace', c'Choose Another Path', 1, 1) != 0
	assert editor.prompt == .save_as && os.read_file(destination)! == 'existing bytes'
	send(mut editor, platform.key_enter, 0, '')
	C.zp_test_answer_alerts(1, 0)
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Replace', c'Choose Another Path', 1, 1) != 0
	assert editor.prompt == .none && editor.document().path == destination
	assert os.read_file(destination)! == 'changed on disk'

	send(mut editor, 0, 0, 'discarded ')
	appkit_key(mut editor, 'q', 12, platform.mod_super)
	assert editor.prompt == .confirm_discard
	C.zp_test_answer_alerts(2, 0)
	editor.run_step()!
	assert C.zp_test_finish_alerts(c'Save', c"Don't Save", 1, 0) != 0
	assert !editor.running && os.read_file(destination)! == 'changed on disk'
	println('editor integration: macOS confirmation sheets handle cancel, multi-tab close, save, reload, path replacement, and quit')
}

fn check_live_macos(path &string) {
	initial := 'First line\nSecond line\n'
	os.write_file(path.clone(), initial) or { panic(err) }
	document := editorapp.open_document(path.clone()) or { panic(err) }
	window := platform.open('Zed V AppKit smoke test'.to_owned(), 480, 320) or { panic(err) }
	mut editor := editorui.new_editor(document, window, 480, 320) or { panic(err) }
	directory := os.dir(*path)
	check_live_macos_appearance(mut editor, &directory) or { panic(err) }

	open_command_palette(mut editor, 'Save Location')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.status == 'Location saved to navigation history.'
	appkit_key(mut editor, '\uf701', 125, 0)
	next_line := editor.document().line_start(1)
	assert editor.document().cursor == next_line
	appkit_key(mut editor, '-', 27, platform.mod_control)
	assert editor.document().cursor == 0
	appkit_key(mut editor, '_', 27, platform.mod_shift | platform.mod_control)
	assert editor.document().cursor == next_line && editor.document().text() == initial
	open_command_palette(mut editor, 'Clear Navigation History')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .confirm_clear_navigation_history
	appkit_key(mut editor, 'y', 16, 0)
	assert editor.status == 'Navigation history cleared.' && editor.document().cursor == next_line
	appkit_key(mut editor, '-', 27, platform.mod_control)
	assert editor.status == 'No earlier location available.' && editor.document().cursor == next_line
	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	appkit_key(mut editor, '\uf70d', 109, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .document_menu
	assert editor.document().selected_text() == 'First line'
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none && editor.document().selected_text() == 'First line'
	// Inside the selected first line, below the title bar, tab bar and toolbar.
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 20, 123, button: 3)
	assert editor.prompt == .document_menu && editor.document().selected_text() == 'First line'
	// Zed's menu opens without a selection. With text selected, Cut follows
	// its eight language server items, Format Buffer, Show Code Actions and
	// Add to Agent Thread.
	for _ in 0 .. 12 { send(mut editor, platform.key_down, 0, '') }
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == '\nSecond line\n'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().selected_text() == 'First line'
	editor.go_to_location(editorapp.FileLocation{ line: 1 })

	appkit_key(mut editor, ']', 30, platform.mod_super)
	assert editor.document().text() == '\tFirst line\nSecond line\n'
	assert editor.document().cursor == 1 && !editor.document().has_selection()
	appkit_key(mut editor, '[', 33, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	send(mut editor, 0, 0, '      ')
	appkit_key(mut editor, '\x7f', 51, 0)
	assert editor.document().text() == '    First line\nSecond line\n'
	assert editor.document().cursor == 4
	appkit_key(mut editor, '[', 33, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	appkit_key(mut editor, 'J', 38, platform.mod_super | platform.mod_shift)
	assert editor.document().text() == 'First lineSecond line\n'
	assert editor.document().cursor == 'First line'.len
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	appkit_key(mut editor, '\uf703', 124, platform.mod_shift)
	assert editor.document().selected_text() == 'F'
	appkit_key(mut editor, '"', 39, platform.mod_shift)
	assert editor.document().text() == '"F"irst line\nSecond line\n'
	assert editor.document().selected_text() == 'F'
	open_command_palette(mut editor, 'Remove Enclosing Delimiters')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().text() == initial && editor.document().selected_text() == 'F'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == '"F"irst line\nSecond line\n'
	assert editor.document().selected_text() == 'F'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().selected_text() == 'F'
	editor.go_to_location(editorapp.FileLocation{ line: 1 })

	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().read_only
	appkit_key(mut editor, 'a', 0, 0)
	assert editor.document().text() == initial && editor.status == 'The document is read-only.'
	open_command_palette(mut editor, 'Toggle Read-Only Mode')
	appkit_key(mut editor, '\r', 36, 0)
	assert !editor.document().read_only

	background_save := os.join_path(os.dir(*path), 'appkit-save-all.txt')
	editor.open_path(background_save.clone()) or { panic(err) }
	appkit_key(mut editor, 'a', 0, 0)
	editor.open_path(path.clone()) or { panic(err) }
	appkit_key(mut editor, 's', 1, platform.mod_super | platform.mod_alt)
	assert os.read_file(background_save) or { panic(err) } == 'a'
	assert editor.document().text() == initial && editor.status == 'Saved 1 file.'
	appkit_key(mut editor, 'p', 35, platform.mod_super | platform.mod_alt)
	assert editor.document().path == os.real_path(background_save) && editor.document().text() == 'a'
	appkit_key(mut editor, 'p', 35, platform.mod_super | platform.mod_alt)
	assert editor.document().path == os.real_path(*path) && editor.document().text() == initial
	appkit_key(mut editor, '9', 25, platform.mod_super)
	assert editor.document().path == os.real_path(background_save)
	appkit_key(mut editor, '1', 18, platform.mod_super)
	assert editor.document().path == os.real_path(*path) && editor.document().text() == initial
	// AppKit can filter a synthetic first click while the CLI window is inactive.
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(1, 0.5), 51, posted: true, count: 2)
	// Dropping on the first tab's left part moves the dragged tab before it.
	appkit_pointer(mut editor, .mouse_move, editor.tab_x(0, 0.2), 51, posted: true)
	appkit_pointer(mut editor, .mouse_up, editor.tab_x(0, 0.2), 51, posted: true, count: 2)
	assert editor.document().path == os.real_path(background_save)
	appkit_key(mut editor, 'p', 35, platform.mod_super | platform.mod_shift)
	appkit_key(mut editor, 's', 1, 0)
	appkit_key(mut editor, 'w', 13, 0)
	appkit_key(mut editor, 'i', 34, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .tab_picker
	appkit_key(mut editor, '\uf701', 125, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == initial
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(0, 0.5), 51, button: 3)
	assert editor.prompt == .tab_menu
	// Zed's tab menu opens without a selection; Close is its first item.
	appkit_key(mut editor, '\uf701', 125, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == initial
	os.rm(background_save) or { panic(err) }

	appkit_key(mut editor, 'p', 35, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .command_palette
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none && editor.document().text() == initial

	other := os.join_path(os.dir(*path), 'appkit-reopen.txt')
	os.write_file(other, 'Reopen sample\n') or { panic(err) }
	editor.open_path(other.clone()) or { panic(err) }
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(1, 0.5), 51, button: 2)
	appkit_pointer(mut editor, .mouse_up, editor.tab_x(1, 0.5), 51, button: 2)
	assert editor.document().text() == initial
	appkit_key(mut editor, 'p', 35, platform.mod_super | platform.mod_shift)
	appkit_key(mut editor, 'r', 15, 0)
	appkit_key(mut editor, 'e', 14, 0)
	// "recc": "rec" alone ranks the shorter Fold Recursive first.
	for _ in 0 .. 2 {
		appkit_key(mut editor, 'c', 8, 0)
	}
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .closed_tab_picker
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().text() == 'Reopen sample\n'
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(1, 0.5), 51, button: 3)
	assert editor.prompt == .tab_menu
	for _ in 0 .. 3 {
		appkit_key(mut editor, '\uf701', 125, 0)
	}
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'Reopen sample\n'
	appkit_key(mut editor, 't', 17, platform.mod_super | platform.mod_shift)
	assert editor.document().text() == initial
	editor.open_path(other.clone()) or { panic(err) }
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.document().text() == initial
	os.rm(other) or { panic(err) }

	// The first line's middle, below the title bar, tab bar and toolbar. The
	// gutter grows with the font, so each click is measured in its layout.
	for _ in 0 .. 12 {
		appkit_key(mut editor, '=', 24, platform.mod_super)
	}
	zoomed := 'Fi'
	// Each Cmd+= adds a point.
	zoomed_size := editorui.default_editor_font_size + 12
	zoomed_x := editor.text_left() + (editor.window.measure_text(&zoomed, zoomed_size) or { panic(err) }).width
	appkit_pointer(mut editor, .mouse_down, zoomed_x, 123, posted: true, count: 2)
	assert editor.document().selected_text() == 'First'
	appkit_pointer(mut editor, .mouse_up, zoomed_x, 123, posted: true, count: 2)
	appkit_key(mut editor, '0', 29, platform.mod_super)
	probe := 'First l'
	default_x := editor.text_left() + (editor.window.measure_text(&probe, editorui.default_editor_font_size) or { panic(err) }).width
	appkit_pointer(mut editor, .mouse_down, default_x, 123, posted: true, count: 2)
	assert editor.document().selected_text() == 'line'
	appkit_pointer(mut editor, .mouse_up, default_x, 123, posted: true, count: 2)

	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 10, 123, posted: true, count: 2)
	assert editor.document().selected_text() == 'First'
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 10, 123, posted: true, count: 2)
	appkit_key(mut editor, 'i', 34, platform.mod_super)
	assert editor.document().selected_text() == 'First line\n'
	appkit_key(mut editor, 'i', 34, platform.mod_super)
	assert editor.document().selected_text() == initial
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 10, 123, posted: true, count: 3)
	assert editor.document().selected_text() == 'First line\n'
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 10, 123, posted: true, count: 3)

	gutter_y := 118 + editor.row_height()
	appkit_pointer(mut editor, .mouse_down, 36, gutter_y, posted: true, count: 2)
	assert editor.document().selected_text() == 'Second line\n'
	appkit_pointer(mut editor, .mouse_move, 100, 123, posted: true)
	assert editor.document().selected_text() == initial && editor.document().cursor == 0
	appkit_pointer(mut editor, .mouse_up, 100, 123, posted: true, count: 2)

	editor.go_to_location(editorapp.FileLocation{ line: 1 })
	send(mut editor, platform.key_end, platform.mod_shift, '')
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 20, 123)
	appkit_pointer(mut editor, .mouse_move, editor.text_left() + 1, gutter_y)
	assert editor.document().text() == initial
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 1, gutter_y)
	assert editor.document().text() == '\nFirst lineSecond line\n' && editor.document().selected_text() == 'First line'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().selected_text() == 'First line'
	appkit_pointer(mut editor, .mouse_down, editor.text_left() + 20, 123, option: true)
	appkit_pointer(mut editor, .mouse_move, editor.text_left() + 1, gutter_y, option: true)
	appkit_pointer(mut editor, .mouse_up, editor.text_left() + 1, gutter_y, option: true)
	assert editor.document().text() == 'First line\nFirst lineSecond line\n' && editor.document().selected_text() == 'First line'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().selected_text() == 'First line'
	editor.go_to_location(editorapp.FileLocation{ line: 1, end_line: 2 })
	check_live_selection_drag_scroll(mut editor, path)
	assert editor.document().text() == initial && editor.document().selected_text() == initial

	appkit_key(mut editor, 'n', 45, platform.mod_super)
	assert editor.document().text() == ''
	appkit_key(mut editor, '(', 25, platform.mod_shift)
	assert editor.document().text() == '()' && editor.document().cursor == 1
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().text() == '(\n\t\n)' && editor.document().cursor == 3
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == '()' && editor.document().cursor == 1
	appkit_key(mut editor, '\x7f', 51, 0)
	assert editor.document().text() == ''
	appkit_key(mut editor, '[', 33, 0)
	assert editor.document().text() == '[]' && editor.document().cursor == 1
	appkit_key(mut editor, ']', 30, 0)
	assert editor.document().text() == '[]' && editor.document().cursor == 2
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == ''
	appkit_key(mut editor, '(', 25, platform.mod_shift)
	appkit_key(mut editor, '\uf702', 123, 0)
	assert editor.document().cursor == 0
	appkit_key(mut editor, '|', 42, platform.mod_super | platform.mod_shift)
	assert editor.document().cursor == 1
	appkit_key(mut editor, '\\', 42, platform.mod_super | platform.mod_shift)
	assert editor.document().cursor == 0
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == ''
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.running && editor.document().text() == initial

	// Cmd+Shift+L is Zed's Select All Matches; line endings use Ctrl+Shift+L.
	appkit_key(mut editor, 'l', 37, platform.mod_shift | platform.mod_control)
	assert editor.prompt == .line_ending
	appkit_key(mut editor, 'c', 8, 0)
	assert editor.document().line_ending_label() == 'CRLF' && editor.document().is_dirty()
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().line_ending_label() == 'LF' && !editor.document().is_dirty()

	appkit_key(mut editor, 'z', 6, platform.mod_super | platform.mod_alt)
	assert editor.status == 'Soft wrap on' && !editor.document().is_dirty()
	appkit_key(mut editor, 'z', 6, platform.mod_super | platform.mod_alt)
	assert editor.status == 'Soft wrap off' && !editor.document().is_dirty()

	// Zed's search bar: Find seeds the word at the caret and selects it.
	// With Whole Word (Alt+Cmd+W) on, "i" has no match and Enter leaves the
	// selection; with it off, the bar selects the first "i".
	send(mut editor, platform.key_up, platform.mod_super, '')
	appkit_key(mut editor, 'f', 3, platform.mod_super)
	assert editor.document().selected_text() == 'First'
	appkit_key(mut editor, 'w', 13, platform.mod_super | platform.mod_alt)
	appkit_key(mut editor, 'i', 34, 0)
	assert editor.prompt == .find
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().selected_text() == 'First'
	appkit_key(mut editor, 'w', 13, platform.mod_super | platform.mod_alt)
	assert editor.document().selected_text() == 'i'
	previous_match := editor.document().anchor
	// Enter steps to the next match, which ignores case.
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.document().selected_text() == 'i' && editor.document().anchor != previous_match
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none

	// Project search opens its tab; Alt+Enter opens the selected match.
	appkit_key(mut editor, 'f', 3, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .project_search
	appkit_key(mut editor, 'I', 34, platform.mod_shift)
	settle_project_search(mut editor)
	// Other checks' files share the folder; the tab lists files in path order.
	select_project_match_in(mut editor, os.file_name(*path), 0)
	appkit_key(mut editor, '\r', 36, platform.mod_alt)
	assert editor.prompt == .none && editor.document().text() == initial
	assert editor.document().selected_text() == 'i'
	// Close the search tab, which follows the file.
	appkit_key(mut editor, '}', 30, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .project_search
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.prompt == .none && editor.document().text() == initial

	appkit_key(mut editor, 'p', 35, platform.mod_super)
	assert editor.prompt == .file_picker
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none && editor.document().text() == initial

	appkit_key(mut editor, 'g', 5, platform.mod_control)
	assert editor.prompt == .go_to_line
	appkit_key(mut editor, '1', 18, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().cursor == 0

	appkit_key(mut editor, 'j', 38, platform.mod_super)
	assert editor.document().text() == 'First line Second line\n'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0
	appkit_key(mut editor, 'k', 40, platform.mod_super | platform.mod_shift)
	assert editor.document().text() == 'Second line\n'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	appkit_key(mut editor, '\r', 36, platform.mod_super)
	assert editor.document().text() == 'First line\n\nSecond line\n'
	assert editor.document().cursor == 'First line\n'.len
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	appkit_key(mut editor, '\r', 36, platform.mod_super | platform.mod_shift)
	assert editor.document().text() == '\n' + initial && editor.document().cursor == 0
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	appkit_key(mut editor, '\t', 48, 0)
	assert editor.document().text() == '\t' + initial && editor.document().cursor == 1
	appkit_key(mut editor, '\uf729', 115, 0)
	assert editor.document().cursor == 0
	appkit_key(mut editor, '\uf729', 115, 0)
	assert editor.document().cursor == 1
	appkit_key(mut editor, '\uf729', 115, platform.mod_shift)
	assert editor.document().cursor == 0 && editor.document().selected_text() == '\t'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().cursor == 0

	appkit_key(mut editor, '\uf701', 125, platform.mod_super)
	assert editor.document().cursor == editor.document().len()
	appkit_key(mut editor, '\uf700', 126, platform.mod_super | platform.mod_shift)
	assert editor.document().cursor == 0 && editor.document().selected_text() == initial
	appkit_key(mut editor, '\uf700', 126, platform.mod_super)
	assert editor.document().cursor == 0 && !editor.document().has_selection()

	// Alt moves by words; Zed's Alt+Cmd with the arrows switches tabs.
	appkit_key(mut editor, '\uf703', 124, platform.mod_alt)
	assert editor.document().cursor == 'First'.len
	appkit_key(mut editor, '\uf702', 123, platform.mod_alt | platform.mod_shift)
	assert editor.document().selected_text() == 'First' && editor.document().cursor == 0
	appkit_key(mut editor, '\uf702', 123, platform.mod_alt)
	assert editor.document().cursor == 0 && !editor.document().has_selection()

	appkit_key(mut editor, 'e', 14, platform.mod_super)
	assert editor.prompt == .none && editor.document().cursor == 0 && !editor.document().has_selection()
	appkit_key(mut editor, 'g', 5, platform.mod_super)
	assert editor.document().selected_text() == 'First'
	appkit_key(mut editor, '\uf700', 126, platform.mod_super)
	assert editor.document().cursor == 0 && !editor.document().has_selection()

	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 9 })
	appkit_key(mut editor, 'g', 5, platform.mod_super | platform.mod_alt)
	assert editor.document().selected_text() == 'line' && editor.document().anchor == 'First '.len
	appkit_key(mut editor, 'g', 5, platform.mod_super | platform.mod_alt)
	assert editor.document().selected_text() == 'line' && editor.document().anchor == editor.document().line_start(1) + 'Second '.len
	appkit_key(mut editor, 'g', 5, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert editor.document().anchor == 'First '.len
	editor.go_to_location(editorapp.FileLocation{ line: 1, column: 1 })

	appkit_key(mut editor, '\uf703', 124, platform.mod_alt)
	assert editor.document().cursor == 'First'.len
	appkit_key(mut editor, '\uf703', 124, platform.mod_alt | platform.mod_shift)
	assert editor.document().selected_text() == ' line'
	appkit_key(mut editor, '\x7f', 51, platform.mod_alt)
	assert editor.document().text() == 'First\nSecond line\n'
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().selected_text() == ' line'

	appkit_key(mut editor, 'f', 3, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .project_search
	// The search tab closes like any tab, returning to the file.
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.prompt == .none && editor.document().text() == initial
	appkit_key(mut editor, '\uf701', 125, platform.mod_alt)
	assert editor.document().text() == 'Second line\nFirst line\n'
	appkit_key(mut editor, '\uf700', 126, platform.mod_alt)
	assert editor.document().text() == initial
	appkit_key(mut editor, '\uf701', 125, platform.mod_alt | platform.mod_shift)
	assert editor.document().text() == 'First line\n' + initial
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial

	appkit_key(mut editor, 'a', 0, platform.mod_super)
	assert editor.document().selected_text() == initial
	appkit_key(mut editor, '\t', 48, 0)
	assert editor.document().text() == '\tFirst line\n\tSecond line\n'
	appkit_key(mut editor, '\x19', 48, platform.mod_shift)
	assert editor.document().text() == initial
	appkit_key(mut editor, '/', 44, platform.mod_super)
	assert editor.document().text() == '// First line\n// Second line\n'
	appkit_key(mut editor, '/', 44, platform.mod_super)
	assert editor.document().text() == initial
	appkit_key(mut editor, 'é', 14, 0)
	assert editor.document().text() == 'é'
	appkit_key(mut editor, 's', 1, platform.mod_super)
	assert os.read_file(path.clone()) or { panic(err) } == 'é'

	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial
	os.write_file(path.clone(), 'refreshed\n') or { panic(err) }
	appkit_key(mut editor, 'r', 15, platform.mod_super | platform.mod_shift)
	assert editor.prompt == .confirm_reload
	appkit_key(mut editor, 'r', 15, 0)
	assert editor.prompt == .none && editor.document().text() == 'refreshed\n'
	assert !editor.document().is_dirty()
	os.write_file(path.clone(), 'external\n') or { panic(err) }
	editor.check_disk_changes()
	editor.frame() or { panic(err) }
	assert editor.document().text() == 'external\n' && !editor.document().is_dirty()
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == 'refreshed\n' && editor.document().is_dirty()
	appkit_key(mut editor, 'z', 6, platform.mod_super)
	assert editor.document().text() == initial && editor.document().is_dirty()
	project := os.join_path(os.dir(*path), 'appkit-project')
	source := os.join_path(project, 'src')
	os.mkdir_all(source) or { panic(err) }
	editor.open_path(project.clone()) or { panic(err) }
	divider := project_left(editor.window.width) + 1
	appkit_pointer(mut editor, .mouse_down, divider, 90)
	appkit_pointer(mut editor, .mouse_move, divider - 36, 90)
	appkit_pointer(mut editor, .mouse_up, divider - 36, 90)
	appkit_pointer(mut editor, .mouse_down, divider - 18, 50, button: 3)
	assert editor.prompt == .project_menu
	appkit_key(mut editor, '\x1b', 53, 0)
	appkit_pointer(mut editor, .mouse_down, divider - 36, 90)
	appkit_pointer(mut editor, .mouse_move, divider, 90)
	appkit_pointer(mut editor, .mouse_up, divider, 90)
	// The folder's row, below the root's header row and the title bar.
	appkit_pointer(mut editor, .mouse_down, project_left(editor.window.width) + 55, 85, button: 3)
	assert editor.prompt == .project_menu && editor.document().is_dirty()
	// New Folder follows New File in Zed's menu.
	for _ in 0 .. 2 {
		appkit_key(mut editor, '\uf701', 125, 0)
	}
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .new_project_folder
	appkit_key(mut editor, 'a', 0, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && os.is_dir(os.join_path(source, 'a'))
	appkit_key(mut editor, '\uf70d', 109, platform.mod_shift)
	assert editor.prompt == .project_menu
	appkit_key(mut editor, '\x1b', 53, 0)
	assert editor.prompt == .none
	appkit_pointer(mut editor, .mouse_down, editor.tab_x(0, 0.5), 51, button: 3)
	assert editor.prompt == .tab_menu
	// Close Others, after Close in Zed's tab menu.
	for _ in 0 .. 2 {
		appkit_key(mut editor, '\uf701', 125, 0)
	}
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .confirm_discard && editor.document().is_dirty()
	appkit_key(mut editor, 'd', 2, 0)
	assert editor.running && editor.prompt == .none && editor.document().path.len == 0
	appkit_key(mut editor, 't', 17, platform.mod_super | platform.mod_shift)
	assert editor.document().text() == 'external\n'
	appkit_pointer(mut editor, .mouse_down, 58, 51, posted: true, count: 2)
	appkit_pointer(mut editor, .mouse_move, 246, 51, posted: true)
	time.sleep(230 * time.millisecond)
	pump_appkit(mut editor, .none)
	appkit_pointer(mut editor, .mouse_move, 158, 51, posted: true)
	appkit_pointer(mut editor, .mouse_up, 158, 51, posted: true, count: 2)
	assert editor.document().text() == 'external\n'
	// Zed's tab bar has no overflow list button; Switch Tab lists the tabs.
	open_command_palette(mut editor, 'Switch Tab')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .tab_picker
	send(mut editor, 0, 0, 'untitled')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path.len == 0
	appkit_key(mut editor, 'w', 13, platform.mod_super)
	assert editor.document().text() == 'external\n'
	appkit_key(mut editor, 'a', 0, 0)
	assert editor.document().is_dirty()
	assert C.zp_test_request_close() != 0
	pump_appkit(mut editor, .close)
	assert editor.running && editor.prompt == .confirm_discard
	appkit_key(mut editor, 'd', 2, 0)
	assert !editor.running
	println('editor integration: live AppKit input, editing, saving, undo, tab dragging and switching, tab close commands, and context menus passed')
}

fn check_live_folder_search(directory &string) ! {
	project := os.join_path(*directory, 'AppKit folder search')
	folder := os.join_path(project, 'src')
	os.mkdir_all(folder)!
	inside := os.join_path(folder, 'inside.txt')
	outside := os.join_path(project, 'outside.txt')
	os.write_file(inside, 'needle inside')!
	os.write_file(outside, 'needle outside')!
	window := platform.open('Zed V folder search test', 740, 420)!
	mut editor := editorui.new_editor(editorapp.open_document(outside.clone())!, window, 740, 420)!
	editor.open_path(project.clone())!
	editor.frame()!
	left := project_left(editor.window.width)
	appkit_pointer(mut editor, .mouse_down, left + 20, 85)
	appkit_pointer(mut editor, .mouse_up, left + 20, 85)
	appkit_key(mut editor, 'f', 3, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert editor.prompt == .project_search
	send(mut editor, 0, 0, 'needle')
	settle_project_search(mut editor)
	// Alt+Enter opens the selected match from the search tab.
	appkit_key(mut editor, '\r', 36, platform.mod_alt)
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	println('editor integration: the native macOS folder search shortcut opens a match from the selected sidebar folder')

	editor.open_path(outside.clone())!
	appkit_pointer(mut editor, .mouse_down, left + 20, 85, button: 3)
	assert editor.prompt == .project_menu
	// Zed's menu has no Find File in Folder; zed.v's is in the palette, and
	// runs on the folder the menu selected.
	send(mut editor, platform.key_escape, 0, '')
	open_command_palette(mut editor, 'Find File in Folder')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .file_picker
	send(mut editor, 0, 0, './inside.txt:1:4')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 3
	println('editor integration: AppKit sidebar selection scopes Find File in Folder with folder-relative paths')

	editor.open_path(outside.clone())!
	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, 'src/')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(outside)
	send(mut editor, 0, 0, './inside.txt:1:5')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 4
	println('editor integration: AppKit Find File enters a typed folder and opens a relative file')

	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, 'src/')
	appkit_key(mut editor, '\r', 36, 0)
	appkit_key(mut editor, '\x7f', 51, 0)
	appkit_key(mut editor, '\uf702', 123, platform.mod_alt)
	send(mut editor, 0, 0, './inside.txt:1:2')
	send(mut editor, platform.key_enter, platform.mod_shift, '')
	assert editor.prompt == .file_picker && editor.document().cursor == 1
	send(mut editor, `a`, platform.mod_super, '')
	send(mut editor, platform.key_backspace, 0, '')
	appkit_key(mut editor, '\uf703', 124, platform.mod_alt)
	send(mut editor, 0, 0, './outside.txt:1:3')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	assert editor.document().cursor == 2
	println('editor integration: AppKit Find File navigates via Backspace and Option+Left/Right')

	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, 'src/')
	send(mut editor, platform.key_enter, 0, '')
	appkit_key(mut editor, '\uf729', 115, platform.mod_alt)
	send(mut editor, 0, 0, './outside.txt:1:6')
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().path == os.real_path(outside)
	assert editor.document().cursor == 5
	println('editor integration: AppKit Option+Home returns Find File to the project')

	appkit_key(mut editor, 'p', 35, platform.mod_super)
	send(mut editor, 0, 0, './late.txt:1:3')
	os.write_file(os.join_path(project, 'late.txt'), 'late arrival')!
	appkit_key(mut editor, '\uf708', 96, 0)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.prompt == .none && editor.document().text() == 'late arrival'
	assert editor.document().cursor == 2
	println('editor integration: AppKit F5 resolves a newly created Find File target')

	editor.open_path(outside.clone())!
	open_picker(mut editor, 'late.txt:1:4')
	late := os.join_path(project, 'late.txt')
	os.rm(late)!
	os.symlink(outside, late)!
	C.zp_test_use_private_clipboard()
	defer { C.zp_test_release_private_clipboard() }
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'late.txt') != 0, live_clipboard()
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'late arrival'
	assert editor.document().cursor == 3
	println('editor integration: AppKit copies and opens the original tab after a late link replacement')

	open_picker(mut editor, './late.txt:1:3')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(late)!
	os.symlink(inside, late)!
	appkit_key(mut editor, '\t', 48, 0)
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src/inside.txt') != 0, live_clipboard()
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 2
	println('editor integration: AppKit copies and opens the updated link destination after unmarking')

	open_picker(mut editor, './late.txt:1:5')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(late)!
	os.symlink(outside, late)!
	appkit_key(mut editor, '\r', 36, platform.mod_shift)
	assert editor.prompt == .file_picker && editor.document().path == os.real_path(inside)
	assert editor.document().cursor == 4
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'outside.txt') != 0, live_clipboard()
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: AppKit Shift+Enter opens the saved mark and refreshes the path for copying')

	open_picker(mut editor, './late.txt:1:2')
	send(mut editor, platform.key_tab, 0, '')
	os.rm(late)!
	os.symlink(inside, late)!
	appkit_key(mut editor, '\x1b', 53, platform.mod_shift)
	assert editor.prompt == .file_picker && editor.document().cursor == 4
	appkit_key(mut editor, 'c', 8, platform.mod_super | platform.mod_alt | platform.mod_shift)
	assert C.zp_test_clipboard_matches(c'src/inside.txt') != 0, live_clipboard()
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: AppKit Shift+Escape clears marks while searching')

	os.write_file(os.join_path(project, 'choice-a.txt'), 'first')!
	os.write_file(os.join_path(project, 'choice-b.txt'), 'second')!
	open_picker(mut editor, 'choice')
	// The queued Down must move the highlight before the F5 wait finishes.
	assert C.zp_test_post_key(c'\uf701', 125, 0) != 0
	appkit_key(mut editor, '\uf708', 96, 0)
	send(mut editor, platform.key_enter, 0, '')
	assert editor.document().text() == 'second'
	println('editor integration: AppKit F5 keeps the highlighted Find File result')

	open_picker(mut editor, 'choice-a.txt')
	os.rm(os.join_path(project, 'choice-a.txt'))!
	appkit_key(mut editor, '\uf708', 96, 0)
	appkit_scroll(mut editor, 1, 0)
	appkit_scroll(mut editor, 0, 1)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .file_picker && editor.document().text() == 'second'
	send(mut editor, platform.key_escape, 0, '')
	println('editor integration: AppKit scrolling leaves Create File unselected after deletion and F5')

	editor.open_path(outside.clone())!
	open_picker(mut editor, 'choice-b.txt:1:3')
	os.rm(os.join_path(project, 'choice-b.txt'))!
	appkit_key(mut editor, '\uf708', 96, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'second'
	assert editor.document().cursor == 2 && !os.exists(editor.document().path)
	println('editor integration: AppKit F5 keeps an open tab searchable after external deletion')
	os.mkdir(os.join_path(project, 'choice-b.txt'))!
	editor.open_path(outside.clone())!
	open_picker(mut editor, 'choice-b.txt:1:4')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'second'
	assert editor.document().cursor == 3 && os.is_dir(editor.document().path)
	println('editor integration: AppKit Find File reopens a tab after a folder replaces its file')

	open_picker(mut editor, 'proposal')
	os.write_file(os.join_path(project, 'proposal-old.txt'), 'other')!
	appkit_key(mut editor, '\uf708', 96, 0)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().path == os.join_path(project, 'proposal')
	assert editor.document().text().len == 0 && !os.exists(editor.document().path)
	println('editor integration: AppKit F5 keeps Create File selected when another match appears')

	send(mut editor, 0, 0, 'unsaved')
	os.rm(os.join_path(project, 'proposal-old.txt'))!
	open_picker(mut editor, 'proposal:1:3')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().text() == 'unsaved'
	assert editor.document().cursor == 2 && !os.exists(editor.document().path)
	println('editor integration: AppKit Create File honors the location in an unsaved tab')
	open_picker(mut editor, './proposal:1:5')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().cursor == 4
	assert editor.document().text() == 'unsaved' && !os.exists(editor.document().path)
	println('editor integration: AppKit Find File resolves explicit paths to unsaved tabs')
	open_picker(mut editor, 'file://${project.replace(' ', '%20')}/proposal#L1')
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().cursor == 0
	assert editor.document().text() == 'unsaved' && !os.exists(editor.document().path)
	println('editor integration: AppKit Find File resolves local links to unsaved tabs')
	open_picker(mut editor, 'prps:1:4')
	finish_file_scan(mut editor)
	appkit_key(mut editor, '\r', 36, 0)
	assert editor.prompt == .none && editor.document().cursor == 3
	assert editor.document().text() == 'unsaved' && !os.exists(editor.document().path)
	println('editor integration: AppKit fuzzy Find File opens a named unsaved tab')
}

fn check_live_project_search_keeps_preview(directory &string) ! {
	project := os.join_path(*directory, 'AppKit search preview')
	os.mkdir_all(project)!
	first := os.join_path(project, 'a.txt')
	os.write_file(first, 'before needle after')!
	os.write_file(os.join_path(project, 'b.txt'), 'another file')!
	os.write_file(os.join_path(project, 'c.txt'), 'last file')!
	window := platform.open('Zed V project search preview test'.to_owned(), 740, 420)!
	mut editor := editorui.new_editor(editorapp.new_untitled(), window, 740, 420)!
	defer { editor.window.drop() }
	editor.open_path(project.clone())!
	left := project_left(editor.window.width)
	appkit_pointer(mut editor, .mouse_down, left + 60, 85)
	appkit_pointer(mut editor, .mouse_up, left + 60, 85)
	assert editor.document().path == os.real_path(first)
	find_project_text(mut editor, 'needle')
	open_project_match(mut editor)
	assert editor.document().selected_text() == 'needle'
	appkit_pointer(mut editor, .mouse_down, left + 60, 109)
	appkit_pointer(mut editor, .mouse_up, left + 60, 109)
	assert editor.document().text() == 'another file'
	appkit_key(mut editor, '2', 19, platform.mod_super)
	assert editor.document().path == os.real_path(first) && editor.document().selected_text() == 'needle'
	println('editor integration: a project search result keeps the tab through a native AppKit preview click')
	open_command_palette(mut editor, 'Switch Tab')
	send(mut editor, platform.key_enter, 0, '')
	send(mut editor, 0, 0, 'b.txt')
	appkit_key(mut editor, '\r', 36, platform.mod_shift)
	assert editor.prompt == .none && editor.document().text() == 'another file'
	appkit_pointer(mut editor, .mouse_down, left + 60, 133)
	appkit_pointer(mut editor, .mouse_up, left + 60, 133)
	assert editor.document().text() == 'last file'
	// The search tab follows the file it was opened from.
	appkit_key(mut editor, '4', 21, platform.mod_super)
	assert editor.document().text() == 'another file'
	println('editor integration: native AppKit Shift+Enter keeps a preview from Switch Tab')
}

// live_clipboard is the private clipboard's text, for failure messages.
fn live_clipboard() string {
	text := C.zp_test_clipboard_text()
	defer { unsafe { C.free(text) } }
	return unsafe { cstring_to_vstring(text) }
}
