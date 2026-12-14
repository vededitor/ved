// SPDX-License-Identifier: Apache-2.0
module x11client

import math

struct FrameRecord {
	window  u64
	present bool
	at      u64
	source  u64
}

struct Fixture implements Owned {
mut:
	next_id             u64
	acquired            int
	released            int
	live                [2048]int
	service             u64
	trace               []string
	inputs              []Input
	events              []Event
	poll_index          int
	callbacks           map[int]Callback
	fail_op             NativeOp
	fail_enabled        bool
	atom_zero           int
	cursor_fail         bool
	cursor_none         bool
	now                 u64
	xim                 bool
	xim_failure         bool
	xim_handled         bool
	xim_connected       bool
	xim_callback        []XimCallback
	clip_owner          bool
	property            []u8
	format              u8
	devices             []DeviceInfo
	env                 []string
	dpi                 ?f32
	monitors            []Monitor
	randr_major         u32
	randr_minor         u32
	crtcs               []CrtcInfo
	outputs             []OutputInfo
	primary             u32
	compose_status      ComposeStatus
	compose_text        []string
	compose_symbol      ?u64
	layout              string
	masks               XkbMasks
	modifiers           Modifiers
	capslock            bool
	weak                []WeakClient
	reenter             bool
	fail_registration   int
	registrations       int
	cursor_loads        int
	generated           u64
	levels              []LogLevel
	frames              []FrameRecord
	last_spot           []i64
	seen_atoms          Atoms
	seen_params_payload int
	display_text        string
}

__global fixture = Fixture{}

fn fixture_release(kind NativeKind, id u64) {
	assert fixture.live[id] > 0, 'double native final release'
	if kind != .service && fixture.service > 0 {
		assert fixture.live[fixture.service] > 0, 'service context dropped before native resource'
	}
	fixture.live[id]--
	fixture.released++
	fixture.trace << 'release:' + kind.str() + ':' + id.str()
}

fn fixture_native(kind NativeKind) Native {
	fixture.next_id++
	id := fixture.next_id
	fixture.live[id]++
	fixture.acquired++
	return new_native(id, kind, fixture_release, NativeList{})
}

fn fixture_named_native(kind NativeKind, id u64) Native {
	fixture.live[id]++
	fixture.acquired++
	return new_native(id, kind, fixture_release, NativeList{})
}

fn fixture_now() u64 { return fixture.now }

fn fixture_distance(a Point, b Point) bool {
	return math.abs(a.x - b.x) <= 5 && math.abs(a.y - b.y) <= 5
}

fn fixture_log(level LogLevel, message string) {
	fixture.trace << 'log:' + message
	fixture.levels << level
}

fn fixture_check_reentry() {
	if !fixture.reenter || fixture.weak.len == 0 { return }
	weak := fixture.weak[0].clone()
	owners := get_client(&weak)
	if owners.values.len > 0 {
		assert has_windows(&owners.values[0])
	}
}

fn fixture_call(r &Request) !Reply {
	fixture.trace << r.op.str()
	if fixture.fail_enabled && r.op == fixture.fail_op { return error('injected native failure') }
	match r.op {
		.connect { return Reply{ handles: [fixture_native(.connection)], ids: [u64(0)] } }
		.query_xinput { return Reply{ major: 2, minor: 4 } }
		.setup { return Reply{ screens: [Screen{ root: 90 }, Screen{ root: 91 }] } }
		.atoms { return Reply{ atoms: Atoms{} } }
		.query_devices { return Reply{ devices: fixture.devices.clone() } }
		.intern_atom { return fixture_intern_atom(r) }
		.selection_owner { return Reply{ ids: [u64(80)] } }
		.get_property {
			return Reply{ bytes: fixture.property.clone(), int_value: 1, format: fixture.format }
		}
		.xkb_extension { return Reply{ bool_value: true } }
		.new_xkb_context { return Reply{ handles: [fixture_native(.xkb_context)] } }
		.xkb_device_id { return Reply{ int_value: 3 } }
		.keymap_from_device { return Reply{ handles: [fixture_native(.xkb_keymap)] } }
		.xkb_from_device, .xkb_new_state { return Reply{ handles: [fixture_native(.xkb_state)] } }
		.compose_new { return Reply{ handles: [fixture_native(.compose)] } }
		.xkb_layout_name { return Reply{ texts: [fixture.layout.clone()] } }
		.xkb_snapshot {
			return Reply{ masks: fixture.masks, modifiers: fixture.modifiers, capslock: fixture.capslock }
		}
		.xkb_update_mask { fixture.masks = r.masks }
		.resource_database { return Reply{ handles: [fixture_native(.resource_database)] } }
		.resource_float {
			if dpi := fixture.dpi { return Reply{ bool_value: true, float_value: dpi } }
			return Reply{}
		}
		.resource_string { return Reply{ texts: ['bGr'] } }
		.cursor_handle_new { return Reply{ handles: [fixture_native(.cursor_handle)] } }
		.clipboard_new { return Reply{ handles: [fixture_native(.clipboard)] } }
		.xim_new {
			if fixture.xim { return Reply{ handles: [fixture_native(.xim_client)] } }
			return error('no XIM')
		}
		.xim_handler_new { return Reply{ handles: [fixture_native(.xim_handler)] } }
		.gpu_context_new { return Reply{ handles: [fixture_native(.gpu_context)] } }
		.extension_present { return Reply{ bool_value: true } }
		.dri3_open { return Reply{ handles: [fixture_native(.descriptor)] } }
		.fd_metadata { return Reply{ ids: [u64(123)] } }
		.compositor_gpu_hint { return Reply{ handles: [fixture_native(.gpu_hint)] } }
		.register_source {
			fixture.registrations++
			if fixture.registrations == fixture.fail_registration {
				return error('register failed')
			}
			token := fixture_native(.registration)
			fixture.callbacks[int(token.id)] = r.callbacks[0].clone()
			return Reply{ handles: [token] }
		}
		.remove_source {
			if r.handles.len > 1 { fixture.callbacks.delete(int(r.handles[1].id)) }
		}
		.common_after_runnable { fixture.callbacks[-1] = r.callbacks[0].clone() }
		.common_clear_after_runnable { fixture.callbacks.delete(-1) }
		.poll_event {
			if fixture.poll_index < fixture.events.len {
				event := fixture.events[fixture.poll_index].clone()
				fixture.poll_index++
				return Reply{ poll: .event, event: event }
			}
			return Reply{ poll: .empty }
		}
		.generate_id {
			fixture.generated += 1
			return Reply{ handles: [fixture_named_native(.cursor, fixture.generated)] }
		}
		.new_window {
			fixture.seen_atoms = r.atoms
			fixture.seen_params_payload = r.params.opaque.len
			return Reply{ handles: [fixture_named_native(.window, r.ids[1])] }
		}
		.window_snapshot {
			return Reply{ window: WindowSnapshot{ handle: r.handles[0].id + 1000, should_close: true, ime_area: [Bounds{ origin: Point{ x: 2, y: 3 }, width: 4, height: 5 }] } }
		}
		.window_input {
			fixture.inputs << r.input.clone()
			fixture_check_reentry()
		}
		.window_set_visibility, .window_ime_commit, .window_ime_preedit, .window_set_active,
		.window_close {
			fixture_check_reentry()
		}
		.window_refresh {
			fixture.frames << FrameRecord{ window: r.handles[0].id, present: r.bool_value, at: r.ids[0], source: r.ids[1] }
			fixture_check_reentry()
		}
		.xim_create_ic, .xim_set_ic { fixture.last_spot = r.ints.clone() }
		.query_pointer { return Reply{ bool_value: true, point: Point{ x: 40, y: 80 } } }
		.xim_snapshot {
			return Reply{ connected: fixture.xim_connected, handler_window: 11, im_id: 5, ic_id: 6 }
		}
		.xim_filter {
			return Reply{
				connected:      fixture.xim_connected
				handler_window: 11
				im_id:          5
				ic_id:          6
				handled:        fixture.xim_handled
				xim_callbacks:  fixture.xim_callback.clone()
				failure:        if fixture.xim_failure {
					'xim died'
				} else {
					''
				}
			}
		}
		.keystroke {
			return Reply{ key: Keystroke{ key: 'key-' + r.ids[0].str(), key_char: ['a'], modifiers: r.input.modifiers } }
		}
		.keysym { return Reply{ ids: [u64(61)] } }
		.is_modifier { return Reply{ bool_value: false } }
		.compose_status { return Reply{ compose_status: fixture.compose_status } }
		.compose_utf8 { return Reply{ texts: fixture.compose_text.clone() } }
		.compose_keysym {
			if symbol := fixture.compose_symbol { return Reply{ ids: [symbol] } }
			return Reply{}
		}
		.keysym_name { return Reply{ texts: ['composed-key'] } }
		.dead_key { return Reply{ texts: ['dead'] } }
		.cursor_names { return Reply{ texts: ['first', 'second'] } }
		.load_cursor {
			fixture.cursor_loads++
			if fixture.cursor_fail { return error('cursor missing') }
			if fixture.cursor_none && r.texts[0] != 'left_ptr' {
				return Reply{ handles: [fixture_named_native(.cursor, 0)] }
			}
			return Reply{ handles: [fixture_native(.cursor)] }
		}
		.randr_version { return Reply{ major: fixture.randr_major, minor: fixture.randr_minor } }
		.randr_monitors { return Reply{ monitors: fixture.monitors.clone() } }
		.randr_resources {
			mut ids := []u64{}
			for crtc in fixture.crtcs { ids << u64(crtc.id) }
			return Reply{ ids: ids, modes: [ModeInfo{ id: 9, dot_clock: 148_500_000, htotal: 2200, vtotal: 1125 }] }
		}
		.randr_crtc_request {
			return Reply{ handles: [fixture_named_native(.descriptor, r.ids[0] + 300)] }
		}
		.randr_crtc_reply {
			id := u32(r.handles[0].id - 300)
			for c in fixture.crtcs { if c.id == id { return Reply{ crtc: c.clone() } } }
			return error('missing crtc')
		}
		.randr_output_primary { return Reply{ ids: [u64(fixture.primary)] } }
		.randr_output_request {
			return Reply{ handles: [fixture_named_native(.descriptor, r.ids[0] + 400)] }
		}
		.randr_output_reply {
			id := u32(r.handles[0].id - 400)
			for out in fixture.outputs { if out.id == id { return Reply{ output: out } } }
			return error('missing output')
		}
		.display_new { return Reply{ handles: [fixture_native(.display)] } }
		.screen_capture_sources {
			return Reply{ handles: [fixture_native(.screen_capture_receiver)] }
		}
		.clipboard_is_owner { return Reply{ bool_value: fixture.clip_owner } }
		.clipboard_get {
			return Reply{ clipboard: [ClipboardItem{ text: ['external'], metadata: 'external' }] }
		}
		.rust_display_f32 {
			return Reply{
				texts: [if fixture.display_text.len > 0 {
					fixture.display_text.clone()
				} else {
					r.float_value.str()
				}]
			}
		}
		.rust_debug_string { return fixture_debug_string(r) }
		.parse_rust_f32 { return Reply{ bool_value: r.texts[0] == '1.5', float_value: 1.5 } }
		.rust_collection_order { return fixture_collection_order(r) }
		.log_cursor_warning { fixture_log(.warn, r.texts[0].clone()) }
		.env_var { return Reply{ texts: fixture.env.clone() } }
		.file_uri_to_path {
			if r.texts[0].starts_with('file://') {
				return Reply{ texts: [r.texts[0][7..].clone()] }
			}
			return error('invalid file URI')
		}
		.common_snapshot { return Reply{ texts: ['dark'] } }
		.parse_button_layout { return Reply{ texts: r.texts.clone() } }
		else {}
	}
	return Reply{}
}

fn fixture_reset() {
	assert fixture.acquired == fixture.released, 'prior native owners leaked: ' + fixture.acquired.str() + ' / ' + fixture.released.str()
	fixture.next_id = 100
	fixture.generated = 800
	fixture.acquired = 0
	fixture.released = 0
	fixture.service = 0
	fixture.frames.clear()
	fixture.last_spot.clear()
	fixture.seen_params_payload = 0
	fixture.trace.clear()
	fixture.levels.clear()
	fixture.display_text = ''
	fixture.inputs.clear()
	fixture.events.clear()
	fixture.poll_index = 0
	fixture.callbacks.clear()
	fixture.fail_enabled = false
	fixture.atom_zero = 0
	fixture.cursor_fail = false
	fixture.cursor_none = false
	fixture.now = 1_000_000_000
	fixture.xim = false
	fixture.xim_failure = false
	fixture.xim_handled = false
	fixture.xim_connected = false
	fixture.xim_callback.clear()
	fixture.clip_owner = false
	fixture.property.clear()
	fixture.format = 32
	fixture.devices.clear()
	fixture.env.clear()
	fixture.dpi = none
	fixture.monitors.clear()
	fixture.randr_major = 1
	fixture.randr_minor = 6
	fixture.crtcs.clear()
	fixture.outputs.clear()
	fixture.primary = 1
	fixture.compose_status = .nothing
	fixture.compose_text.clear()
	fixture.compose_symbol = none
	fixture.layout = 'English'
	fixture.masks = XkbMasks{}
	fixture.modifiers = Modifiers{}
	fixture.capslock = false
	fixture.weak.clear()
	fixture.reenter = false
	fixture.fail_registration = 0
	fixture.registrations = 0
	fixture.cursor_loads = 0
}

fn fixture_host() Host {
	service := fixture_native(.service)
	fixture.service = service.id
	return Host{ call: fixture_call, log: fixture_log, now_ns: fixture_now, within_click_distance: fixture_distance, keepers: [service] }
}

fn fixture_client(with_xim bool) Client {
	host := fixture_host()
	mut state := State{ connection: [fixture_native(.connection)], loop_handle: [fixture_native(.loop_handle)], common: [fixture_native(.common)], screens: [Screen{ root: 90 }], xkb: [fixture_native(.xkb_state)], compose: [fixture_native(.compose)], resource_database: [fixture_native(.resource_database)], cursor_handle: [fixture_native(.cursor_handle)], clipboard: [fixture_native(.clipboard)], scale_factor: 2, keyboard_layout: 'English' }
	state.windows[11] = WindowRef{ window: fixture_named_native(.window, 11), is_mapped: true }
	state.windows[22] = WindowRef{ window: fixture_named_native(.window, 22), is_mapped: false }
	if with_xim {
		state.xim_client = [fixture_native(.xim_client)]
		state.xim_handler = [fixture_native(.xim_handler)]
	}
	return new_client(state, host)
}

fn assert_balanced() {
	if fixture.acquired != fixture.released {
		for id, count in fixture.live {
			if count > 0 { println('remaining native ' + id.str() + ' count ' + count.str()) }
		}
	}
	assert fixture.acquired == fixture.released, 'native balance: ' + fixture.acquired.str() + ' / ' + fixture.released.str()
	println('native acquisitions=' + fixture.acquired.str() + ' final_releases=' + fixture.released.str())
}

fn test_math_scroll_and_dpi() {
	println('test_math_scroll_and_dpi')
	fixture_reset()

	assert mode_refresh_rate(ModeInfo{}) == 16_000

	assert mode_refresh_rate(ModeInfo{ dot_clock: 148_500_000, htotal: 2200, vtotal: 1125 }) == 16666

	assert fp3232_to_f32(Fp3232{ integral: -2, frac: 0xffffffff }) == -1

	assert get_dpi_factor(1920, 1080, 508, 285) == 1

	assert get_dpi_factor(100000, 100000, 1, 1) == 1

	assert valid_scale_factor(1) && !valid_scale_factor(0) && !valid_scale_factor(-1) && !valid_scale_factor(f32(1e-40))

	assert !valid_scale_factor(f32(math.inf(1))) && !valid_scale_factor(f32(math.nan()))

	assert rust_f32_to_u32(f32(math.nan())) == 0 && rust_f32_to_u32(-2) == 0 && rust_f32_to_u32(1e20) == 0xffffffff
	h := Host{ log: fixture_log }
	mut pointer := PointerDeviceState{ horizontal: ScrollAxisState{ valuator_number: u16(1), multiplier: 3 }, vertical: ScrollAxisState{ valuator_number: u16(3), multiplier: 2 } }
	first := Event{
		valuator_mask: [u32(10)]
		axis_values:   [Fp3232{ integral: 10 }, Fp3232{ integral: 20 }]
	}

	assert get_scroll_delta_and_update_state(mut pointer, &first, &h) == none
	second := Event{
		valuator_mask: [u32(10)]
		axis_values:   [Fp3232{ integral: 8 }, Fp3232{ integral: 21 }]
	}
	delta := get_scroll_delta_and_update_state(mut pointer, &second, &h) or { panic('missing delta') }

	assert delta == Point{ x: 6, y: -2 }
	shifted := make_scroll_wheel_event(Point{}, delta, Modifiers{ shift: true })

	assert shifted.delta == Point{ x: -2, y: 0 }
	malformed := Event{ valuator_mask: [u32(10)], axis_values: []Fp3232{} }

	assert get_scroll_delta_and_update_state(mut pointer, &malformed, &h) == none

	assert pointer.horizontal.scroll_value or { 0 } == 8
	reset_pointer_device_scroll_positions(mut pointer)

	assert pointer.horizontal.scroll_value == none
	assert_balanced()
}

fn run_batch_case() {
	c := fixture_client(false)
	core := c.core.get()
	fixture.events = [Event{ kind: .key_release, detail: 9, time: 100 },
		Event{ kind: .expose, window: 11 }, Event{ kind: .key_press, detail: 9, time: 90 },
		Event{ kind: .xkb_map, detail: 1 }, Event{ kind: .other, detail: 4 },
		Event{ kind: .xkb_new_keyboard, detail: 2 }, Event{ kind: .key_release, detail: 3, time: 130 },
		Event{ kind: .key_press, detail: 4, time: 140 }]
	mut conn := []Native{}
	rlock core.storage {
		conn = core.storage.states[0].connection.clone()
	}
	owner := conn[0].clone()
	batch := poll_event_batch(&owner, &core.host) or { panic(err.msg()) }

	assert batch.refresh == [u32(11)]

	assert batch.values.len == 5

	assert batch.values[0].kind == .key_press

	assert batch.values[1].kind == .other

	assert batch.values[2].kind == .xkb_new_keyboard

	assert batch.values[3].kind == .key_release

	assert batch.values[4].kind == .key_press
}

fn test_event_coalescing() {
	println('test_event_coalescing')
	fixture_reset()
	run_batch_case()
	assert_balanced()
}

fn run_input_case() {
	c := fixture_client(false)
	fixture.weak = [downgrade_client(&c)]
	fixture.reenter = true

	assert handle_event(&c, Event{ kind: .button_press, window: 11, detail: 1, event_x: 131070, event_y: 262140 })
	fixture.now += 100_000
	handle_event(&c, Event{ kind: .button_press, window: 11, detail: 1, event_x: 131070, event_y: 262140 })

	assert fixture.inputs[0].position == Point{ x: 1, y: 2 }

	assert fixture.inputs[1].click_count == 2
	handle_event(&c, Event{ kind: .button_press, window: 11, detail: 4, pointer_emulated: true })

	assert fixture.inputs.len == 2
	handle_event(&c, Event{ kind: .button_press, window: 11, detail: 4, modifiers: Modifiers{ shift: true } })

	assert fixture.inputs[2].kind == .scroll && fixture.inputs[2].delta == Point{ x: 3, y: 0 }
	handle_event(&c, Event{ kind: .pinch_begin, window: 11 })
	handle_event(&c, Event{ kind: .pinch_update, window: 11, scale: 98304 })
	handle_event(&c, Event{ kind: .pinch_update, window: 11, scale: 131072 })
	handle_event(&c, Event{ kind: .pinch_end, window: 11 })

	assert fixture.inputs[4].zoom_delta == 0.5 && fixture.inputs[5].zoom_delta == 0.5

	assert fixture.inputs[6].phase == .ended
	handle_event(&c, Event{ kind: .focus_in, window: 11 })

	assert active_window(&c) or { 0 } == 1011
	handle_event(&c, Event{ kind: .focus_out, window: 11 })

	assert active_window(&c) == none
	fixture.reenter = false
	fixture.weak.clear()
}

fn test_input_and_unlocked_callbacks() {
	println('test_input_and_unlocked_callbacks')
	fixture_reset()
	run_input_case()
	assert_balanced()
}

fn run_clipboard_case() {
	c := fixture_client(false)
	fixture.fail_enabled = true
	fixture.fail_op = .clipboard_set
	write_to_clipboard(&c, ClipboardItem{ text: ['local'], metadata: 'rich' })
	fixture.fail_enabled = false
	fixture.clip_owner = true
	cached := read_from_clipboard(&c)

	assert cached.values.len == 1 && cached.values[0].metadata == 'rich'
	fixture.clip_owner = false
	external := read_from_clipboard(&c)

	assert external.values[0].text == ['external']
	fixture.property = [u8(11), 0, 0, 0, 99, 0, 0, 0, 22, 0, 0, 0, 1]
	stack := window_stack(&c)

	assert stack.valid && stack.values == [u64(1022), 1011]
}

fn test_clipboard_and_stacking() {
	println('test_clipboard_and_stacking')
	fixture_reset()
	run_clipboard_case()
	assert_balanced()
}

fn run_xim_case() {
	c := fixture_client(true)
	fixture.xim_connected = true
	fixture.xim_failure = true
	fixture.xim_callback = [XimCallback{ kind: .commit, window: 11, text: 'committed' }]
	fixture.events = [Event{ kind: .key_press, window: 11, detail: 25, state: 1 }]
	mut core := c.core.get()
	mut owners := []Native{}
	rlock core.storage {
		owners = core.storage.states[0].connection.clone()
	}
	conn := owners[0].clone()
	process_x11_events(&c, &conn) or { panic(err.msg()) }

	assert 'window_ime_commit' in fixture.trace

	assert fixture.inputs.len == 1 && fixture.inputs[0].kind == .key_down
	rlock core.storage {
		assert !has_xim(&core.storage.states[0])
	}

	assert fixture.trace.index('window_ime_commit') < fixture.trace.index('window_input')
}

fn test_xim_callback_before_error_fallback() {
	println('test_xim_callback_before_error_fallback')
	fixture_reset()
	run_xim_case()
	assert_balanced()
}

fn run_registration_case(fail int) {
	host := fixture_host()
	loop := fixture_native(.loop_handle)
	common := fixture_native(.common)
	fixture.fail_registration = fail
	environment := GraphicalEnvironment{ x11_display: [':0'], activation_token: ['secret'] }
	if fail > 0 {
		attach(clone_native(&loop), clone_native(&common), &environment, clone_host(&host)) or {
			assert err.msg().contains('register failed')
			return
		}
		assert false
	}
	mut connection := attach(loop, common, &environment, host) or { panic(err.msg()) }
	client := connection_deref(&connection)
	environment_copy := graphical_environment(&client)

	assert environment_copy.activation_token.len == 0

	assert fixture.callbacks.len == 3
	drop_connection(mut connection)

	assert fixture.callbacks.len == 0

	assert !has_windows(&client)
	// Connection shutdown does not invalidate remaining X11Client owners.

	assert compositor_name(&client) == 'X11'
}

fn test_connection_registration_and_rollback() {
	println('test_connection_registration_and_rollback')
	fixture_reset()
	run_registration_case(0)
	assert_balanced()
	fixture_reset()
	run_registration_case(2)
	assert_balanced()
}

fn escaped_display() Native {
	c := fixture_client(false)
	ds := displays(&c)

	assert ds.values.len == 1
	return clone_native(&ds.values[0])
}

fn run_escaped() {
	display := escaped_display()
	assert fixture.live[fixture.service] > 0
	assert display.kind == .display
}

fn test_native_result_retains_service_and_connection() {
	println('test_native_result_retains_service_and_connection')
	fixture_reset()
	run_escaped()
	assert_balanced()
}

fn run_cursor_case() {
	c := fixture_client(false)
	handle_event(&c, Event{ kind: .enter, window: 11 })
	hide_cursor_until_mouse_moves(&c)

	assert !is_cursor_visible(&c)
	set_cursor_style(&c, .ibeam)
	before := fixture.trace.filter(it == 'change_cursor').len
	handle_event(&c, Event{ kind: .motion, window: 11 })

	assert is_cursor_visible(&c)

	assert fixture.trace.filter(it == 'change_cursor').len == before + 1
	fixture.cursor_fail = true
	set_cursor_style(&c, .pointing_hand)
	count := fixture.cursor_loads
	set_cursor_style(&c, .arrow)
	set_cursor_style(&c, .pointing_hand)

	assert fixture.cursor_loads == count + 3 // Arrow miss gets its own three attempts; failed pointing-hand is cached.
}

fn test_cursor_hide_restore_and_failed_cache() {
	println('test_cursor_hide_restore_and_failed_cache')
	fixture_reset()
	run_cursor_case()
	assert_balanced()
}

fn run_scale_case() {
	h := fixture_host()
	conn := fixture_native(.connection)
	db := fixture_native(.resource_database)
	fixture.env = ['RaNdR']
	fixture.display_text = 'NATIVE-F32-DISPLAY'
	fixture.monitors = [
		Monitor{ width: 1920, height: 1080, width_mm: 508, height_mm: 285 },
		Monitor{ width: 3840, height: 2160, width_mm: 508, height_mm: 285, primary: true },
	]

	assert get_scale_factor(&conn, &db, 0, &h) == 2
	assert fixture.trace.any(it.contains('NATIVE-F32-DISPLAY'))
	fixture.env = ['1.5']
	assert get_scale_factor(&conn, &db, 0, &h) == 1.5
	fixture.env = ['']
	fixture.dpi = -96
	assert get_scale_factor(&conn, &db, 0, &h) == -1
	fixture.dpi = none
	fixture.randr_minor = 4
	fixture.primary = 1
	fixture.outputs = [
		OutputInfo{ id: 1, connected: true, mm_width: 508, mm_height: 285, crtc: 0 },
		OutputInfo{ id: 2, connected: true, mm_width: 508, mm_height: 285, crtc: 2 },
	]
	fixture.crtcs = [CrtcInfo{ id: 2, width: 3840, height: 2160, outputs: [u32(1), 2] }]

	assert legacy_get_randr_scale_factor(&conn, 90, &h) or { 0 } == 2
	fixture.atom_zero = 2
	assert !check_compositor_present(&conn, 90, &h)
	fixture.atom_zero = 3
	assert !check_compositor_present(&conn, 90, &h)
	fixture.atom_zero = 0
	assert check_compositor_present(&conn, 90, &h)
}

fn test_scale_and_compositor_branches() {
	println('test_scale_and_compositor_branches')
	fixture_reset()
	run_scale_case()
	assert_balanced()
}

fn run_pointer_case() {
	h := fixture_host()
	conn := fixture_native(.connection)
	fixture.devices = [
		DeviceInfo{ device_id: 5, device_type: .master_pointer, scroll: [ScrollData{ number: 2, horizontal: true, increment: Fp3232{ integral: 1 } }] },
		DeviceInfo{
			device_id:   7
			device_type: .slave_pointer
			scroll:      [
				ScrollData{ number: 2, horizontal: true, increment: Fp3232{ integral: 1 } },
				ScrollData{ number: 4, horizontal: true, increment: Fp3232{ integral: 2 } },
			]
		},
	]
	preserved := {
		u16(7): PointerDeviceState{ horizontal: ScrollAxisState{ valuator_number: u16(1), multiplier: 9, scroll_value: f32(100) } }
	}
	result := current_pointer_device_states(&conn, &h, &preserved)

	assert result.valid && result.values.len == 1

	assert result.values[7].horizontal.valuator_number or { 0 } == 4

	assert result.values[7].horizontal.multiplier == 1.5

	assert result.values[7].horizontal.scroll_value or { 0 } == 100
}

fn test_pointer_requery_and_last_class_precedence() {
	println('test_pointer_requery_and_last_class_precedence')
	fixture_reset()
	run_pointer_case()
	assert_balanced()
}

fn fixture_intern_atom(r &Request) Reply {
	name := r.texts[0].clone()
	id := if name.starts_with('_NET_WM_CM_S') {
		u64(1)
	} else if name == '_NET_WM_CM_OWNER' {
		u64(2)
	} else {
		u64(3)
	}
	return Reply{ ids: [if int(id) == fixture.atom_zero { u64(0) } else { id }] }
}

fn run_refresh_case() {
	c := fixture_client(false)
	fixture.weak = [downgrade_client(&c)]
	fixture.reenter = true
	handle_event(&c, Event{ kind: .map, window: 22 })
	assert fixture.callbacks.len == 1
	callback_ids := fixture.callbacks.keys()
	callback := fixture.callbacks[callback_ids[0]].clone()
	assert callback.kind == .refresh && callback.rate_us == 16666
	result := callback_dispatch(&callback, &PortalEvent{}, fixture.now - 40_000_000) or { panic(err.msg()) }
	assert result.repeat && result.next_ns >= fixture.now
	assert result.next_ns == fixture.now + 9_998_000
	assert fixture.frames.len == 1 && !fixture.frames[0].present
	handle_event(&c, Event{ kind: .visibility, window: 22, visibility: .fully_obscured })
	assert fixture.callbacks.len == 0
	fixture.events = [Event{ kind: .expose, window: 22 }, Event{ kind: .expose, window: 22 }]
	mut core := c.core.get()
	mut native := []Native{}
	rlock core.storage {
		native = core.storage.states[0].connection.clone()
	}
	conn := native[0].clone()
	process_x11_events(&c, &conn) or { panic(err.msg()) }
	assert fixture.frames.len == 2 && fixture.frames[1].present
	handle_event(&c, Event{ kind: .visibility, window: 22, visibility: .unobscured })
	assert fixture.callbacks.len == 1
	weak := downgrade_client(&c)
	drop_window(&weak, 22)
	assert fixture.callbacks.len == 0
	fixture.weak.clear()
	fixture.reenter = false
}

fn test_refresh_visibility_and_expose_rules() {
	println('test_refresh_visibility_and_expose_rules')
	fixture_reset()
	run_refresh_case()
	assert_balanced()
}

fn run_ime_policy_case() {
	c := fixture_client(true)
	weak := downgrade_client(&c)
	mut core := c.core.get()
	fixture.fail_enabled = true
	fixture.fail_op = .xim_create_ic
	before := fixture.levels.len
	enable_ime(&c)
	assert fixture.levels.len == before
	fixture.fail_op = .xim_reset_ic
	reset_ime(&c)
	assert fixture.levels.len == before
	fixture.fail_op = .xim_set_ic
	assert xim_handle_preedit(&c, 11, 'marked')
	assert fixture.levels.len == before
	lock core.storage {
		core.storage.states[0].composing = false
	}
	update_ime_position(&weak, Bounds{})
	assert fixture.levels.len == before + 1 && fixture.levels[before] == .error
	fixture.fail_enabled = false
	update_ime_position(&weak, Bounds{ origin: Point{ x: 20000, y: -1 }, width: 20000, height: 0 })
	assert fixture.last_spot == [i64(14464), 0]
	lock core.storage {
		core.storage.states[0].xim_handler.clear()
	}
	previous := fixture.levels.len
	update_ime_position(&weak, Bounds{})
	assert fixture.levels.len == previous + 1
	rlock core.storage {
		assert core.storage.states[0].xim_client.len == 1
	}
	fixture.fail_enabled = true
	fixture.fail_op = .clipboard_set
	write_to_primary(&c, ClipboardItem{})
	assert fixture.levels.last() == .debug
}

fn test_silent_ime_errors_and_debug_clipboard_errors() {
	println('test_silent_ime_errors_and_debug_clipboard_errors')
	fixture_reset()
	run_ime_policy_case()
	assert_balanced()
}

fn run_drag_case() {
	c := fixture_client(false)
	atoms := Atoms{}
	handle_event(&c, Event{
		kind:         .client_message
		window:       11
		message_type: atoms.xdnd_enter
		data:         [
			u32(42),
			0,
			atoms.text_uri_list,
			u32(0),
			u32(0),
		]!
	})
	handle_event(&c, Event{
		kind:         .client_message
		window:       11
		message_type: atoms.xdnd_position
		data:         [
			u32(42),
			0,
			0,
			100,
			9,
		]!
	})
	fixture.property = 'file:///first\r\ninvalid\nfile:///second'.bytes()
	handle_event(&c, Event{ kind: .selection, window: 11 })
	assert fixture.inputs[0].kind == .file_pending && fixture.inputs[0].position == Point{ x: 20, y: 40 }
	assert fixture.inputs[1].kind == .file_entered && fixture.inputs[1].paths == [
		'/first',
		'/second',
	]
	handle_event(&c, Event{ kind: .client_message, window: 11, message_type: atoms.xdnd_drop })
	assert fixture.inputs[2].kind == .file_submit
	mut core := c.core.get()
	rlock core.storage {
		assert core.storage.states[0].xdnd == Xdnd{}
	}
}

fn test_drag_selection_and_rust_line_boundaries() {
	println('test_drag_selection_and_rust_line_boundaries')
	fixture_reset()
	assert cursor_style_debug(.ibeam) == 'IBeam' && cursor_style_debug(.resize_up_right_down_left) == 'ResizeUpRightDownLeft'
	lines := rust_lines('a\rb\r\nc\n\n')
	assert lines.values == ['a\rb', 'c', '']
	empty := rust_lines('')
	assert empty.values.len == 0
	terminal_cr := rust_lines('x\r')
	assert terminal_cr.values == ['x\r']
	assert pressed_button(u32(1) << 8) == none && pressed_button(u32(1) << 9) == none
	assert pressed_button(14) or { MouseButton.back } == .left
	run_drag_case()
	assert_balanced()
}

fn run_opaque_case() {
	c := fixture_client(false)
	payload := fixture_native(.service)
	window := open_window(&c, 888, WindowParams{ title: 'full native params', opaque: [clone_native(&payload)] }) or { panic(err.msg()) }
	assert fixture.seen_params_payload == 1 && fixture.seen_atoms == Atoms{}
	write_to_clipboard(&c, ClipboardItem{ opaque: [clone_native(&payload)], metadata: 'image-and-paths' })
	fixture.clip_owner = true
	copied := read_from_clipboard(&c)
	assert copied.values[0].opaque.len == 1 && copied.values[0].opaque[0].id == payload.id
	assert window.kind == .window
}

fn test_full_sibling_payloads_survive_round_trip() {
	println('test_full_sibling_payloads_survive_round_trip')
	fixture_reset()
	run_opaque_case()
	assert_balanced()
}

fn escape_callback() Callback {
	c := fixture_client(false)
	mut core := c.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		return Callback{ keepers: core.host.keepers.clone(), kind: .refresh, client: downgrade_client(&c), connection: clone_native(&s.connection[0]), loop_handle: clone_native(&s.loop_handle[0]), rate_us: 100 }
	}
}

fn run_dead_callback() {
	callback := escape_callback()
	result := callback_dispatch(&callback, &PortalEvent{}, 0) or { panic(err.msg()) }
	assert !result.repeat
}

fn test_dead_callback_weak_upgrade_and_retained_context() {
	println('test_dead_callback_weak_upgrade_and_retained_context')
	fixture_reset()
	run_dead_callback()
	assert_balanced()
}

fn fixture_collection_order(r &Request) Reply {
	mut ids := []u64{}
	for index, id in r.ids {
		if r.texts[0].contains('operations=') && r.ints[index] == 2 {
			ids = ids.filter(it != id)
		} else if id !in ids {
			ids << id
		}
	}
	return Reply{ ids: ids }
}

fn fixture_debug_string(r &Request) Reply { return Reply{ texts: ['"' + r.texts[0] + '"'] } }
