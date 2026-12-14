module windowsevents

import sync.arc

struct ReleaseCounter {
mut:
	count int
}

fn native_release(id u64) {
	mut counter := unsafe { &ReleaseCounter(voidptr(id)) }
	counter.count++
}

struct CallbackContext {
	state u64
	kind  CallbackKind
mut:
	released int
}

fn callback_release(id u64) {
	mut context := unsafe { &CallbackContext(voidptr(id)) }
	context.released++
}

struct Recorded implements IClone {
	kind  CallbackKind
	hwnd  u64
	event CallbackEvent
}

struct FakeState {
mut:
	handles                []arc.Arc[windowsevents.NativeHandle]
	calls                  []NativeCall
	recorded               []Recorded
	input_requests         []InputRequest
	logs                   []string
	tasks                  []DeferredTask
	windows                []Window
	contexts               []arc.Arc[windowsevents.CallbackContext]
	backend_releases       int
	key_states             map[u16]i64
	keyboard               []u8   = []u8{len: 256}
	unicode                []u16  = [u16(97)]
	plain_unicode          []u16  = [u16(97)]
	unicode_result         i64    = 1
	plain_unicode_result   i64    = 1
	key_name               string = 'a'
	key_found              bool   = true
	key_modifiers          ?Modifiers
	propagate              bool = true
	should_close           bool = true
	area                   ?WindowControlArea
	fail_callback          bool
	fail_ops               []NativeOp
	replace_input_once     bool
	reenter_draw_once      bool
	reenter_getobject_once bool
	reenter_input_once     bool
	reentered              int
	visible                bool = true
	zoomed                 bool
	enabled                bool = true
	monitor                u64  = 77
	display_found          bool = true
	window_rect            Rect = Rect{ left: 10, top: 20, right: 210, bottom: 120 }
	work_rect              Rect = Rect{ left: 10, top: 20, right: 810, bottom: 620 }
	suggested_rect         Rect = Rect{ left: 1, top: 2, right: 401, bottom: 202 }
	client_offset          DevicePoint
	calc_top               int = 9
	dpi                    u64 = 144
	clicks                 u64
	appearance             Appearance = .dark
	parameter              []u16
	runnables              []u64
	receiver_failed        bool
	manipulation           []Input
	focus                  u64   = 1
	ime_context            u64   = 7
	composition            []u16 = [u16(0x3042), 0x3044]
	result_text            []u16 = [u16(0x3046)]
	attributes             []u8  = [u8(0), 1]
	cursor                 i64
	attribute_result       i64        = 2
	accepts_text           bool       = true
	caret_range            ?TextRange = TextRange{ start: 2, end: 3 }
	caret_bounds           ?Bounds    = Bounds{ origin: Point{ x: 3, y: 4 }, size: Size{ width: 1, height: 5 } }
	counters               []arc.Arc[windowsevents.ReleaseCounter]
}

fn new_fake() arc.Arc[windowsevents.FakeState] {
	mut handles := []arc.Arc[windowsevents.NativeHandle]{}
	mut counters := []arc.Arc[windowsevents.ReleaseCounter]{}
	for id in 1 .. 17 {
		counter := arc.new(ReleaseCounter{})
		handles << arc.new(NativeHandle{ raw: u64(id), resource: NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: native_release } })
		counters << counter
	}
	return arc.new(FakeState{ handles: handles, counters: counters })
}

fn fake_state(resource &NativeResource) &FakeState {
	return unsafe { &FakeState(voidptr(resource.id)) }
}

fn backend_release(id u64) {
	mut state := unsafe { &FakeState(voidptr(id)) }
	state.backend_releases++
}

fn fake_log(resource &NativeResource, _ LogLevel, message &string) {
	mut state := unsafe { fake_state(resource) }
	state.logs << message.clone()
}

fn fake_defer(resource &NativeResource, task DeferredTask) ! {
	mut state := unsafe { fake_state(resource) }
	state.tasks << task
}

fn backend(state &arc.Arc[windowsevents.FakeState]) Backend {
	return Backend{ resource: NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: backend_release }, call: fake_call, defer_task: fake_defer, log: fake_log }
}

fn fixture_window(state &arc.Arc[windowsevents.FakeState], initial Snapshot, shared_state &SharedState) Window {
	return new_window(backend(state), Config{ hwnd: 1, platform_window: 99, validation_number: 123, hide_title_bar: true }, initial, shared_state.clone())
}

fn callback_fixture(state &FakeState, kind CallbackKind) Callback {
	mut inner := unsafe { state }
	context := arc.new(CallbackContext{ state: unsafe { u64(voidptr(state)) }, kind: kind })
	id := unsafe { u64(voidptr(context.get())) }
	inner.contexts << context
	return Callback{ resource: NativeResource{ id: id, release: callback_release }, invoke: fake_callback }
}

fn input_handler(state &FakeState) InputHandler {
	mut inner := unsafe { state }
	context := arc.new(CallbackContext{ state: unsafe { u64(voidptr(state)) }, kind: .input })
	id := unsafe { u64(voidptr(context.get())) }
	inner.contexts << context
	return InputHandler{ resource: NativeResource{ id: id, release: callback_release }, call: fake_input }
}

fn fake_callback(resource &NativeResource, window &Window, event &CallbackEvent) !CallbackReply {
	context := unsafe { &CallbackContext(voidptr(resource.id)) }
	mut state := unsafe { &FakeState(voidptr(context.state)) }
	state.recorded << Recorded{ kind: context.kind, hwnd: window.owner.get().config.hwnd, event: event.clone() }
	if state.fail_callback {
		state.fail_callback = false
		return error('fixture callback failed')
	}
	if context.kind == .input && state.reenter_input_once {
		state.reenter_input_once = false
		assert window.handle_msg(1, wm_lbuttondown, 0, pack_point(3, 4))! == 1
		state.reentered++
	}
	if context.kind == .input && state.replace_input_once {
		state.replace_input_once = false
		window.on(.input, callback_fixture(state, .input))
	}
	if context.kind == .request_frame && state.reenter_draw_once {
		state.reenter_draw_once = false
		assert state.windows[0].handle_msg(2, wm_gpui_force_update_window, 123, 0)! == 0
		state.reentered++
	}
	return CallbackReply{ propagate: state.propagate, boolean: state.should_close, area: state.area }
}

fn fake_input(resource &NativeResource, _ &Window, request &InputRequest) !InputReply {
	context := unsafe { &CallbackContext(voidptr(resource.id)) }
	mut state := unsafe { &FakeState(voidptr(context.state)) }
	state.input_requests << request.clone()
	return match request.kind {
		.selected_text_range { InputReply{ range: state.caret_range } }
		.bounds_for_range { InputReply{ bounds: state.caret_bounds } }
		.query_accepts_text_input { InputReply{ accepted: state.accepts_text } }
		.replace_text, .replace_and_mark_text { InputReply{} }
	}
}

fn (state &FakeState) handle(id u64) arc.Arc[windowsevents.NativeHandle] {
	return state.handles[int(id) - 1].clone()
}

fn (state &FakeState) native_handle(id u64) NativeReply {
	return NativeReply{ handles: [state.handle(id)] }
}

fn wide_bytes(units &[]u16) []u8 {
	mut bytes := []u8{cap: units.len * 2}
	for index in 0 .. units.len {
		unit := (*units)[index]
		bytes << u8(unit)
		bytes << u8(unit >> 8)
	}
	return bytes
}

fn fake_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { fake_state(resource) }
	state.calls << call.clone()
	if call.op in state.fail_ops { return error('fixture ${call.op} failed') }
	match call.op {
		.def_window_proc {
			if call.message == wm_nccalcsize { state.calc_top = 55 }
			return NativeReply{ integer: 900 }
		}
		.monitor_from_window { return NativeReply{ count: state.monitor } }
		.new_display {
			return NativeReply{ found: state.display_found, display: Display{ id: call.target, handle: call.target, bounds: Bounds{ size: Size{ width: 1000, height: 1000 } } } }
		}
		.monitor_info { return NativeReply{ found: true, rect: state.work_rect } }
		.get_dpi { return NativeReply{ count: state.dpi } }
		.get_window_rect { return NativeReply{ rect: state.window_rect } }
		.is_zoomed { return NativeReply{ boolean: state.zoomed } }
		.is_window_enabled { return NativeReply{ boolean: state.enabled } }
		.is_window_presentable { return NativeReply{ boolean: state.visible } }
		.get_focus { return NativeReply{ count: state.focus } }
		.set_timer { return NativeReply{ count: call.index } }
		.screen_to_client {
			return NativeReply{ point: DevicePoint{ x: call.point.x - state.client_offset.x, y: call.point.y - state.client_offset.y } }
		}
		.get_key_state { return NativeReply{ integer: state.key_states[call.key] or { 0 } } }
		.get_keyboard_state { return NativeReply{ bytes: state.keyboard.clone() } }
		.to_unicode {
			modified := call.bytes[vk_control] & 0x80 != 0 || call.bytes[vk_menu] & 0x80 != 0 || call.bytes[vk_lwin] & 0x80 != 0 || call.bytes[vk_rwin] & 0x80 != 0
			return if modified {
				NativeReply{ integer: state.unicode_result, wide: state.unicode.clone() }
			} else {
				NativeReply{ integer: state.plain_unicode_result, wide: state.plain_unicode.clone() }
			}
		}
		.get_keystroke_key {
			return NativeReply{ found: state.key_found, text: state.key_name.clone(), modifiers: state.key_modifiers or { call.modifiers } }
		}
		.get_system_metrics_for_dpi {
			return NativeReply{ integer: if call.index == sm_cxpaddedborder {
				i64(2)
			} else if call.index == sm_cxsizeframe {
				i64(6)
			} else {
				i64(8)
			} }
		}
		.system_appearance { return NativeReply{ appearance: state.appearance } }
		.read_wide_parameter { return NativeReply{ wide: state.parameter.clone() } }
		.read_calc_rect { return NativeReply{ rect: Rect{ top: state.calc_top } } }
		.write_calc_top { state.calc_top = int(call.integer) }
		.read_rect { return NativeReply{ rect: state.suggested_rect } }
		.border_update { return NativeReply{ size: DeviceSize{ width: 10, height: 20 } } }
		.click_update {
			state.clicks++
			return NativeReply{ count: state.clicks }
		}
		.system_settings_update {
			return NativeReply{ found: true, wheel_scroll_lines: 5, wheel_scroll_chars: 6 }
		}
		.direct_manipulation_drain {
			inputs := state.manipulation.clone()
			for state.manipulation.len > 0 {
				old := state.manipulation.pop()
				drop_owned(old)
			}
			return NativeReply{ inputs: inputs }
		}
		.receiver_next {
			if state.runnables.len == 0 {
				if state.receiver_failed {
					state.receiver_failed = false
					return NativeReply{ found: true, failed: true }
				}
				return NativeReply{}
			}
			id := state.runnables[0]
			state.runnables.delete(0)
			return NativeReply{ found: true, handles: [state.handle(id)] }
		}
		.ime_get_context { return NativeReply{ count: state.ime_context } }
		.ime_composition_query {
			if call.index == gcs_cursorpos { return NativeReply{ integer: state.cursor } }
			if call.index == gcs_compattr {
				return if call.boolean {
					NativeReply{ integer: state.attribute_result, bytes: state.attributes.clone() }
				} else {
					NativeReply{ integer: state.attributes.len }
				}
			}
			wide := if call.index == gcs_resultstr {
				state.result_text.clone()
			} else {
				state.composition.clone()
			}
			return if call.boolean {
				NativeReply{ integer: wide.len * 2, bytes: wide_bytes(&wide) }
			} else {
				NativeReply{ integer: wide.len * 2 }
			}
		}
		.a11y_focus_events { return state.native_handle(2) }
		.a11y_getobject { return state.native_handle(3) }
		.a11y_into_result {
			if state.reenter_getobject_once {
				state.reenter_getobject_once = false
				assert state.windows[0].handle_msg(1, wm_getobject, 7, 8)! == 321
				state.reentered++
			}
			return NativeReply{ integer: 321 }
		}
		.show_window_async, .set_window_pos, .kill_timer, .validate_rect, .enable_window,
		.set_foreground_window,
		.set_capture, .release_capture, .track_mouse, .set_cursor, .write_minmax, .post_message,
		.renderer_resize, .renderer_device_lost, .renderer_mark_drawable, .click_system_update,
		.configure_dwm_dark_mode, .direct_manipulation_scale, .direct_manipulation_update,
		.direct_manipulation_pointer, .execute_runnable, .ime_release_context,
		.ime_composition_window,
		.ime_candidate_window, .ime_associate_context, .ime_notify, .a11y_raise_events {
		}
	}
	return NativeReply{}
}

fn pack_point(x int, y int) i64 { return i64(u32(u16(i16(x))) | (u32(u16(i16(y))) << 16)) }

fn (state &FakeState) count(op NativeOp) int {
	mut count := 0
	for index in 0 .. state.calls.len { if state.calls[index].op == op { count++ } }
	return count
}

fn (state &FakeState) count_callback(kind CallbackKind) int {
	mut count := 0
	for index in 0 .. state.recorded.len { if state.recorded[index].kind == kind { count++ } }
	return count
}

fn (state &FakeState) last(op NativeOp) NativeCall {
	for index := state.calls.len - 1; index >= 0; index-- {
		if state.calls[index].op == op { return state.calls[index].clone() }
	}
	panic('missing native call ${op}')
}

fn (state &FakeState) last_callback(kind CallbackKind) Recorded {
	for index := state.recorded.len - 1; index >= 0; index-- {
		if state.recorded[index].kind == kind { return state.recorded[index].clone() }
	}
	panic('missing callback ${kind}')
}

fn (mut state FakeState) run_tasks() {
	for state.tasks.len > 0 {
		mut task := state.tasks.pop()
		task.run() or { panic(err) }
		task.run() or { panic(err) }
		drop_owned(task)
	}
}

fn (mut state FakeState) clear_windows() {
	for state.windows.len > 0 {
		window := state.windows.pop()
		drop_owned(window)
	}
}

fn (state &FakeState) assert_released(expected_backends int) {
	assert state.backend_releases == expected_backends
	for index in 0 .. state.handles.len {
		assert state.handles[index].strong_count() == 1, 'native handle ${index + 1}: ${state.handles[index].strong_count()}'
	}
	for index in 0 .. state.contexts.len {
		assert state.contexts[index].get().released == 1, 'callback resource ${index} released ${state.contexts[index].get().released} times'
	}
}

fn test_word_surrogate_character_and_immutable_key_rules() {
	assert signed_loword(pack_point(-12, -33)) == -12 && signed_hiword(pack_point(-12, -33)) == -33
	assert logical_point(8, 6, 2) == Point{ x: 4, y: 3 }
	assert parse_immutable(vk_f24) or { '' } == 'f24'
	assert parse_immutable(vk_browser_back) or { '' } == 'back'
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{}, &shared_state)
	assert window.parse_char_message(0xd83d) == none
	assert window.parse_char_message(0xde00) or { '' } == '😀'
	assert window.parse_char_message(0xdc00) == none
	assert state.get().logs.len == 1
	assert window.parse_char_message(0xd800) == none
	assert window.parse_char_message(65) or { '' } == 'A'
	assert window.snapshot().pending_surrogate == none
	assert window.parse_char_message(0x85) == none
	assert window.handle_msg(1, wm_char, 0x61, 0) or { panic(err) } == 0
	window.set_input_handler(input_handler(state.get()))
	assert window.handle_msg(1, wm_char, 0x62, 0) or { panic(err) } == 0
	assert state.get().input_requests.last().text == 'b'
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_keyboard_dead_keys_altgr_modifier_and_capslock_deduplication() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{}, &shared_state)
	window.on(.input, callback_fixture(state.get(), .input))
	{
		mut fake := unsafe { state.get() }
		fake.propagate = false
		fake.key_states[u16(vk_control)] = -128
		fake.keyboard[vk_control] = 0x80
		fake.unicode = [u16(0x20ac)]
		fake.plain_unicode = [u16(101)]
	}
	assert window.handle_keydown_msg(69, i64(1) << 30) or { panic(err) } == done(0)
	input := state.get().last_callback(.input).event.input
	assert input.kind == .key_down && input.is_held && input.prefer_character_input
	assert input.keystroke.key_char or { '' } == '€'
	assert input.keystroke.modifiers.control
	assert state.get().last(.to_unicode).bytes[vk_control] == 0
	assert window.handle_keydown_msg(vk_control, 0) or { panic(err) } == done(0)
	assert window.handle_keydown_msg(vk_control, 0) or { panic(err) } == done(1)
	{
		mut fake := unsafe { state.get() }
		fake.key_states[u16(vk_capital)] = 1
	}
	assert window.handle_keydown_msg(vk_capital, 0) or { panic(err) } == done(0)
	assert window.handle_keydown_msg(vk_capital, 0) or { panic(err) } == done(1)
	assert window.handle_keydown_msg(vk_packet, 0) or { panic(err) } == done(1)
	{
		mut fake := unsafe { state.get() }
		fake.unicode_result = -1
		fake.unicode = [u16(0x00b4)]
	}
	assert window.handle_keydown_msg(69, 0) or { panic(err) } == done(0)
	assert state.get().last_callback(.input).event.input.prefer_character_input
	{
		mut fake := unsafe { state.get() }
		fake.key_states[u16(vk_control)] = 0
	}
	assert window.handle_msg(1, wm_syskeyup, vk_control, 0) or { panic(err) } == 0
	assert window.handle_msg(1, wm_syskeyup, vk_control, 0) or { panic(err) } == 900
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_mouse_synthetic_suppression_capture_navigation_wheels_and_restoration() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{ scale_factor: 2, current_cursor: u64(44) }, &shared_state)
	window.on(.input, callback_fixture(state.get(), .input))
	window.on(.hovered, callback_fixture(state.get(), .hovered))
	shared_state.set_cursor_visible(false)
	assert window.handle_msg(1, wm_mousemove, 0, 0) or { panic(err) } == 1
	assert state.get().count_callback(.input) == 0 && state.get().count_callback(.hovered) == 1
	assert shared_state.is_cursor_visible() && state.get().last(.set_cursor).other == 44
	assert window.handle_msg(1, wm_mousemove, mk_lbutton, 0) or { panic(err) } == 1
	assert state.get().last_callback(.input).event.input.pressed_button == ?MouseButton(.left)
	{
		mut fake := unsafe { state.get() }
		fake.propagate = false
		fake.reenter_input_once = true
		fake.replace_input_once = true
	}
	assert window.handle_msg(1, wm_lbuttondown, 0, pack_point(8, 10)) or { panic(err) } == 0
	assert state.get().reentered == 1 && state.get().clicks == 1
	assert state.get().contexts[2].get().released == 1
	assert window.handle_msg(1, wm_lbuttonup, 0, pack_point(8, 10)) or { panic(err) } == 0
	assert state.get().last_callback(.input).event.input.click_count == 1
	assert state.get().count(.release_capture) == 1
	assert window.handle_msg(1, wm_xbuttondown, u64(xbutton2) << 16, pack_point(1, 2)) or { panic(err) } == 0
	assert state.get().last_callback(.input).event.input.button == .forward
	assert window.handle_msg(1, wm_xbuttondown, u64(7) << 16, 0) or { panic(err) } == 1
	{
		mut fake := unsafe { state.get() }
		fake.key_states[u16(vk_shift)] = -128
		fake.client_offset = DevicePoint{ x: 2, y: 4 }
	}
	assert window.handle_msg(1, wm_mousewheel, u64(120) << 16, pack_point(10, 12)) or { panic(err) } == 0
	assert state.get().last_callback(.input).event.input.delta == Point{ x: 3 }
	assert state.get().last_callback(.input).event.input.position == Point{ x: 4, y: 4 }
	assert window.handle_msg(1, wm_mousehwheel, u64(120) << 16, pack_point(10, 12)) or { panic(err) } == 0
	assert state.get().last_callback(.input).event.input.delta == Point{ x: -3 }
	assert window.handle_msg(1, wm_mouseleave, 0, 0) or { panic(err) } == 0
	assert !window.snapshot().hovered && shared_state.is_cursor_visible()
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_nonclient_buttons_hit_testing_and_cursor_policy() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{ current_cursor: u64(44) }, &shared_state)
	window.on(.hit_test, callback_fixture(state.get(), .hit_test))
	window.on(.input, callback_fixture(state.get(), .input))
	{
		mut fake := unsafe { state.get() }
		fake.area = .drag
	}
	assert window.handle_msg(1, wm_nchittest, 0, pack_point(0, 4)) or { panic(err) } == httopleft
	assert window.handle_msg(1, wm_nchittest, 0, pack_point(190, 4)) or { panic(err) } == httopright
	assert window.handle_msg(1, wm_nchittest, 0, pack_point(50, 4)) or { panic(err) } == httop
	assert window.handle_msg(1, wm_nchittest, 0, pack_point(50, 50)) or { panic(err) } == htcaption
	assert window.handle_msg(1, wm_nclbuttondblclk, htmaxbutton, pack_point(1, 2)) or { panic(err) } == 0
	assert window.handle_msg(1, wm_nclbuttonup, htmaxbutton, pack_point(1, 2)) or { panic(err) } == 0
	assert state.get().last(.show_window_async).integer == sw_maximize
	{
		mut fake := unsafe { state.get() }
		fake.zoomed = true
	}
	assert window.handle_msg(1, wm_nclbuttondown, htmaxbutton, 0) or { panic(err) } == 0
	assert window.handle_msg(1, wm_nclbuttonup, htmaxbutton, 0) or { panic(err) } == 0
	assert state.get().last(.show_window_async).integer == sw_normal
	assert window.handle_msg(1, wm_nclbuttondown, htclose, 0) or { panic(err) } == 0
	assert window.handle_msg(1, wm_nclbuttonup, htminbutton, 0) or { panic(err) } == 900
	assert window.snapshot().nc_button_pressed == none
	assert window.handle_msg(1, wm_setcursor, 0, htleft) or { panic(err) } == 900
	assert window.handle_msg(1, wm_setcursor, 0, 1) or { panic(err) } == 0
	assert state.get().last(.set_cursor).other == 44
	shared_state.set_cursor_visible(false)
	assert window.handle_msg(1, wm_setcursor, 0, 1) or { panic(err) } == 0
	assert state.get().last(.set_cursor).other == 0
	count := state.get().count(.set_cursor)
	assert window.handle_msg(1, wm_gpui_cursor_style_changed, 123, 77) or { panic(err) } == 0
	assert state.get().count(.set_cursor) == count
	assert window.handle_msg(1, wm_gpui_cursor_style_changed, 123, 0) or { panic(err) } == 0
	assert state.get().count(.set_cursor) == count + 1
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_minimize_restore_resize_failure_and_dpi_geometry() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{ scale_factor: 2, min_size: Size{ width: 10, height: 20 }, border_offset: DeviceSize{ width: 3, height: 4 } }, &shared_state)
	window.on(.request_frame, callback_fixture(state.get(), .request_frame))
	window.on(.resize, callback_fixture(state.get(), .resize))
	assert window.handle_msg(1, wm_getminmaxinfo, 0, 77) or { panic(err) } == 0
	assert state.get().last(.write_minmax).point == DevicePoint{ x: 23, y: 44 }
	assert window.handle_msg(1, wm_size, size_minimized, 0) or { panic(err) } == 0
	assert window.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 900
	assert window.handle_msg(1, wm_size, 0, pack_point(200, 100)) or { panic(err) } == 0
	assert state.get().count(.renderer_resize) == 0
	assert window.snapshot().logical_size == Size{ width: 100, height: 50 }
	{
		mut fake := unsafe { state.get() }
		fake.fail_ops = [.renderer_resize]
	}
	assert window.handle_msg(1, wm_size, 0, 0) or { panic(err) } == 0
	assert shared_state.devices_invalidated()
	assert window.snapshot().logical_size == Size{ width: 0.5, height: 0.5 }
	{
		mut fake := unsafe { state.get() }
		fake.fail_ops = []
		fake.zoomed = true
	}
	assert window.handle_msg(1, wm_dpichanged, 192, 0) or { panic(err) } == 0
	assert window.snapshot().scale_factor == 2
	assert state.get().last(.set_window_pos).size == DeviceSize{ width: 800, height: 600 }
	assert state.get().last(.set_window_pos).flags == u32(swp_nozorder | swp_noactivate | swp_framechanged)
	assert window.snapshot().logical_size == Size{ width: 400, height: 300 }
	assert window.handle_msg(1, wm_nccalcsize, 1, 99) or { panic(err) } == 900
	assert state.get().calc_top == 17
	{
		mut fake := unsafe { state.get() }
		fake.zoomed = false
	}
	assert window.handle_msg(1, wm_dpichanged, 96, 99) or { panic(err) } == 0
	assert state.get().last(.set_window_pos).size == DeviceSize{ width: 400, height: 200 }
	assert state.get().last(.set_window_pos).flags == u32(swp_nozorder | swp_noactivate)
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_deferred_activation_visibility_display_and_owned_task_lifetime() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{ last_visibility: .visible, logical_size: Size{ width: 10, height: 10 }, display: Display{ handle: 1, bounds: Bounds{ size: Size{ width: 100, height: 100 } } } }, &shared_state)
	for kind in [CallbackKind.input, .active, .visibility, .display_changed, .moved] {
		window.on(kind, callback_fixture(state.get(), kind))
	}
	assert window.handle_msg(1, wm_activate, 1, 0) or { panic(err) } == 900
	assert state.get().count_callback(.active) == 0 && state.get().count_callback(.input) == 1
	assert window.snapshot().last_reported_modifiers == none
	assert window.handle_msg(1, wm_move, 0, pack_point(200, 200)) or { panic(err) } == 0
	assert window.snapshot().display.handle == 77
	assert state.get().count_callback(.display_changed) == 0 && state.get().count_callback(.moved) == 1
	assert window.handle_msg(1, wm_gpui_presentability_changed, 999, 0) or { panic(err) } == 900
	assert window.handle_msg(1, wm_gpui_presentability_changed, 123, 0) or { panic(err) } == 0
	assert window.handle_msg(1, wm_showwindow, 0, 0) or { panic(err) } == 900
	{
		mut fake := unsafe { state.get() }
		fake.visible = false
	}
	assert state.get().tasks.len == 4
	assert window.owner.strong_count() == 5
	drop_owned(window)
	assert state.get().backend_releases == 0
	{
		mut fake := unsafe { state.get() }
		fake.run_tasks()
	}
	assert state.get().count_callback(.visibility) == 1 && state.get().count_callback(.display_changed) == 1 && state.get().count_callback(.active) == 1
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_cross_window_draw_reentry_force_recovery_and_frame_signal() {
	state := new_fake()
	shared_state := new_shared_state()
	first := fixture_window(&state, Snapshot{ frame_signal: FrameSignal{ at: 55, source: .local_schedule } }, &shared_state)
	second := new_window(backend(&state), Config{ hwnd: 2, validation_number: 123 }, Snapshot{}, shared_state.clone())
	first.on(.request_frame, callback_fixture(state.get(), .request_frame))
	second.on(.request_frame, callback_fixture(state.get(), .request_frame))
	first.on(.input, callback_fixture(state.get(), .input))
	{
		mut fake := unsafe { state.get() }
		fake.windows << second.clone()
		fake.reenter_draw_once = true
		fake.manipulation = [Input{ kind: .scroll, delta: Point{ y: 2 } }]
	}
	assert first.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	assert state.get().count_callback(.request_frame) == 1 && state.get().reentered == 1
	assert state.get().last_callback(.request_frame).event.frame.signal_at == ?i64(55)
	assert state.get().last_callback(.request_frame).event.frame.signal_source == .local_schedule
	assert second.snapshot().force_render_pending
	assert second.handle_msg(2, wm_paint, 0, 0) or { panic(err) } == 0
	assert state.get().last_callback(.request_frame).event.frame.force_render
	assert !second.snapshot().force_render_pending
	assert state.get().count(.renderer_mark_drawable) == 1
	assert first.handle_msg(1, wm_gpui_gpu_device_lost, 123, 77) or { panic(err) } == 0
	assert first.snapshot().force_render_pending
	assert first.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	assert state.get().count(.renderer_mark_drawable) == 2
	{
		mut fake := unsafe { state.get() }
		fake.fail_callback = true
	}
	if _ := first.handle_msg(1, wm_paint, 0, 0) {
		panic('expected callback error')
	} else {
		assert err.msg().contains('fixture callback failed')
	}
	assert first.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	{
		mut fake := unsafe { state.get() }
		fake.clear_windows()
	}
	drop_owned(second)
	drop_owned(first)
	assert shared_state.coordinator.strong_count() == 1
	drop_owned(shared_state)
	state.get().assert_released(2)
}

fn test_ime_composition_caret_fallback_commit_and_context_release() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{ scale_factor: 2 }, &shared_state)
	window.set_input_handler(input_handler(state.get()))
	assert window.handle_msg(1, wm_ime_startcomposition, 0, 0) or { panic(err) } == 0
	assert state.get().last(.ime_candidate_window).point == DevicePoint{ x: 6, y: 13 }
	assert state.get().count(.ime_release_context) == 1
	assert window.handle_msg(1, wm_ime_composition, 0, gcs_compstr | gcs_cursorpos | gcs_resultstr) or { panic(err) } == 0
	assert state.get().input_requests[state.get().input_requests.len - 2].text == 'う'
	assert state.get().input_requests.last().text == 'あい'
	assert state.get().input_requests.last().selected_range == ?TextRange(TextRange{})
	{
		mut fake := unsafe { state.get() }
		fake.attributes = [u8(1), 1]
		fake.cursor = 1
	}
	assert window.handle_msg(1, wm_ime_composition, 0, gcs_compstr | gcs_cursorpos) or { panic(err) } == 0
	assert state.get().input_requests.last().selected_range == ?TextRange(TextRange{ start: 2, end: 2 })
	assert window.handle_msg(1, wm_ime_composition, 0, 0) or { panic(err) } == 0
	assert state.get().input_requests.last().text == ''
	assert state.get().count(.ime_get_context) == state.get().count(.ime_release_context)
	{
		mut fake := unsafe { state.get() }
		fake.composition = [u16(0xd800), 65]
	}
	assert window.handle_msg(1, wm_ime_composition, 0, gcs_compstr) or { panic(err) } == 0
	assert state.get().input_requests.last().text == '�A'
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_ime_enable_is_focus_scoped_and_caret_handler_restores() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{}, &shared_state)
	window.on(.request_frame, callback_fixture(state.get(), .request_frame))
	window.set_input_handler(input_handler(state.get()))
	{
		mut fake := unsafe { state.get() }
		fake.accepts_text = false
		fake.focus = 2
	}
	assert window.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	assert !window.snapshot().ime_enabled && state.get().count(.ime_notify) == 0
	assert state.get().last(.ime_associate_context).flags == 0
	{
		mut fake := unsafe { state.get() }
		fake.accepts_text = true
	}
	assert window.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	assert window.snapshot().ime_enabled && state.get().last(.ime_associate_context).flags == iace_default
	{
		mut fake := unsafe { state.get() }
		fake.accepts_text = false
		fake.focus = 1
		fake.caret_range = none
	}
	assert window.handle_msg(1, wm_paint, 0, 0) or { panic(err) } == 0
	assert state.get().count(.ime_notify) == 1 && state.get().count(.ime_release_context) == 1
	assert window.handle_msg(1, wm_ime_startcomposition, 0, 0) or { panic(err) } == 0
	assert state.get().count(.ime_candidate_window) == 0
	assert window.handle_msg(1, wm_char, 65, 0) or { panic(err) } == 0
	assert state.get().input_requests.last().text == 'A'
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_accessibility_reentrant_conversion_and_focus_unlock() {
	state := new_fake()
	shared_state := new_shared_state()
	window := fixture_window(&state, Snapshot{}, &shared_state)
	window.set_accessibility(state.get().handle(1))
	{
		mut fake := unsafe { state.get() }
		fake.windows << window.clone()
		fake.reenter_getobject_once = true
	}
	assert window.handle_msg(1, wm_getobject, 4, 5) or { panic(err) } == 321
	assert state.get().reentered == 1 && state.get().count(.a11y_getobject) == 2
	assert state.get().handles[1].strong_count() == 1 && state.get().handles[2].strong_count() == 1
	assert window.handle_msg(1, wm_activate, 1, 0) or { panic(err) } == 900
	assert state.get().count(.a11y_raise_events) == 1
	{
		mut fake := unsafe { state.get() }
		fake.run_tasks()
		fake.clear_windows()
	}
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
}

fn test_theme_timer_close_destroy_and_validation_routes() {
	state := new_fake()
	shared_state := new_shared_state()
	window := new_window(backend(&state), Config{ hwnd: 1, platform_window: 99, validation_number: 123, parent_hwnd: u64(4), hide_title_bar: true }, Snapshot{}, shared_state.clone())
	for kind in [CallbackKind.appearance_changed, .request_frame, .should_close, .close] {
		window.on(kind, callback_fixture(state.get(), kind))
	}
	{
		mut fake := unsafe { state.get() }
		fake.parameter = 'ImmersiveColorSet'.runes().map(u16(it))
		fake.runnables = [u64(4), 5]
		fake.receiver_failed = true
	}
	assert window.handle_msg(1, wm_settingchange, 0, 5) or { panic(err) } == 0
	assert window.snapshot().appearance == .dark && state.get().count(.configure_dwm_dark_mode) == 1
	assert window.handle_msg(1, wm_settingchange, 1, 0) or { panic(err) } == 0
	assert window.snapshot().wheel_scroll_lines == 5 && window.snapshot().wheel_scroll_chars == 6
	assert window.handle_msg(1, wm_entersizemove, 0, 0) or { panic(err) } == 900
	assert window.handle_msg(1, wm_timer, 1, 0) or { panic(err) } == 0
	assert state.get().count(.execute_runnable) == 2
	assert window.handle_msg(1, wm_exitsizemove, 0, 0) or { panic(err) } == 900
	assert state.get().count(.kill_timer) == 1
	assert window.handle_msg(1, wm_create, 0, 0) or { panic(err) } == 0
	assert state.get().last(.set_window_pos).flags & swp_nosendchanging != 0
	assert window.handle_msg(1, wm_inputlangchange, 0, 0) or { panic(err) } == 0
	assert state.get().last(.post_message).message == wm_gpui_keyboard_layout_changed
	assert window.handle_msg(1, wm_gpui_gpu_device_lost, 124, 8) or { panic(err) } == 900
	assert state.get().count(.renderer_device_lost) == 0
	{
		mut fake := unsafe { state.get() }
		fake.should_close = false
	}
	assert window.handle_msg(1, wm_close, 0, 0) or { panic(err) } == 0
	{
		mut fake := unsafe { state.get() }
		fake.should_close = true
	}
	assert window.handle_msg(1, wm_close, 0, 0) or { panic(err) } == 900
	assert window.handle_msg(1, wm_destroy, 0, 0) or { panic(err) } == 0
	assert state.get().count_callback(.close) == 1 && state.get().count(.enable_window) == 1 && state.get().count(.set_foreground_window) == 1
	assert state.get().last(.post_message).message == wm_gpui_close_one_window
	assert window.handle_msg(1, wm_destroy, 0, 0) or { panic(err) } == 0
	assert state.get().count_callback(.close) == 1
	drop_owned(window)
	drop_owned(shared_state)
	state.get().assert_released(1)
	{
		mut fake := unsafe { state.get() }
		for fake.handles.len > 0 {
			mut handle := fake.handles.pop()
			handle.drop()
		}
	}
	for index in 0 .. state.get().counters.len {
		assert state.get().counters[index].get().count == 1
	}
}

fn test_missing_native_dependency_is_explicit_and_draw_guard_recovers() {
	shared_state := new_shared_state()
	window := new_window(Backend{}, Config{ hwnd: 1 }, Snapshot{}, shared_state.clone())
	assert window.handle_msg(1, wm_mouseactivate, 0, 0) or { panic(err) } == ma_activate
	if _ := window.handle_msg(1, 0xffff, 0, 0) {
		panic('expected native error')
	} else {
		assert err.msg().contains('missing windowsevents native dependency: def_window_proc')
	}
	drop_owned(window)
	assert shared_state.coordinator.strong_count() == 1
	drop_owned(shared_state)
}
