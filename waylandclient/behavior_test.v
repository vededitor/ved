// SPDX-License-Identifier: Apache-2.0
module waylandclient

import math

struct Record implements Owned {
	op           NativeOp
	ids          []u64
	ints         []i64
	texts        []string
	input        Input
	ime          ImeInput
	bool_value   bool
	native_kind  NativeKind
	parent_ids   []u64
	target_ids   []u64
	seat_ids     []u64
	hint_ids     []u64
	popup_serial ?u32
}

struct Fixture implements Owned {
mut:
	next                 u64 = 1
	now                  u64 = 1_000_000_000
	live                 map[u64]NativeKind
	released             map[u64]int
	leases               []WeakNative
	records              []Record
	timers               []Timer
	drags                []DragRead
	registrations        map[u64]WeakClient
	windows              map[u64]WindowSnapshot
	surfaces             map[u64]Native
	dead                 map[u64]bool
	callbacks            map[int]Native
	callback_replacement bool
	callback_reentry     []WeakClient
	callback_saw_outputs bool
	callback_calls       int
	layout               string = 'us'
	old_group            u32
	key                  KeyInfo = KeyInfo{ key: 'a', key_char: ['a'] }
	compose_status       ComposeStatus
	compose_text         []string
	compose_key          []string
	modifiers            Modifiers
	capslock             bool
	read_pending         bool
	read_fail            bool
	read_bytes           []u8
	identifier_pending   bool
	env                  map[string]string
	env_invalid          bool
	flags                i64
	fail_op              ?NativeOp
	globals              []GlobalAdvert
	uri_from             map[string]string
	uri_to               map[string]string
	text_scale           f32 = 1
	gpu_enabled          bool
	gpu_bytes            []u8
	next_toplevel        bool = true
}

__global fixture = Fixture{}

fn fresh(kind NativeKind) Native { return fresh_version(kind, 1) }

fn fresh_version(kind NativeKind, version u32) Native {
	id := fixture.next
	fixture.next++
	fixture.live[id] = kind
	value := new_native(id, kind, version, released)
	fixture.leases << downgrade_native(&value)
	return value
}

fn released(kind NativeKind, id u64) {
	assert id in fixture.live, 'duplicate native release ${kind}:${id}'
	assert fixture.live[id] == kind
	fixture.live.delete(id)
	fixture.released[id] = fixture.released[id] + 1
	if kind == .window {
		fixture.surfaces.delete(id)
		fixture.windows.delete(id)
	}
	if kind == .common { fixture.callbacks.clear() }
}

fn retain(id u64) Native {
	handles := upgrade_native(&fixture.leases[int(id - 1)])
	assert handles.values.len == 1, 'native ${id} was prematurely released'
	return clone_native(&handles.values[0])
}

fn release_counts() {
	fixture.timers.clear()
	fixture.drags.clear()
	fixture.callback_reentry.clear()
	assert fixture.registrations.len == 0, 'registered source survived connection drop'
	assert fixture.callbacks.len == 0, 'callback outlived common owner'
	assert fixture.live.len == 0, 'native owners leaked: ${fixture.live}'
	for id in u64(1) .. fixture.next {
		assert fixture.released[id] == 1, 'missing native release ${id}'
	}
	mut callback_count := 0
	for lease in fixture.leases { if lease.kind == .callback { callback_count++ } }
	println('native acquisitions=${fixture.next - 1} final_releases=${fixture.released.len}; callback_acquisitions=${callback_count} callback_final_releases=${callback_count} registrations_remaining=0')
	fixture.leases.clear()
}

fn reset_fixture() {
	assert fixture.live.len == 0
	fixture.leases.clear()
	fixture.live.clear()
	fixture.released.clear()
	fixture.records.clear()
	fixture.timers.clear()
	fixture.drags.clear()
	fixture.registrations.clear()
	fixture.windows.clear()
	fixture.surfaces.clear()
	fixture.dead.clear()
	fixture.callbacks.clear()
	fixture.callback_reentry.clear()
	fixture.compose_text.clear()
	fixture.compose_key.clear()
	fixture.read_bytes.clear()
	fixture.env.clear()
	fixture.globals.clear()
	fixture.uri_from.clear()
	fixture.uri_to.clear()
	fixture.gpu_bytes.clear()
	fixture.next = 1
	fixture.now = 1_000_000_000
	fixture.callback_replacement = false
	fixture.callback_saw_outputs = false
	fixture.callback_calls = 0
	fixture.layout = 'us'
	fixture.old_group = 0
	fixture.key = KeyInfo{ key: 'a', key_char: ['a'] }
	fixture.compose_status = .nothing
	fixture.modifiers = Modifiers{}
	fixture.capslock = false
	fixture.read_pending = false
	fixture.read_fail = false
	fixture.identifier_pending = false
	fixture.env_invalid = false
	fixture.flags = 0
	fixture.fail_op = none
	fixture.text_scale = 1
	fixture.gpu_enabled = false
	fixture.next_toplevel = true
	fixture.globals = [
		GlobalAdvert{ name: 1, interface_name: 'wl_seat', version: 12 },
		GlobalAdvert{ name: 2, interface_name: 'wl_output', version: 4 },
		GlobalAdvert{ name: 3, interface_name: 'wl_compositor', version: 6 },
		GlobalAdvert{ name: 4, interface_name: 'wl_shm', version: 1 },
		GlobalAdvert{ name: 5, interface_name: 'xdg_wm_base', version: 6 },
	]
}

fn no_log(_ string) {}

fn clock_now() u64 { return fixture.now }

fn within_distance(a Point, b Point) bool {
	x := a.x - b.x
	y := a.y - b.y
	return x >= -5 && x <= 5 && y >= -5 && y <= 5
}

fn mock_host() Host {
	return Host{ call: mock_call, schedule: mock_schedule, detach_drag: mock_detach, log: no_log, now_ns: clock_now, within_click_distance: within_distance }
}

fn mock_schedule(timer Timer) !Native {
	fixture.timers << timer
	return fresh(.registration)
}

fn mock_detach(task DragRead) ! { fixture.drags << task }

fn fresh_window(handle u64) Native {
	value := fresh(.window)
	fixture.surfaces[value.id] = fresh(.surface)
	fixture.windows[value.id] = WindowSnapshot{ handle: handle, scale: 2, toplevel: fixture.next_toplevel, ime_area: Bounds{ origin: Point{ x: 10.25, y: 20.25 }, width: 1, height: 18.75 } }
	return value
}

fn op_count(op NativeOp) int {
	mut n := 0
	for record in fixture.records { if record.op == op { n++ } }
	return n
}

fn last_input() Input {
	for i := fixture.records.len - 1; i >= 0; i-- {
		if fixture.records[i].op == .window_input { return fixture.records[i].input.clone() }
	}
	panic('no input was emitted')
}

fn last_record(op NativeOp) Record {
	for i := fixture.records.len - 1; i >= 0; i-- {
		r := &fixture.records[i]
		if r.op == op {
			return Record{ op: r.op, ids: r.ids.clone(), ints: r.ints.clone(), texts: r.texts.clone(), input: r.input.clone(), ime: r.ime.clone(), bool_value: r.bool_value, native_kind: r.native_kind, parent_ids: r.parent_ids.clone(), target_ids: r.target_ids.clone(), seat_ids: r.seat_ids.clone(), hint_ids: r.hint_ids.clone(), popup_serial: r.popup_serial }
		}
	}
	panic('missing ${op}')
}

fn mock_call(request &Request) !Reply {
	mut ids := []u64{}
	for handle in request.handles { ids << handle.id }
	ids << request.ids.clone()
	fixture.records << Record{ op: request.op, ids: ids, ints: request.ints.clone(), texts: request.texts.clone(), input: request.input.clone(), ime: request.ime.clone(), bool_value: request.bool_value, native_kind: request.native_kind, parent_ids: native_ids(&request.window_parent), target_ids: native_ids(&request.target_output), seat_ids: native_ids(&request.popup_seat), hint_ids: native_ids(&request.gpu_hint), popup_serial: request.popup_serial }
	if fail := fixture.fail_op {
		if fail == request.op { return error('injected ${request.op} failure') }
	}
	match request.op {
		.connect_socket, .inherit_socket { return Reply{ handles: [fresh(.connection)] } }
		.connection_from_socket { return Reply{ handles: [fresh(.connection)] } }
		.registry_init {
			return Reply{ handles: [fresh(.queue), fresh(.registry)], globals: fixture.globals.clone() }
		}
		.bind_global {
			return Reply{ handles: [fresh_version(request.native_kind, u32(request.ids[1]))] }
		}
		.frame_ping { return Reply{ handles: [fresh(.frame_ping)] } }
		.cursor_new { return Reply{ handles: [fresh(.cursor)] } }
		.clipboard_new { return Reply{ handles: [fresh(.clipboard)] } }
		.foreground_executor, .background_executor { return Reply{ handles: [fresh(.executor)] } }
		.gpu_context_new { return Reply{ handles: [fresh(.gpu_context)] } }
		.gpu_connect {
			if !fixture.gpu_enabled { return error('no optional GPU probing backend in fixture') }
			return Reply{ handles: [fresh(.connection)] }
		}
		.gpu_registry { return Reply{ handles: [fresh(.registry)] } }
		.gpu_bind { return Reply{ handles: [fresh(.dmabuf)] } }
		.gpu_feedback { return Reply{ handles: [fresh(.feedback)] } }
		.gpu_roundtrip { return Reply{ bytes: fixture.gpu_bytes.clone() } }
		.gpu_hint { return Reply{ handles: [fresh(.gpu_hint)] } }
		.register_frame, .register_portal, .register_connection {
			value := fresh(.registration)
			if request.clients.len > 0 {
				fixture.registrations[value.id] = clone_weak_client(&request.clients[0])
			}
			return Reply{ handles: [value] }
		}
		.unregister_source { fixture.registrations.delete(request.handles[0].id) }
		.environment_get { return mock_environment_get(request) }
		.environment_remove { fixture.env.delete(request.texts[0]) }
		.fd_get_flags { return Reply{ ints: [fixture.flags] } }
		.window_new { return mock_window_new(request) }
		.window_surface {
			return Reply{ handles: [fixture.surfaces[request.handles[0].id].clone()] }
		}
		.window_snapshot { return Reply{ window: fixture.windows[request.handles[0].id].clone() } }
		.native_alive { return Reply{ bool_value: request.handles[0].id !in fixture.dead } }
		.common_take_callback {
			key := int(request.callback_kind)
			if key !in fixture.callbacks { return Reply{} }
			callback := fixture.callbacks[key].clone()
			fixture.callbacks.delete(key)
			return Reply{ handles: [callback] }
		}
		.common_callback {
			fixture.callback_calls++
			if fixture.callback_reentry.len > 0 {
				outputs := sole_output(&fixture.callback_reentry[0])
				fixture.callback_saw_outputs = outputs.values.len == 1
			}
			if fixture.callback_replacement {
				fixture.callbacks[int(request.callback_kind)] = fresh(.callback)
			}
		}
		.common_has_callback {
			return Reply{ bool_value: int(request.callback_kind) in fixture.callbacks }
		}
		.common_restore_callback {
			fixture.callbacks[int(request.callback_kind)] = clone_native(&request.handles[request.handles.len - 1])
		}
		.common_text_scale { return Reply{ float_value: fixture.text_scale } }
		.common_set_text_scale { fixture.text_scale = request.float_value }
		.parse_button_layout { return Reply{ texts: request.texts.clone() } }
		.get_data_device { return Reply{ handles: [fresh(.data_device)] } }
		.get_primary_device { return Reply{ handles: [fresh(.primary_device)] } }
		.get_keyboard { return Reply{ handles: [fresh(.keyboard)] } }
		.get_pointer { return Reply{ handles: [fresh(.pointer)] } }
		.get_text_input { return Reply{ handles: [fresh(.text_input)] } }
		.get_cursor_shape { return Reply{ handles: [fresh(.cursor_shape_device)] } }
		.get_pinch { return Reply{ handles: [fresh(.pinch)] } }
		.create_token { return Reply{ handles: [fresh(.token)] } }
		.create_data_source { return Reply{ handles: [fresh(.data_source)] } }
		.create_primary_source { return Reply{ handles: [fresh(.primary_source)] } }
		.clipboard_self_mime { return Reply{ texts: ['pid/7'] } }
		.clipboard_read, .clipboard_read_primary { return Reply{} }
		.keymap_context { return Reply{ handles: [fresh(.context)] } }
		.keymap_from_fd { return Reply{ handles: [fresh(.keymap)] } }
		.keymap_state { return Reply{ handles: [fresh(.keymap)] } }
		.compose_state { return Reply{ handles: [fresh(.compose)] } }
		.keymap_layout { return Reply{ texts: [fixture.layout.clone()] } }
		.keymap_modifiers {
			return Reply{ old_group: fixture.old_group, modifiers: fixture.modifiers, capslock: fixture.capslock }
		}
		.keymap_key { return Reply{ key: fixture.key.clone() } }
		.compose_info {
			return Reply{ compose: ComposeInfo{ status: fixture.compose_status, text: fixture.compose_text.clone(), keysym_name: fixture.compose_key.clone() } }
		}
		.path_to_uri {
			if request.texts[0] in fixture.uri_from {
				return Reply{ texts: [fixture.uri_from[request.texts[0]].clone()] }
			}
			return Reply{}
		}
		.uri_to_path {
			if request.texts[0] in fixture.uri_to {
				return Reply{ texts: [fixture.uri_to[request.texts[0]].clone()] }
			}
			return Reply{}
		}
		.pipe_new { return Reply{ handles: [fresh(.pipe_read), fresh(.pipe_write)] } }
		.begin_read { return Reply{ handles: [fresh(.read_task)] } }
		.poll_read {
			if fixture.read_fail { return error('read failed') }
			return Reply{ pending: fixture.read_pending, bytes: fixture.read_bytes.clone() }
		}
		.begin_identifier { return Reply{ handles: [fresh(.identifier_task)], pending: true } }
		.poll_identifier {
			return Reply{
				pending: fixture.identifier_pending
				texts:   if fixture.identifier_pending {
					[]string{}
				} else {
					['wayland:exported']
				}
			}
		}
		.window_input {
			if fixture.callback_reentry.len > 0 {
				outputs := sole_output(&fixture.callback_reentry[0])
				fixture.callback_saw_outputs = outputs.values.len == 1
			}
		}
		.toplevel_event, .layer_surface_event, .popup_event {
			return Reply{ bool_value: request.payload.kind == 'close' }
		}
		else {}
	}
	return Reply{}
}

fn basic_state() State {
	mut state := State{ common: [fresh(.common)], clipboard: [fresh(.clipboard)], keymap: [fresh(.keymap)] }
	for kind in [NativeKind.seat, .pointer, .keyboard, .cursor, .text_input] {
		state.resources[int(kind)] = fresh(kind)
	}
	for kind in [NativeKind.compositor, .shm, .wm_base, .data_device_manager, .primary_manager] {
		state.globals.handles[int(kind)] = fresh(kind)
	}
	state.resources[int(NativeKind.data_device)] = fresh(.data_device)
	state.resources[int(NativeKind.primary_device)] = fresh(.primary_device)
	return state
}

fn add_window(mut state State, handle u64) u64 {
	window := fresh_window(handle)
	surface := fixture.surfaces[window.id].clone()
	state.windows[surface.id] = clone_native(&window)
	state.mouse_focus = [clone_native(&window)]
	state.keyboard_focus = [clone_native(&window)]
	state.mouse_location = Point{ x: 5, y: 6 }
	return surface.id
}

fn attach_fixture() !Connection {
	return attach(AttachOptions{ handle: fresh(.loop_handle), common: fresh(.common), environment: GraphicalEnvironment{ wayland_display: ['wayland-1'], xdg_runtime_dir: ['/run/u'] }, activation_token: ['one-shot'], host: mock_host() })
}

fn test_versions_socket_paths_and_environment_consumption() ! {
	println('test_versions_socket_paths_and_environment_consumption')
	reset_fixture()
	exercise_environment()!
	release_counts()
}

fn exercise_environment() ! {
	assert wl_seat_version(4) == none
	assert wl_seat_version(5)! == 5
	assert wl_seat_version(12)! == 9
	assert wl_output_version(1) == none
	assert wl_output_version(8)! == 4
	assert wayland_socket_path(&GraphicalEnvironment{}) == none
	assert wayland_socket_path(&GraphicalEnvironment{ wayland_display: ['/tmp/wayland'] })! == '/tmp/wayland'
	assert wayland_socket_path(&GraphicalEnvironment{ wayland_display: ['wayland-1'], xdg_runtime_dir: ['/run/u/'] })! == '/run/u/wayland-1'
	host := mock_host()
	fixture.env['XDG_ACTIVATION_TOKEN'] = 'launch'
	tokens := take_startup_activation_token_from_environment(&host)!
	assert tokens == ['launch']
	assert 'XDG_ACTIVATION_TOKEN' !in fixture.env
	fixture.env['WAYLAND_SOCKET'] = ' 4'
	assert take_wayland_socket_from_environment(&host)!.values.len == 0
	fixture.env['WAYLAND_SOCKET'] = '-1'
	assert take_wayland_socket_from_environment(&host)!.values.len == 0
	fixture.env['WAYLAND_SOCKET'] = '+4'
	fixture.flags = 8
	socket := take_wayland_socket_from_environment(&host)!
	assert socket.values.len == 1
	assert last_record(.fd_set_flags).ints == [i64(4), 9]
	fixture.env['WAYLAND_SOCKET'] = '7'
	fixture.flags = -1
	assert take_wayland_socket_from_environment(&host)!.values.len == 0
}

fn test_attachment_required_versions_optional_globals_and_rollback() ! {
	println('test_attachment_required_versions_optional_globals_and_rollback')
	reset_fixture()
	exercise_attach()!
	release_counts()
	reset_fixture()
	exercise_failed_attach()!
	release_counts()
}

fn exercise_attach() ! {
	connection := attach_fixture()!
	assert fixture.registrations.len == 3
	assert !has_windows(&connection.client)
	env := graphical_environment(&connection.client)
	assert env.activation_token.len == 0
	assert keyboard_layout(&connection.client) == 'unknown'
	assert compositor_name(&connection.client) == 'Wayland'
	assert primary_display(&connection.client).values.len == 0
	assert window_stack(&connection.client) == none
	assert is_screen_capture_supported(&connection.client)
	assert screen_capture_sources(&connection.client) == none
	window := open_window(&connection.client, 55, WindowParams{})!
	host := mock_host()
	assert window_snapshot(&host, &window)!.handle == 55
	assert has_windows(&connection.client)
}

fn exercise_failed_attach() ! {
	fixture.fail_op = NativeOp.register_connection
	assert attach_fixture() == none
	assert op_count(.unregister_source) == 2
	assert fixture.registrations.len == 0
}

fn test_output_partial_updates_notifications_and_callback_reentry() ! {
	println('test_output_partial_updates_notifications_and_callback_reentry')
	reset_fixture()
	exercise_outputs()!
	release_counts()
}

fn exercise_outputs() ! {
	mut state := basic_state()
	surface := add_window(mut state, 1)
	output := fresh_version(.output, 4)
	state.wl_outputs[output.id] = clone_native(&output)
	state.in_progress_outputs[output.id] = InProgressOutput{}
	state.output_globals[17] = output.id
	client := new_client(state, mock_host())
	weak := downgrade_client(&client)
	fixture.callback_reentry << clone_weak_client(&weak)
	callback := fresh(.callback)
	fixture.callbacks[int(CallbackKind.displays_changed)] = clone_native(&callback)
	output_event(&client, &output, &OutputEvent{ kind: .geometry, x: 10, y: 20, subpixel: 2 })!
	output_event(&client, &output, &OutputEvent{ kind: .mode, flags_known: true, current: false, width: 9, height: 9, refresh: 60000 })!
	output_event(&client, &output, &OutputEvent{ kind: .done })!
	assert displays(&client).values.len == 0
	output_event(&client, &output, &OutputEvent{ kind: .mode, flags_known: true, current: true, width: 1920, height: 1080, refresh: 60000 })!
	output_event(&client, &output, &OutputEvent{ kind: .scale, factor: 2 })!
	output_event(&client, &output, &OutputEvent{ kind: .name, text: 'screen' })!
	output_event(&client, &output, &OutputEvent{ kind: .done })!
	display := displays(&client)
	assert display.values[0].bounds.width == 960
	assert display.values[0].name == ['screen']
	assert fixture.callback_saw_outputs
	output_event(&client, &output, &OutputEvent{ kind: .scale, factor: 1 })!
	output_event(&client, &output, &OutputEvent{ kind: .done })!
	assert displays(&client).values[0].bounds.width == 1920
	assert op_count(.output_changed) == 2
	callback_event(&client, surface, true)!
	assert last_record(.frame_fired).ids.last() == fixture.now
	registry_event(&client, &RegistryEvent{ kind: .remove, name: 17 })!
	assert displays(&client).values.len == 0
	assert op_count(.release) == 1
}

fn test_display_callback_preserves_replacement_but_layout_restores_original() ! {
	println('test_display_callback_preserves_replacement_but_layout_restores_original')
	reset_fixture()
	exercise_callbacks()!
	release_counts()
}

fn exercise_callbacks() ! {
	state := basic_state()
	client := new_client(state, mock_host())
	first := fresh(.callback)
	fixture.callbacks[int(CallbackKind.displays_changed)] = clone_native(&first)
	fixture.callback_replacement = true
	report_displays_changed(&client)!
	assert fixture.callbacks[int(CallbackKind.displays_changed)].id != first.id
	layout_callback := fresh(.callback)
	fixture.callbacks[int(CallbackKind.keyboard_layout_change)] = clone_native(&layout_callback)
	handle_keyboard_layout_change(&client)!
	assert fixture.callbacks[int(CallbackKind.keyboard_layout_change)].id == layout_callback.id
	scale_callback := fresh(.callback)
	fixture.callbacks[int(CallbackKind.text_scale_factor_change)] = clone_native(&scale_callback)
	weak := downgrade_client(&client)
	portal_event(&weak, &PortalEvent{ kind: .text_scale, value: 1 })!
	assert fixture.callback_calls == 2
	portal_event(&weak, &PortalEvent{ kind: .text_scale, value: 1.5 })!
	assert fixture.callbacks[int(CallbackKind.text_scale_factor_change)].id != scale_callback.id
}

fn test_ime_cursor_cache_done_and_single_byte_commit() ! {
	println('test_ime_cursor_cache_done_and_single_byte_commit')
	reset_fixture()
	exercise_ime()!
	release_counts()
}

fn exercise_ime() ! {
	mut state := basic_state()
	add_window(mut state, 3)
	client := new_client(state, mock_host())
	text := fresh(.text_input)
	enable_ime(&client)!
	assert (ime_enabled(&client) or { false }) == true
	assert op_count(.set_cursor_rectangle) == 1
	update_ime_position(&client, Bounds{ origin: Point{ x: 10.75, y: 20.75 }, width: 1, height: 18.75 })!
	assert op_count(.set_cursor_rectangle) == 1
	text_input_event(&client, &text, &TextEvent{ kind: .commit_string, text: ['a'] })!
	assert last_input().kind == .key_down
	assert last_input().keystroke.key_char == ['a']
	text_input_event(&client, &text, &TextEvent{ kind: .commit_string, text: ['か'] })!
	assert last_record(.window_ime).ime.kind == .insert_text
	text_input_event(&client, &text, &TextEvent{ kind: .preedit_string, text: ['mark'] })!
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 1 })!
	assert last_record(.window_ime).ime.kind == .set_marked_text
	commits := op_count(.commit_ime)
	text_input_event(&client, &text, &TextEvent{ kind: .preedit_string, text: ['mark'] })!
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 1 })!
	assert op_count(.commit_ime) == commits
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 2 })!
	assert last_record(.window_ime).ime.kind == .delete_text
	disable_ime(&client)!
	assert (ime_enabled(&client) or { true }) == false
}

fn test_keyboard_repeat_capture_cancellation_and_compose_sequences() ! {
	println('test_keyboard_repeat_capture_cancellation_and_compose_sequences')
	reset_fixture()
	exercise_keyboard()!
	release_counts()
}

fn exercise_keyboard() ! {
	mut state := basic_state()
	surface := add_window(mut state, 4)
	state.compose = [fresh(.compose)]
	client := new_client(state, mock_host())
	keyboard_event(&client, &KeyboardEvent{ kind: .enter, surface: surface })!
	keyboard_event(&client, &KeyboardEvent{ kind: .repeat_info, rate: 10, delay: 50 })!
	fixture.compose_status = .composing
	fixture.key = KeyInfo{ key: 'dead', dead_key: ['´'], keysym: 17 }
	keyboard_event(&client, &KeyboardEvent{ kind: .key, state_known: true, pressed: true, key: 9, serial: 0 })!
	assert last_record(.window_ime).ime.text == '´'
	assert last_input().keystroke.key_char.len == 0
	assert fixture.timers.len == 1
	assert fixture.timers[0].delay_ns == 50_000_000
	keyboard_event(&client, &KeyboardEvent{ kind: .repeat_info, rate: 99, delay: 2 })!
	timer_result := fire_timer(&fixture.timers[0], 500)!
	assert timer_result.repeat && timer_result.next_ns == 100_000_500
	assert last_input().held
	fixture.compose_status = .cancelled
	fixture.key = KeyInfo{ key: 'a', key_char: ['a'], dead_key: ['`'], keysym: 18 }
	keyboard_event(&client, &KeyboardEvent{ kind: .key, state_known: true, pressed: true, key: 10, serial: 7 })!
	assert op_count(.compose_feed) == 3
	assert !fire_timer(&fixture.timers[0], 600)!.repeat
	keyboard_event(&client, &KeyboardEvent{ kind: .key, state_known: true, pressed: false, key: 10, serial: 99 })!
	assert last_input().kind == .key_up
	assert !fire_timer(&fixture.timers[1], 700)!.repeat
	assert get_serial(&client, .key_press) == 7
	keyboard_event(&client, &KeyboardEvent{ kind: .key, state_known: true, pressed: true, key: 10, serial: 8 })!
	keyboard_event(&client, &KeyboardEvent{ kind: .leave, surface: surface })!
	assert !fire_timer(&fixture.timers[2], 900)!.repeat
	assert last_record(.set_focused).bool_value == false
}

fn test_pointer_press_serial_hover_cursor_and_scroll_precedence() ! {
	println('test_pointer_press_serial_hover_cursor_and_scroll_precedence')
	reset_fixture()
	exercise_pointer()!
	release_counts()
}

fn exercise_pointer() ! {
	mut state := basic_state()
	surface := add_window(mut state, 5)
	pointer := fresh(.pointer)
	client := new_client(state, mock_host())
	pointer_event(&client, &pointer, PointerEvent{ kind: .enter, surface: surface, serial: 11, x: 10, y: 20 })!
	assert last_input().kind == .mouse_move
	assert op_count(.set_hovered) == 1
	set_cursor_style(&client, .ibeam)!
	hide_cursor_until_mouse_moves(&client)!
	assert !is_cursor_visible(&client)
	pointer_event(&client, &pointer, PointerEvent{ kind: .motion, x: 12, y: 20 })!
	assert is_cursor_visible(&client)
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0x110, pressed: true, serial: 0 })!
	assert last_input().click_count == 1
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0x110, pressed: false, serial: 999 })!
	assert get_serial(&client, .mouse_press) == 0
	fixture.now += 100_000_000
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0x110, pressed: true, serial: 3 })!
	assert last_input().click_count == 2
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_source, source: .finger })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis, axis: .vertical, value: 2 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_value120, axis: .vertical, value120: 60 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .frame })!
	assert last_input().kind == .scroll_pixels && last_input().delta.y == -6
	n := op_count(.window_input)
	pointer_event(&client, &pointer, PointerEvent{ kind: .frame })!
	assert op_count(.window_input) == n
	pinch_event(&client, PinchEvent{ kind: .begin })!
	pinch_event(&client, PinchEvent{ kind: .update, scale: 1.25 })!
	assert last_input().zoom_delta == 0.25
	pinch_event(&client, PinchEvent{ kind: .update, scale: 1.5 })!
	assert last_input().zoom_delta == 0.25
	pinch_event(&client, PinchEvent{ kind: .end })!
	assert last_input().phase == .ended
	pointer_event(&client, &pointer, PointerEvent{ kind: .leave })!
	assert last_input().kind == .mouse_exit
}

fn test_activation_surface_liveness_selection_zero_and_primary_mime_order() ! {
	println('test_activation_surface_liveness_selection_zero_and_primary_mime_order')
	reset_fixture()
	exercise_activation()!
	release_counts()
}

fn exercise_activation() ! {
	mut state := basic_state()
	surface := add_window(mut state, 6)
	state.globals.handles[int(NativeKind.activation)] = fresh(.activation)
	client := new_client(state, mock_host())
	pointer := fresh(.pointer)
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, pressed: true, button: 0x110, serial: 0 })!
	contexts := activation_context(&client)!
	assert contexts.values.len == 1 && contexts.values[0].serial == 0
	assert contexts.values[0].surfaces[0].id == surface
	write_to_primary(&client, fresh(.other))!
	assert op_count(.offer) == 4
	mut mimes := []string{}
	for record in fixture.records { if record.op == .offer { mimes << record.texts[0].clone() } }
	assert mimes == ['text/plain;charset=utf-8', 'UTF8_STRING', 'text/plain', 'pid/7']
	assert last_record(.set_selection).ids.last() == 0
	uri := 'https://example.test'
	open_uri(&client, &uri)!
	assert op_count(.create_token) == 1
	fixture.dead[surface] = true
	assert activation_context(&client)!.values.len == 0
	open_uri(&client, &uri)!
	assert op_count(.open_uri) == 1
}

fn test_drag_generation_stale_completion_and_native_lifetime() ! {
	println('test_drag_generation_stale_completion_and_native_lifetime')
	reset_fixture()
	exercise_drag()!
	release_counts()
}

fn exercise_drag() ! {
	mut state := basic_state()
	surface := add_window(mut state, 7)
	client := new_client(state, mock_host())
	offer := fresh(.data_offer)
	fixture.uri_to['file:///tmp/a'] = '/tmp/a'
	fixture.read_pending = true
	event := DataDeviceEvent{ kind: .enter, offers: [clone_native(&offer)], surface: surface, x: 3, y: 4, serial: 8 }
	data_device_event(&client, &event)!
	assert fixture.drags.len == 1
	assert poll_drag_read(mut fixture.drags[0])! == .pending
	assert native_strong_count(&offer) >= 2
	data_device_event(&client, &DataDeviceEvent{ kind: .leave })!
	fixture.read_pending = false
	fixture.read_bytes = 'file:///tmp/a\r\n'.bytes()
	assert poll_drag_read(mut fixture.drags[0])! == .done
	assert op_count(.destroy) == 1 && op_count(.window_input) == 0
	data_device_event(&client, &event)!
	assert poll_drag_read(mut fixture.drags[1])! == .done
	assert last_input().kind == .file_entered && last_input().paths == ['/tmp/a']
	data_device_event(&client, &DataDeviceEvent{ kind: .motion, x: 9, y: 10 })!
	assert last_input().kind == .file_pending
	data_device_event(&client, &DataDeviceEvent{ kind: .drop })!
	assert last_input().kind == .file_submit && last_input().position.x == 9
	assert op_count(.finish) == 1
}

fn test_pending_drag_outlives_client_and_releases_offer_on_dead_weak() ! {
	println('test_pending_drag_outlives_client_and_releases_offer_on_dead_weak')
	reset_fixture()
	start_drag_then_drop_client()!
	finish_dead_drag()!
	release_counts()
}

fn start_drag_then_drop_client() ! {
	mut state := basic_state()
	surface := add_window(mut state, 8)
	client := new_client(state, mock_host())
	offer := fresh(.data_offer)
	fixture.uri_to['file:///tmp/a'] = '/tmp/a'
	fixture.read_pending = true
	enter := DataDeviceEvent{ kind: .enter, surface: surface, offers: [clone_native(&offer)] }
	data_device_event(&client, &enter)!
	assert fixture.drags.len == 1
}

fn finish_dead_drag() ! {
	assert try_get_client(&fixture.drags[0].client).values.len == 0
	fixture.read_pending = false
	fixture.read_bytes = 'file:///tmp/a\n'.bytes()
	assert poll_drag_read(mut fixture.drags[0])! == .done
	assert op_count(.destroy) == 1 && op_count(.window_input) == 0
}

fn test_uri_filter_crlf_and_external_drag_source_capture() ! {
	println('test_uri_filter_crlf_and_external_drag_source_capture')
	reset_fixture()
	exercise_external_drag()!
	release_counts()
}

fn exercise_external_drag() ! {
	mut state := basic_state()
	surface_id := add_window(mut state, 9)
	client := new_client(state, mock_host())
	surface := retain(surface_id)
	fixture.uri_from['/tmp/a'] = 'file:///tmp/a'
	fixture.uri_from['/tmp/nested directory'] = 'file:///tmp/nested%20directory'
	paths := ['relative', '/tmp/a', '/tmp/nested directory']
	host := mock_host()
	assert file_uri_list(&paths, &host)! == 'file:///tmp/a\r\nfile:///tmp/nested%20directory\r\n'
	assert start_external_drag(&client, &surface, &paths)!
	source := fresh(.data_source)
	send := SourceEvent{ kind: .send, fd: [fresh(.pipe_write)] }
	data_source_event(&client, &source, .drag, &send)!
	assert op_count(.clipboard_send_bytes) == 1
	data_source_event(&client, &source, .drag, &SourceEvent{ kind: .cancelled })!
	assert last_input().kind == .file_ended
	fixture.uri_to['file:///a%2520b'] = '/a%20b'
	raw_list := 'file:///a%2520b\r\nnot a URL\n'.bytes()
	parsed := parse_file_list(&raw_list, &host)!
	assert parsed == ['/a%20b']
}

fn test_clipboard_offer_eviction_and_primary_selection_uses_current_offer() ! {
	println('test_clipboard_offer_eviction_and_primary_selection_uses_current_offer')
	reset_fixture()
	exercise_offers()!
	release_counts()
}

fn exercise_offers() ! {
	state := basic_state()
	client := new_client(state, mock_host())
	first := fresh(.data_offer)
	second := fresh(.data_offer)
	third := fresh(.data_offer)
	for offer in [clone_native(&first), clone_native(&second), clone_native(&third)] {
		created := DataDeviceEvent{ kind: .data_offer, offers: [clone_native(&offer)] }
		data_device_event(&client, &created)!
	}
	assert op_count(.destroy) == 1
	data_offer_event(&client, &second, file_list_mime_type)!
	assert op_count(.accept) == 1
	selection := DataDeviceEvent{ kind: .selection, offers: [clone_native(&second)] }
	data_device_event(&client, &selection)!
	assert last_record(.clipboard_set_offer).ids.last() == second.id
	primary := fresh(.primary_offer)
	other := fresh(.primary_offer)
	primary_created := PrimaryEvent{ kind: .data_offer, offers: [clone_native(&primary)] }
	primary_device_event(&client, &primary_created)!
	primary_offer_event(&client, 'text/plain')
	primary_selection := PrimaryEvent{ kind: .selection, offers: [clone_native(&other)] }
	primary_device_event(&client, &primary_selection)!
	assert last_record(.clipboard_set_primary_offer).ids.last() == primary.id
	primary_replaced := PrimaryEvent{ kind: .data_offer, offers: [clone_native(&other)] }
	primary_device_event(&client, &primary_replaced)!
	assert op_count(.destroy) == 2
}

fn test_identifier_future_retains_surface_after_client_drop() ! {
	println('test_identifier_future_retains_surface_after_client_drop')
	reset_fixture()
	start_identifier_then_drop_client()!
	release_counts()
}

fn start_identifier_then_drop_client() ! {
	task := make_identifier()
	assert task.surface.len == 1
	mut running := task
	fixture.identifier_pending = true
	assert identifier_inner(mut running)! == .pending
	fixture.identifier_pending = false
	assert identifier_inner(mut running)! == .done
	assert running.result == ['wayland:exported']
	assert running.surface.len == 0
}

fn make_identifier() IdentifierTask {
	mut state := basic_state()
	add_window(mut state, 10)
	client := new_client(state, mock_host())
	return window_identifier(&client)
}

fn test_seat_capabilities_replacement_and_frame_retry_weak_capture() ! {
	println('test_seat_capabilities_replacement_and_frame_retry_weak_capture')
	reset_fixture()
	exercise_seat()!
	release_counts()
}

fn exercise_seat() ! {
	mut state := basic_state()
	surface := add_window(mut state, 11)
	for kind in [NativeKind.text_input_manager, .cursor_shape_manager, .gesture_manager] {
		state.globals.handles[int(kind)] = fresh(kind)
	}
	client := new_client(state, mock_host())
	seat := fresh(.seat)
	seat_event(&client, &seat, true, true, true)!
	assert op_count(.get_keyboard) == 1 && op_count(.get_pointer) == 1 && op_count(.get_pinch) == 1
	n := op_count(.release)
	seat_event(&client, &seat, true, false, false)!
	assert op_count(.release) == n
	schedule_frame_retry(&client, surface)
	assert fixture.timers[0].delay_ns == 16_667_000
	assert !fire_timer(&fixture.timers[0], 12345)!.repeat
	assert last_record(.retry_frame).ids.last() == 12345
	weak := downgrade_client(&client)
	dispatch_scheduled_frames(&weak)!
	assert op_count(.scheduled_frame) == 1
}

fn mock_window_new(request &Request) Reply {
	window := fresh_window(request.ids[0])
	surface := fixture.surfaces[window.id].clone()
	return Reply{ handles: [clone_native(&window), clone_native(&surface)], window: fixture.windows[window.id].clone() }
}

fn mock_environment_get(request &Request) Reply {
	name := request.texts[0].clone()
	if name !in fixture.env { return Reply{} }
	if fixture.env_invalid { return Reply{ bool_value: true } }
	return Reply{ bool_value: true, texts: [fixture.env[name].clone()] }
}

fn native_ids(values &[]Native) []u64 {
	mut ids := []u64{}
	for value in *values { ids << value.id }
	return ids
}

fn test_ime_uncommitted_rectangle_empty_preedit_and_unfocused_done() ! {
	println('test_ime_uncommitted_rectangle_empty_preedit_and_unfocused_done')
	reset_fixture()
	exercise_ime_edges()!
	release_counts()
}

fn exercise_ime_edges() ! {
	host := mock_host()
	text := fresh(.text_input)
	mut cache := ImeCache{}
	a := Bounds{ origin: Point{ x: -2.75, y: 5.99 }, width: 1.9, height: 8.1 }
	b := Bounds{ origin: Point{ x: 3.75, y: 9.99 }, width: 1.9, height: 8.1 }
	set_ime_cursor_rectangle_after_done(&host, &text, mut cache, a, false)!
	assert cache.value == none
	assert last_record(.set_cursor_rectangle).ints == [i64(-2), 5, 1, 8]
	assert op_count(.commit_ime) == 0
	update_ime_cursor_rectangle(&host, &text, mut cache, a)!
	assert op_count(.commit_ime) == 1
	set_ime_cursor_rectangle_after_done(&host, &text, mut cache, b, false)!
	assert (cache.value or { panic('cache absent') }) == ime_cursor_rectangle_from(a)
	update_ime_cursor_rectangle(&host, &text, mut cache, a)!
	assert op_count(.commit_ime) == 1
	update_ime_cursor_rectangle(&host, &text, mut cache, b)!
	assert op_count(.commit_ime) == 2
	mut state := basic_state()
	add_window(mut state, 20)
	client := new_client(state, mock_host())
	empty_preedit := TextEvent{ kind: .preedit_string, text: [''] }
	text_input_event(&client, &text, &empty_preedit)!
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 12 })!
	assert last_record(.window_ime).ime.kind == .set_marked_text
	assert last_record(.window_ime).ime.text == ''
	mut core := client.core.get()
	rlock core.storage {
		assert core.storage.states[0].composing
	}
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 13 })!
	assert last_record(.window_ime).ime.kind == .delete_text
	lock core.storage {
		core.storage.states[0].keyboard_focus.clear()
	}
	text_input_event(&client, &text, &empty_preedit)!
	n := op_count(.window_ime)
	text_input_event(&client, &text, &TextEvent{ kind: .done, serial: 14 })!
	assert op_count(.window_ime) == n
	assert get_serial(&client, .input_method) == 14
	rlock core.storage {
		assert core.storage.states[0].ime_pre_edit == ['']
	}
}

fn test_keyboard_composed_modifiers_zero_repeat_and_keymap_errors() ! {
	println('test_keyboard_composed_modifiers_zero_repeat_and_keymap_errors')
	reset_fixture()
	exercise_keyboard_edges()!
	release_counts()
}

fn exercise_keyboard_edges() ! {
	mut state := basic_state()
	add_window(mut state, 21)
	state.compose = [fresh(.compose)]
	client := new_client(state, mock_host())
	fixture.compose_status = .composed
	fixture.compose_text = ['é']
	fixture.compose_key = ['eacute']
	keyboard_event(&client, &KeyboardEvent{ kind: .repeat_info, rate: 0, delay: 10 })!
	keyboard_event(&client, &KeyboardEvent{ kind: .key, pressed: true, state_known: true, serial: 11, key: 20 })!
	assert last_input().keystroke.key == 'eacute'
	assert last_input().keystroke.key_char == ['é']
	assert last_record(.keymap_key).ids.last() == 28
	assert !fire_timer(&fixture.timers[0], 100)!.repeat
	fixture.modifiers = Modifiers{ shift: true, control: true }
	fixture.capslock = true
	keyboard_event(&client, &KeyboardEvent{ kind: .modifiers, group: 1 })!
	assert last_input().kind == .modifiers_changed
	assert last_input().modifiers.shift && last_input().modifiers.control
	assert last_input().capslock
	assert keyboard_layout(&client) == 'us'
	before := op_count(.keymap_context)
	keyboard_event(&client, &KeyboardEvent{ kind: .keymap, format_known: false })!
	keyboard_event(&client, &KeyboardEvent{ kind: .keymap, format_known: true, format: 9 })!
	assert op_count(.keymap_context) == before
	fixture.fail_op = .keymap_context
	keyboard_event(&client, &KeyboardEvent{ kind: .keymap, format_known: true, format: 1 })!
	fixture.fail_op = none
	assert op_count(.keymap_context) == before + 1
	assert op_count(.keymap_from_fd) == 0
}

fn test_pointer_first_mouse_shift_zero_continuous_and_blocked_cursor() ! {
	println('test_pointer_first_mouse_shift_zero_continuous_and_blocked_cursor')
	reset_fixture()
	exercise_pointer_edges()!
	release_counts()
}

fn exercise_pointer_edges() ! {
	mut state := basic_state()
	surface := add_window(mut state, 22)
	window_id := state.mouse_focus[0].id
	state.modifiers = Modifiers{ shift: true }
	client := new_client(state, mock_host())
	pointer := fresh(.pointer)
	keyboard_event(&client, &KeyboardEvent{ kind: .enter, surface: surface })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0x110, pressed: true, serial: 5 })!
	assert last_input().first_mouse
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0xffff, pressed: true, serial: 6 })!
	assert get_serial(&client, .mouse_press) == 6
	assert last_input().first_mouse
	pointer_event(&client, &pointer, PointerEvent{ kind: .button, button: 0x110, pressed: true, serial: 7 })!
	assert !last_input().first_mouse
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_source, source: .finger })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis, axis: .vertical, value: 0 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_discrete, axis: .vertical, discrete: 2 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .frame })!
	assert last_input().kind == .scroll_pixels && last_input().delta == Point{}
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_source, source: .wheel })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis, value: 12 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .axis_value120, axis: .vertical, value120: 60 })!
	pointer_event(&client, &pointer, PointerEvent{ kind: .frame })!
	assert last_input().kind == .scroll_lines
	assert last_input().delta == Point{ x: -1.5 }
	set_cursor_style(&client, .ibeam)!
	fixture.windows[window_id] = WindowSnapshot{ handle: 22, blocked: true, scale: 2, toplevel: true }
	n := op_count(.set_cursor_icon)
	set_cursor_style(&client, .crosshair)!
	assert op_count(.set_cursor_icon) == n
	pointer_event(&client, &pointer, PointerEvent{ kind: .motion, x: 6, y: 6 })!
	assert last_record(.set_cursor_icon).ints[0] == int(CursorStyle.arrow)
}

fn test_popup_parent_grab_target_startup_and_gpu_hint_failure() ! {
	println('test_popup_parent_grab_target_startup_and_gpu_hint_failure')
	reset_fixture()
	exercise_window_edges()!
	release_counts()
}

fn exercise_window_edges() ! {
	mut state := basic_state()
	surface := add_window(mut state, 23)
	parent := state.windows[surface].clone()
	output := fresh(.output)
	state.wl_outputs[output.id] = clone_native(&output)
	state.serial.values[int(SerialKind.mouse_press)] = 2
	state.serial.values[int(SerialKind.key_press)] = 9
	state.compositor_gpu = [fresh(.gpu_hint)]
	state.gpu_context = [fresh(.gpu_context)]
	state.globals.handles[int(NativeKind.activation)] = fresh(.activation)
	state.startup_token = ['startup']
	client := new_client(state, mock_host())
	fixture.next_toplevel = false
	popup := open_window(&client, 24, WindowParams{ kind: .anchored_popup, parent_handle: 23, grab: true, display_id: output.id })!
	assert popup.kind == .window
	request := last_record(.window_new)
	assert request.parent_ids == [parent.id]
	assert request.target_ids == [output.id]
	assert (request.popup_serial or { 0 }) == 9
	assert request.seat_ids.len == 1 && request.hint_ids.len == 1
	assert op_count(.activate) == 0
	fixture.next_toplevel = true
	window := open_window(&client, 25, WindowParams{})!
	assert window.kind == .window
	assert last_record(.window_new).hint_ids.len == 0
	assert op_count(.activate) == 1
	assert last_record(.activate).texts == ['startup']
	mut core := client.core.get()
	lock core.storage {
		core.storage.states[0].compositor_gpu = [fresh(.gpu_hint)]
		core.storage.states[0].serial.values[int(SerialKind.mouse_press)] = 0
		core.storage.states[0].serial.values[int(SerialKind.key_press)] = 0
	}
	fixture.fail_op = .window_new
	assert window_failure(&client, 26, WindowParams{ kind: .anchored_popup, parent_handle: 23, grab: true })
	assert last_record(.window_new).popup_serial == none
	assert last_record(.window_new).seat_ids.len == 0
	rlock core.storage {
		assert core.storage.states[0].compositor_gpu.len == 0
	}
	fixture.fail_op = none
	assert window_failure(&client, 27, WindowParams{ kind: .anchored_popup, parent_handle: 999 })
}

fn test_drag_empty_utf8_read_failure_and_wrapping_generation() ! {
	println('test_drag_empty_utf8_read_failure_and_wrapping_generation')
	reset_fixture()
	exercise_drag_edges()!
	release_counts()
}

fn exercise_drag_edges() ! {
	mut state := basic_state()
	surface := add_window(mut state, 28)
	state.drag.uri_read_generation = ~u64(0)
	client := new_client(state, mock_host())
	offer := fresh(.data_offer)
	event := DataDeviceEvent{ kind: .enter, surface: surface, offers: [clone_native(&offer)] }
	data_device_event(&client, &event)!
	assert fixture.drags[0].generation == 0
	fixture.read_bytes = 'https://example.test\ntext/plain\n'.bytes()
	assert poll_drag_read(mut fixture.drags[0])! == .done
	assert op_count(.destroy) == 1 && op_count(.window_input) == 0
	data_device_event(&client, &event)!
	fixture.read_bytes = [u8(0xff)]
	assert poll_drag_read(mut fixture.drags[1])! == .failed
	// Rust's read/UTF-8 error path logs and returns before a protocol destroy request.
	assert op_count(.destroy) == 1
	data_device_event(&client, &event)!
	fixture.read_fail = true
	assert poll_drag_read(mut fixture.drags[2])! == .failed
	assert op_count(.destroy) == 1
	assert poll_drag_read(mut fixture.drags[2])! == .failed
	assert last_record(.begin_read).ids.last() == 4000
}

fn test_registry_dynamic_binding_gpu_feedback_and_protocol_dispatch() ! {
	println('test_registry_dynamic_binding_gpu_feedback_and_protocol_dispatch')
	reset_fixture()
	exercise_registry_edges()!
	release_counts()
}

fn exercise_registry_edges() ! {
	mut state := basic_state()
	surface := add_window(mut state, 29)
	client := new_client(state, mock_host())
	new_seat := RegistryEvent{ kind: .global, interface_name: 'wl_seat', name: 41, version: 12 }
	registry_event(&client, &new_seat)!
	assert op_count(.release) == 3
	assert last_record(.bind_global).native_kind == .seat
	assert last_record(.bind_global).ids.last() == 9
	new_output := RegistryEvent{ kind: .global, interface_name: 'wl_output', name: 42, version: 2 }
	registry_event(&client, &new_output)!
	assert last_record(.bind_global).native_kind == .output
	n := op_count(.release)
	registry_event(&client, &RegistryEvent{ kind: .remove, name: 42 })!
	assert op_count(.release) == n
	frame_before := op_count(.frame_fired)
	callback_event(&client, surface, false)!
	assert op_count(.frame_fired) == frame_before
	callback_event(&client, surface, true)!
	assert last_record(.frame_fired).ids.last() == fixture.now
	event := ProtocolEvent{ kind: 'close' }
	toplevel_event(&client, surface, &event)!
	assert op_count(.close_window) == 1
	wm := fresh(.wm_base)
	ping := ProtocolEvent{ kind: 'ping', serial: 19 }
	host := mock_host()
	wm_base_event(&host, &wm, &ping)!
	assert last_record(.pong).ids.last() == 19
	assert (data_device_child_opcode(0) or { NativeKind.other }) == .data_offer
	assert data_device_child_opcode(1) == none
	assert (primary_device_child_opcode(0) or { NativeKind.other }) == .primary_offer
	dmabuf_registry_event()
	dmabuf_event()
	gesture_manager_event()
	wm_dialog_event()
	dialog_event()
	ignored_protocol_event(.shm, &event)
	fixture.gpu_enabled = true
	fixture.gpu_bytes = [u8(1), 2, 3, 4, 5, 6, 7, 8]
	hint := detect_compositor_gpu(&host)
	assert hint.values.len == 1
	assert last_record(.gpu_bind).ints == [i64(4), 4]
	$if little_endian {
		assert last_record(.gpu_hint).ids == [u64(0x0807060504030201)]
	} $else {
		assert last_record(.gpu_hint).ids == [u64(0x0102030405060708)]
	}
	fixture.gpu_bytes = [u8(1)]
	assert detect_compositor_gpu(&host).values.len == 0
	fixture.fail_op = .gpu_roundtrip
	assert detect_compositor_gpu(&host).values.len == 0
	fixture.fail_op = none
}

fn window_failure(client &Client, id u64, params WindowParams) bool {
	window := open_window(client, id, params) or { return true }
	drop_owned(window)
	return false
}

fn test_activation_token_completion_dispatch_and_always_destroy() ! {
	println('test_activation_token_completion_dispatch_and_always_destroy')
	reset_fixture()
	exercise_activation_completion()!
	release_counts()
}

fn exercise_activation_completion() ! {
	mut state := basic_state()
	surface := add_window(mut state, 30)
	state.globals.handles[int(NativeKind.activation)] = fresh(.activation)
	client := new_client(state, mock_host())
	token_uri := fresh(.token)
	token_path := fresh(.token)
	token_window := fresh(.token)
	token_other := fresh(.token)
	token_failed := fresh(.token)
	uri := PendingActivation{ kind: .uri, text: 'https://example.test' }
	path := PendingActivation{ kind: .path, text: '/tmp/a' }
	window := PendingActivation{ kind: .window, window: surface }
	activation_token_event(&client, &token_uri, true, 'uri-token', &uri)!
	assert last_record(.open_uri).texts == ['https://example.test', 'uri-token']
	activation_token_event(&client, &token_path, true, 'path-token', &path)!
	assert last_record(.reveal_path).texts == ['/tmp/a', 'path-token']
	activation_token_event(&client, &token_window, true, 'window-token', &window)!
	assert last_record(.activate).texts == ['window-token']
	activation_token_event(&client, &token_other, false, '', &uri)!
	assert op_count(.destroy) == 4
	fixture.fail_op = .open_uri
	mut failed := false
	activation_token_event(&client, &token_failed, true, 'failed-token', &uri) or { failed = true }
	fixture.fail_op = none
	assert failed && op_count(.destroy) == 5
	assert fixture.records.last().op == .destroy
}

fn test_ime_rectangle_rust_saturating_float_cast_boundaries() {
	println('test_ime_rectangle_rust_saturating_float_cast_boundaries')
	reset_fixture()
	assert rust_f32_to_i32(f32(math.nan())) == 0
	assert rust_f32_to_i32(f32(math.inf(1))) == 2147483647
	assert rust_f32_to_i32(f32(math.inf(-1))) == -2147483648
	assert rust_f32_to_i32(f32(2147483648.0)) == 2147483647
	assert rust_f32_to_i32(f32(2147483520.0)) == 2147483520
	assert rust_f32_to_i32(f32(-2147483648.0)) == -2147483648
	assert rust_f32_to_i32(f32(-2147483904.0)) == -2147483648
	assert rust_f32_to_i32(f32(-1.999)) == -1
	assert rust_f32_to_i32(f32(1.999)) == 1
	assert rust_f32_to_i32(f32(-0.0)) == 0
	actual := ime_cursor_rectangle_from(Bounds{ origin: Point{ x: f32(math.nan()), y: f32(math.inf(-1)) }, width: f32(math.inf(1)), height: -3.5 })
	assert actual == ImeCursorRectangle{ x: 0, y: -2147483648, width: 2147483647, height: -3 }
	release_counts()
}
