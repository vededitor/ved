// SPDX-License-Identifier: GPL-3.0-or-later
module editorhost

import modules.platform.native.editorplatform
import ui

fn test_tick_worker_stops_once_and_cannot_restart_after_cleanup() {
	mut ticks := HostTicks{}
	ticks.start(ui.UiDispatcher{})
	assert ticks.worker != none
	ticks.stop()
	assert ticks.stopping.load()
	assert ticks.worker == none
	ticks.stop()
	ticks.start(ui.UiDispatcher{})
	assert ticks.worker == none
}

fn test_late_tick_cannot_consume_another_windows_callback() {
	mut previous := HostTicks{}
	current := HostTicks{}
	previous.queued.store(true)
	previous.stop()
	assert !previous.queued.load()
	assert !previous.take_tick(voidptr(&previous))
	current.queued.store(true)
	assert !current.take_tick(voidptr(&previous))
	assert current.queued.load()
	assert current.take_tick(voidptr(&current))
	assert !current.take_tick(voidptr(&current))
	current.queued.store(true)
	assert current.take_tick(unsafe { nil })
}

fn test_keys_keep_previous_host_identities() {
	assert editor_key(65) == u64(`a`)
	assert editor_key(90) == u64(`z`)
	assert editor_key(49) == u64(`1`)
	assert editor_key(91) == u64(`[`)
	assert editor_key(47) == u64(`/`)
	assert editor_key(32) == u64(` `)
	assert editor_key(259) == editorplatform.key_backspace
	assert editor_key(261) == editorplatform.key_delete
	assert editor_key(257) == editorplatform.key_enter
	assert editor_key(335) == editorplatform.key_enter
	assert editor_key(263) == editorplatform.key_left
	assert editor_key(291) == editorplatform.key_f2
	assert editor_key(294) == editorplatform.key_f5
	assert editor_key(299) == editorplatform.key_f10
	assert editor_key(348) == editorplatform.key_menu
	assert editor_key(161) == 0
	assert is_modifier_key(340) && is_modifier_key(347) && !is_modifier_key(348)
}

fn test_modifiers_map_to_x11_mask() {
	assert editor_modifiers(1 | 2 | 4 | 8) == editorplatform.mod_shift | editorplatform.mod_control | editorplatform.mod_alt | editorplatform.mod_super
	assert editor_modifiers(8) == editorplatform.mod_super
	assert editor_modifiers(0x100) == 0
}

fn test_text_codes_exclude_controls_and_surrogates() {
	assert is_text_code(u32(`a`))
	assert is_text_code(0x1f600)
	assert !is_text_code(0x7f)
	assert !is_text_code(u32(`\r`))
	assert !is_text_code(0xd800)
	assert !is_text_code(0x110000)
	assert editor_button(0) == 1 && editor_button(1) == 3 && editor_button(2) == 2 && editor_button(256) == 0
}

fn test_focus_change_breaks_pointer_and_text_sequences() {
	mut host := Host{}
	host.buttons = 2
	host.ticks.dragging.store(true)
	assert host.clicks.press(1, 10, 10, 1000) == 1
	assert host.wheel.rows(-8, true) == 0
	assert host.text.key_down(32, 1) == none
	assert host.text.character(0xd83d) == none

	host.reset_input()
	assert host.buttons == 0 && !host.ticks.dragging.load()
	assert host.clicks.press(1, 10, 10, 1100) == 1
	assert host.wheel.rows(-8, true) == 0
	assert host.text.character(0xde00) == none
	space := host.text.character(u32(` `)) or { panic('missing committed space') }
	assert !space.direct_text && space.modifiers == 0

	// A shortcut in the old window must not suppress committed text.
	assert host.text.key_down(80, 8) != none
	host.reset_input()
	committed := host.text.character(0xe9) or { panic('missing composed text') }
	assert committed.text == 'é'
}

fn test_trackpad_movement_accumulates_whole_rows() {
	mut wheel := WheelAccumulator{}
	// 32 points of precise movement is one wheel step of three rows.
	assert wheel.rows(-5, true) == 0
	assert wheel.rows(-5, true) == 0
	assert wheel.rows(-22, true) == 3
	assert wheel.rows(1, false) == -3
	assert wheel_columns(-32, true) == 1
	assert wheel_columns(2, false) == -2
}

fn test_clicks_count_like_x11() {
	mut clicks := ClickCounter{}
	assert clicks.press(1, 10, 10, 1000) == 1
	assert clicks.press(1, 12, 9, 1300) == 2
	assert clicks.press(1, 12, 9, 1600) == 3
	assert clicks.press(1, 12, 9, 1700) == 3
	assert clicks.press(1, 12, 9, 2200) == 1
	clicks.moved(40, 40)
	assert clicks.press(1, 40, 40, 2300) == 1
	assert clicks.press(3, 40, 40, 2400) == 1
}

fn test_text_input_follows_appkit_semantics() {
	mut input := TextInput{}
	// A plain key press supplies its text through the next character event.
	assert input.key_down(65, 0) == none
	typed := input.character(u32(`a`)) or { panic('missing text') }
	assert typed.text == 'a' && typed.key == u64(`a`) && typed.direct_text && typed.modifiers == 0
	// Space keeps its modifiers for the sidebar.
	assert input.key_down(32, 1) == none
	space := input.character(u32(` `)) or { panic('missing space') }
	assert space.modifiers == editorplatform.mod_shift && space.direct_text
	// Composed and non-ASCII text is committed without a key identity.
	assert input.key_down(69, 4) == none
	accented := input.character(0xe9) or { panic('missing composed text') }
	assert accented.text == 'é' && accented.key == 0 && !accented.direct_text
	// UTF-16 surrogate pairs become one scalar.
	assert input.character(0xd83d) == none
	emoji := input.character(0xde00) or { panic('missing emoji') }
	assert emoji.text == '😀' && emoji.key == 0
	assert input.character(0xde00) == none
	// Shortcuts are keys without text; their characters are dropped.
	shortcut := input.key_down(80, 8 | 1) or { panic('missing shortcut') }
	assert shortcut.key == u64(`p`) && shortcut.modifiers == editorplatform.mod_super | editorplatform.mod_shift
	assert shortcut.text == ''
	assert input.character(u32(`P`)) == none
	// Function keys arrive once; their control characters are not text.
	enter := input.key_down(257, 0) or { panic('missing enter') }
	assert enter.key == editorplatform.key_enter
	assert input.character(u32(`\r`)) == none
	assert input.key_down(340, 1) == none
}

fn stub_title(_ string) {}

fn stub_set_clipboard(_ string) bool { return true }

fn stub_clipboard() ?string { return 'pasted\ntext' }

fn stub_binary_clipboard() ?string { return 'a\x00b' }

fn test_hosted_raster_queues_events_and_scales_pixels() {
	services := editorplatform.HostServices{ set_title: stub_title, set_clipboard: stub_set_clipboard, clipboard_text: stub_clipboard }
	mut window := editorplatform.hosted(40, 30, services)!
	assert window.is_hosted() && !window.is_headless()
	window.push_event(editorplatform.Event{ kind: .key_down, key: u64(`a`), text: 'a', direct_text: true })
	window.push_event(editorplatform.Event{ kind: .mouse_down, x: 3, y: 4, button: 1, click_count: 2 })
	window.request_clipboard()!
	assert window.pending_events() == 3
	first := window.poll(30)!
	assert first.kind == .key_down && first.text == 'a' && first.direct_text
	second := window.poll(30)!
	assert second.kind == .mouse_down && second.click_count == 2
	reply := window.poll(30)!
	assert reply.kind == .clipboard && reply.clipboard_reply && reply.text == 'pasted\ntext'
	idle := window.poll(30)!
	assert idle.kind == .none
	copied := 'copied'
	window.set_clipboard(&copied)!
	window.begin_frame(editorplatform.Color{ r: 1, g: 0, b: 0 })!
	window.present()!
	assert window.frame_pending()
	assert window.take_frame() && !window.take_frame()
	mut pixels := []u8{}
	width, height := window.copy_rgba(mut pixels)!
	assert width == 40 && height == 30 && pixels.len == 40 * 30 * 4
	assert pixels[0] == 255 && pixels[1] == 0 && pixels[2] == 0 && pixels[3] == 255
	window.set_scale(2)!
	window.begin_frame(editorplatform.Color{ r: 0, g: 0, b: 1 })!
	scaled_width, scaled_height := window.copy_rgba(mut pixels)!
	assert scaled_width == 80 && scaled_height == 60 && pixels.len == 80 * 60 * 4
	assert pixels[2] == 255 && pixels[0] == 0
	window.resize(50, 20)!
	resized_width, resized_height := window.pixel_size()!
	assert resized_width == 100 && resized_height == 40
}

fn test_hosted_clipboard_rejects_nul_text() {
	services := editorplatform.HostServices{ set_title: stub_title, set_clipboard: stub_set_clipboard, clipboard_text: stub_binary_clipboard }
	mut window := editorplatform.hosted(10, 10, services)!
	window.request_clipboard()!
	reply := window.poll(0)!
	assert reply.kind == .input_error && reply.clipboard_reply
}

fn test_hosted_raster_requires_services() {
	if _ := editorplatform.hosted(10, 10, editorplatform.HostServices{}) {
		assert false
	}
}
