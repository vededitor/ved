// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn report_displays_changed(client &Client) ! {
	mut core := client.core.get()
	mut common := []Native{}
	rlock core.storage {
		common = core.storage.states[0].common.clone()
	}
	invoke_common_callback(&core.host, &common, .displays_changed, true)!
}

fn invoke_common_callback(host &Host, common &[]Native, kind CallbackKind, keep_existing bool) ! {
	request := Request{ op: .common_take_callback, handles: common.clone(), callback_kind: kind }
	reply := host.call(&request)!
	if reply.handles.len == 0 { return }
	effect(host, Request{ op: .common_callback, handles: [clone_native(&reply.handles[0])], callback_kind: kind })!
	if keep_existing {
		query := Request{ op: .common_has_callback, handles: common.clone(), callback_kind: kind }
		current := host.call(&query)!
		if current.bool_value { return }
	}
	mut handles := common.clone()
	handles << clone_native(&reply.handles[0])
	effect(host, Request{ op: .common_restore_callback, handles: handles, callback_kind: kind })!
}

pub fn sole_output(pointer &WeakClient) Outputs {
	clients := try_get_client(pointer)
	if clients.values.len == 0 { return Outputs{} }
	mut core := clients.values[0].core.get()

	if core.borrowed.load() > 0 { return Outputs{} }
	rlock core.storage {
		if core.storage.states.len == 0 || core.storage.states[0].outputs.len != 1 {
			return Outputs{}
		}
		return snapshot_outputs(&core.storage.states[0])
	}
}

pub fn dispatch_scheduled_frames(pointer &WeakClient) ! {
	clients := try_get_client(pointer)
	if clients.values.len == 0 { return }
	mut core := clients.values[0].core.get()
	mut windows := NativeList{}
	rlock core.storage {
		windows = cloned_windows(&core.storage.states[0])
	}
	for window in windows.values { window_call(&core.host, &window, .scheduled_frame)! }
}

pub fn schedule_frame_retry(client &Client, surface u64) {
	core := client.core.get()
	timer := Timer{ kind: .frame_retry, client: downgrade_client(client), surface_id: surface, delay_ns: frame_retry_interval_us * 1000 }
	registration := core.host.schedule(timer) or {
		core.host.log('Failed to schedule frame retry: ${err.msg()}')
		return
	}
	// The event loop owns the one-shot source; dropping this registration lease is not removal.
	drop_owned(registration)
}

pub fn fire_timer(timer &Timer, deadline_ns u64) !TimerResult {
	clients := try_get_client(&timer.client)
	if clients.values.len == 0 { return TimerResult{} }
	mut core := clients.values[0].core.get()
	mut windows := NativeList{}
	if timer.kind == .frame_retry {
		rlock core.storage {
			windows = get_window(&core.storage.states[0], timer.surface_id)
		}
		if windows.values.len > 0 {
			effect(&core.host, Request{ op: .retry_frame, handles: [clone_native(&windows.values[0])], ids: [deadline_ns] })!
		}
		return TimerResult{}
	}
	rlock core.storage {
		state := &core.storage.states[0]
		if timer.repeat_id != state.repeat.current_id || state.repeat.keycode == none || state.keyboard_focus.len == 0 || timer.rate == 0 {
			return TimerResult{}
		}
		windows = NativeList{ values: state.keyboard_focus.clone() }
	}
	input(&core.host, &windows.values[0], timer.input.clone())!
	return TimerResult{ repeat: true, next_ns: deadline_ns + timer.interval_ns }
}

pub fn dispatch_connection_pending(pointer &WeakClient, queue &Native) ! {
	clients := try_get_client(pointer)
	if clients.values.len == 0 { return }
	core := clients.values[0].core.get()
	effect(&core.host, Request{ op: .dispatch_pending, handles: [clone_native(queue)], clients: [clone_weak_client(pointer)] })!
}

pub fn portal_event(pointer &WeakClient, event &PortalEvent) ! {
	clients := try_get_client(pointer)
	if clients.values.len == 0 { return }
	mut core := clients.values[0].core.get()
	mut common := []Native{}
	mut windows := NativeList{}
	rlock core.storage {
		common = core.storage.states[0].common.clone()
		windows = cloned_windows(&core.storage.states[0])
	}
	match event.kind {
		.appearance {
			effect(&core.host, Request{ op: .common_set_appearance, handles: common.clone(), texts: [event.text.clone()] })!
			for window in windows.values {
				effect(&core.host, Request{ op: .set_appearance, handles: [clone_native(&window)], texts: [event.text.clone()] })!
			}
		}
		.button_layout {
			request := Request{ op: .parse_button_layout, texts: [event.text.clone()] }
			parsed := core.host.call(&request) or {
				core.host.log(err.msg())
				Reply{ texts: ['linux_default'] }
			}
			effect(&core.host, Request{ op: .common_set_button_layout, handles: common.clone(), texts: parsed.texts.clone() })!
			for window in windows.values { window_call(&core.host, &window, .set_button_layout)! }
		}
		.cursor_theme, .cursor_size {
			mut cursor := NativeList{}
			rlock core.storage {
				cursor = state_resource(&core.storage.states[0], .cursor)
			}
			if cursor.values.len > 0 {
				effect(&core.host, Request{
					op:          if event.kind == .cursor_theme {
						NativeOp.cursor_theme
					} else {
						NativeOp.cursor_size
					}
					handles:     cursor.values.clone()
					texts:       [event.text.clone()]
					float_value: event.value
				})!
			}
		}
		.text_scale {
			request := Request{ op: .common_text_scale, handles: common.clone() }
			old := core.host.call(&request)!
			if old.float_value == event.value { return }
			effect(&core.host, Request{ op: .common_set_text_scale, handles: common.clone(), float_value: event.value })!
			invoke_common_callback(&core.host, &common, .text_scale_factor_change, true)!
		}
	}
}

pub fn state_hide_cursor_until_mouse_moves(mut state State, host &Host) ! {
	if state.cursor_hidden.len > 0 || state.mouse_focus.len == 0 { return }
	pointer := state_resource(state, .pointer)
	if pointer.values.len == 0 { return }
	effect(host, Request{ op: .hide_cursor, handles: pointer.values.clone(), ids: [u64(state.serial.values[int(SerialKind.mouse_enter)])] })!
	state.cursor_hidden = state.mouse_focus.clone()
}

fn apply_cursor_style(state &State, style CursorStyle, host &Host) ! {
	serial := state.serial.values[int(SerialKind.mouse_enter)]
	shape := state_resource(state, .cursor_shape_device)
	if shape.values.len > 0 {
		effect(host, Request{ op: .set_shape, handles: shape.values.clone(), ids: [u64(serial)], ints: [i64(int(style))] })!
		return
	}
	if state.mouse_focus.len == 0 {
		host.log('wayland: no focused surface to restore cursor style after hide; cursor may stay invisible')
		return
	}
	pointer := state_resource(state, .pointer)
	if pointer.values.len == 0 {
		host.log('wayland: no wl_pointer to restore cursor style after hide; cursor may stay invisible')
		return
	}
	snapshot := window_snapshot(host, &state.mouse_focus[0])!
	effect(host, Request{
		op:      .set_cursor_icon
		handles: pointer.values.clone()
		ids:     [u64(serial)]
		ints:    [
			i64(int(style)),
			i64(snapshot.scale),
		]
	})!
}

pub fn restore_cursor_after_hide(mut state State, host &Host) ! {
	if state.cursor_hidden.len == 0 { return }
	state.cursor_hidden.clear()
	style := state.cursor_style or { return }
	apply_cursor_style(state, style, host)!
}

pub fn set_cursor_style(client &Client, style CursorStyle) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if old := core.storage.states[0].cursor_style {
			if old == style { return }
		}
		if core.storage.states[0].mouse_focus.len > 0 {
			snapshot := window_snapshot(&core.host, &core.storage.states[0].mouse_focus[0])!
			if snapshot.blocked { return }
		}
		core.storage.states[0].cursor_style = style
		if core.storage.states[0].cursor_hidden.len > 0 { return }
		apply_cursor_style(&core.storage.states[0], style, &core.host)!
	}
}

pub fn hide_cursor_until_mouse_moves(client &Client) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		state_hide_cursor_until_mouse_moves(mut core.storage.states[0], &core.host)!
	}
}

pub fn is_cursor_visible(client &Client) bool {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].cursor_hidden.len == 0
	}
}

pub fn enable_ime(client &Client) ! {
	mut core := client.core.get()
	mut text_input := NativeList{}
	mut focus := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].ime_enabled = true
		core.storage.states[0].last_ime_cursor_rectangle = ImeCache{}
		text_input = state_resource(&core.storage.states[0], .text_input)
		if text_input.values.len == 0 { return }
		core.storage.states[0].resources.delete(int(NativeKind.text_input))
		protocol(&core.host, &text_input.values[0], .enable_ime)!
		protocol(&core.host, &text_input.values[0], .content_type)!
		focus = core.storage.states[0].keyboard_focus.clone()
	}
	mut rectangle := ?ImeCursorRectangle(none)
	if focus.len > 0 {
		snapshot := window_snapshot(&core.host, focus[0])!
		if area := snapshot.ime_area {
			r := ime_cursor_rectangle_from(area)
			set_ime_cursor_rectangle(&core.host, &text_input.values[0], r)!
			rectangle = r
		}
	}
	protocol(&core.host, &text_input.values[0], .commit_ime)!
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].last_ime_cursor_rectangle = ImeCache{ value: rectangle }
		core.storage.states[0].resources[int(NativeKind.text_input)] = clone_native(&text_input.values[0])
	}
}

pub fn disable_ime(client &Client) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].ime_enabled = false
		core.storage.states[0].composing = false
		text := state_resource(&core.storage.states[0], .text_input)
		if text.values.len > 0 {
			protocol(&core.host, &text.values[0], .disable_ime)!
			protocol(&core.host, &text.values[0], .commit_ime)!
		}
	}
}

pub fn ime_enabled(client &Client) ?bool {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].ime_enabled
	}
}

pub fn update_ime_position(client &Client, bounds Bounds) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if core.storage.states[0].pre_edit_text.len > 0 { return }
		text := state_resource(&core.storage.states[0], .text_input)
		if text.values.len == 0 { return }
		update_ime_cursor_rectangle(&core.host, &text.values[0], mut core.storage.states[0].last_ime_cursor_rectangle, bounds)!
	}
}

pub fn handle_keyboard_layout_change(client &Client) ! {
	mut core := client.core.get()
	mut common := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		mut name := 'unknown'.to_owned()
		if core.storage.states[0].keymap.len > 0 {
			request := Request{ op: .keymap_layout, handles: core.storage.states[0].keymap.clone() }
			reply := core.host.call(&request)!
			if reply.texts.len > 0 { name = reply.texts[0].clone() }
		}
		if name == core.storage.states[0].layout { return }
		core.storage.states[0].layout = name
		common = core.storage.states[0].common.clone()
	}
	invoke_common_callback(&core.host, &common, .keyboard_layout_change, false)!
}
