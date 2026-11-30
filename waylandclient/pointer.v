// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn pointer_event(client &Client, pointer &Native, event PointerEvent) ! {
	match event.kind {
		.enter { pointer_enter(client, pointer, event)! }
		.leave { pointer_leave(client)! }
		.motion { pointer_motion(client, event)! }
		.button {
			if event.known { pointer_button(client, event)! }
		}
		.axis_source, .axis, .axis_discrete, .axis_value120, .frame { pointer_axis(client, event)! }
		.other {}
	}
}

fn pointer_enter(client &Client, pointer &Native, event PointerEvent) ! {
	mut core := client.core.get()
	mut windows := NativeList{}
	mut modifiers := Modifiers{}
	position := Point{ x: f32(event.x), y: f32(event.y) }
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		update_serial(mut core.storage.states[0].serial, .mouse_enter, event.serial, &[]Native{})
		core.storage.states[0].mouse_location = position
		core.storage.states[0].button_pressed = none
		windows = get_window(&core.storage.states[0], event.surface)
		if windows.values.len == 0 { return }
		core.storage.states[0].mouse_focus = windows.values.clone()
		core.storage.states[0].enter_token = false
		restore_cursor_after_hide(mut core.storage.states[0], &core.host)!
		if style := core.storage.states[0].cursor_style {
			shape := state_resource(&core.storage.states[0], .cursor_shape_device)
			if shape.values.len > 0 {
				effect(&core.host, Request{ op: .set_shape, handles: shape.values.clone(), ids: [u64(event.serial)], ints: [i64(int(style))] })!
			} else {
				snapshot := window_snapshot(&core.host, &windows.values[0])!
				effect(&core.host, Request{
					op:      .set_cursor_icon
					handles: [clone_native(pointer)]
					ids:     [u64(event.serial)]
					ints:    [
						i64(int(style)),
						i64(snapshot.scale),
					]
				})!
			}
		}
		modifiers = core.storage.states[0].modifiers
	}
	effect(&core.host, Request{ op: .set_hovered, handles: windows.values.clone(), bool_value: true })!
	input(&core.host, &windows.values[0], Input{ kind: .mouse_move, position: position, modifiers: modifiers })!
}

fn pointer_leave(client &Client) ! {
	mut core := client.core.get()
	mut windows := []Native{}
	mut event := Input{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = core.storage.states[0].mouse_focus.clone()
		if windows.len == 0 { return }
		event = Input{ kind: .mouse_exit, position: core.storage.states[0].mouse_location or { panic('focused pointer lacks location') }, button: core.storage.states[0].button_pressed, modifiers: core.storage.states[0].modifiers }
		core.storage.states[0].mouse_focus.clear()
		core.storage.states[0].mouse_location = none
		core.storage.states[0].button_pressed = none
		core.storage.states[0].cursor_hidden.clear()
	}
	input(&core.host, windows[0], event)!
	effect(&core.host, Request{ op: .set_hovered, handles: windows.clone(), bool_value: false })!
}

fn pointer_motion(client &Client, event PointerEvent) ! {
	mut core := client.core.get()
	mut windows := []Native{}
	mut input_event := Input{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if core.storage.states[0].mouse_focus.len == 0 { return }
		core.storage.states[0].mouse_location = Point{ x: f32(event.x), y: f32(event.y) }
		restore_cursor_after_hide(mut core.storage.states[0], &core.host)!
		windows = core.storage.states[0].mouse_focus.clone()
		snapshot := window_snapshot(&core.host, windows[0])!
		if snapshot.blocked && (core.storage.states[0].cursor_style or { CursorStyle.other }) != CursorStyle.arrow {
			core.storage.states[0].cursor_style = CursorStyle.arrow
			apply_cursor_style(&core.storage.states[0], .arrow, &core.host)!
		}
		if core.storage.states[0].keyboard_focus.len > 0 && core.storage.states[0].keyboard_focus[0].id == windows[0].id {
			core.storage.states[0].enter_token = false
		}
		input_event = Input{ kind: .mouse_move, position: core.storage.states[0].mouse_location or { panic('focused pointer lacks location') }, button: core.storage.states[0].button_pressed, modifiers: core.storage.states[0].modifiers }
	}
	input(&core.host, windows[0], input_event)!
}

fn pointer_button_composition(client &Client) ! {
	mut core := client.core.get()
	mut windows := []Native{}
	mut reset_ime := false
	mut text := []string{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = core.storage.states[0].keyboard_focus.clone()
		if windows.len == 0 { return }
		reset_ime = core.storage.states[0].composing && (int(NativeKind.text_input) in core.storage.states[0].resources)
		if !reset_ime {
			text = core.storage.states[0].pre_edit_text.clone()
			core.storage.states[0].pre_edit_text.clear()
			if text.len > 0 && core.storage.states[0].compose.len > 0 {
				protocol(&core.host, &core.storage.states[0].compose[0], .compose_reset)!
			} else {
				text.clear()
			}
		}
	}
	if reset_ime {
		disable_ime(client)!
		enable_ime(client)!
		ime(&core.host, windows[0], .unmark_text, '')!
	} else if text.len > 0 {
		ime(&core.host, windows[0], .insert_text, text[0].clone())!
	}
}

fn pointer_button(client &Client, event PointerEvent) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if event.pressed {
			surfaces := focused_surface(&core.host, &core.storage.states[0].mouse_focus)!
			update_serial(mut core.storage.states[0].serial, .mouse_press, event.serial, &surfaces.values)
		}
	}
	button := linux_button_to_gpui(event.button) or { return }
	rlock core.storage {
		if core.storage.states[0].mouse_focus.len == 0 { return }
	}
	if event.pressed { pointer_button_composition(client)! }
	mut windows := []Native{}
	mut input_event := Input{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		position := core.storage.states[0].mouse_location or { panic('focused pointer lacks location') }
		if event.pressed {
			now := core.host.now_ns()
			click := core.storage.states[0].click
			if now - click.last_ns < core.host.double_click_interval_ns && (if previous := click.last_button {
				previous == button
			} else {
				false
			}) && core.host.within_click_distance(click.last_location, position) {
				core.storage.states[0].click.count++
			} else {
				core.storage.states[0].click.count = 1
			}
			core.storage.states[0].click.last_ns = core.host.now_ns()
			core.storage.states[0].click.last_button = button
			core.storage.states[0].click.last_location = position
			core.storage.states[0].button_pressed = button
		} else {
			core.storage.states[0].button_pressed = none
		}
		windows = core.storage.states[0].mouse_focus.clone()
		if windows.len == 0 { return }
		first := event.pressed && core.storage.states[0].enter_token
		if event.pressed { core.storage.states[0].enter_token = false }
		input_event = Input{
			kind:        if event.pressed {
				InputKind.mouse_down
			} else {
				InputKind.mouse_up
			}
			button:      button
			position:    position
			modifiers:   core.storage.states[0].modifiers
			click_count: core.storage.states[0].click.count
			first_mouse: first
		}
	}
	input(&core.host, windows[0], input_event)!
}

fn pointer_axis(client &Client, event PointerEvent) ! {
	if !event.known && event.kind != .frame { return }
	mut core := client.core.get()
	mut windows := []Native{}
	mut input_event := Input{}
	mut deliver := false
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if event.kind == .axis_source {
			core.storage.states[0].axis_source = event.source
			return
		}
		if event.kind == .frame {
			if !core.storage.states[0].scroll_event_received { return }
			core.storage.states[0].scroll_event_received = false
			continuous := core.storage.states[0].continuous_scroll_delta
			discrete := core.storage.states[0].discrete_scroll_delta
			core.storage.states[0].continuous_scroll_delta = none
			core.storage.states[0].discrete_scroll_delta = none
			windows = core.storage.states[0].mouse_focus.clone()
			if windows.len == 0 { return }
			mut delta := Point{}
			mut kind := InputKind.scroll_pixels
			if value := continuous {
				delta = value
				deliver = true
			} else if value := discrete {
				delta = value
				kind = .scroll_lines
				deliver = true
			}
			if deliver {
				input_event = Input{ kind: kind, position: core.storage.states[0].mouse_location or { panic('focused pointer lacks location') }, delta: delta, modifiers: core.storage.states[0].modifiers, phase: .moved }
			}
		} else {
			if event.kind == .axis && core.storage.states[0].axis_source == .wheel { return }
			axis := if core.storage.states[0].modifiers.shift {
				Axis.horizontal
			} else {
				event.axis
			}
			modifier := if axis == .vertical {
				core.storage.states[0].vertical_modifier
			} else {
				core.storage.states[0].horizontal_modifier
			}
			core.storage.states[0].scroll_event_received = true
			if event.kind == .axis {
				mut delta := core.storage.states[0].continuous_scroll_delta or { Point{} }
				value := f32(event.value) * 3 * modifier
				if axis == .vertical {
					delta = Point{ x: delta.x, y: delta.y + value }
				} else {
					delta = Point{ x: delta.x + value, y: delta.y }
				}
				core.storage.states[0].continuous_scroll_delta = delta
			} else {
				mut delta := core.storage.states[0].discrete_scroll_delta or { Point{} }
				amount := if event.kind == .axis_value120 {
					f32(event.value120) / 120
				} else {
					f32(event.discrete)
				}
				value := amount * modifier * core.host.scroll_lines
				if axis == .vertical {
					delta = Point{ x: delta.x, y: delta.y + value }
				} else {
					delta = Point{ x: delta.x + value, y: delta.y }
				}
				core.storage.states[0].discrete_scroll_delta = delta
			}
		}
	}
	if deliver { input(&core.host, windows[0], input_event)! }
}

pub fn pinch_event(client &Client, event PinchEvent) ! {
	mut core := client.core.get()
	mut windows := []Native{}
	mut input_event := Input{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = core.storage.states[0].mouse_focus.clone()
		if windows.len == 0 { return }
		mut phase := TouchPhase.started
		mut delta := f32(0)
		match event.kind {
			.begin { core.storage.states[0].pinch_scale = 1 }
			.update {
				phase = .moved
				scale := f32(event.scale)
				delta = scale - core.storage.states[0].pinch_scale
				core.storage.states[0].pinch_scale = scale
			}
			.end {
				phase = .ended
				core.storage.states[0].pinch_scale = 1
			}
			.other { return }
		}
		input_event = Input{ kind: .pinch, position: core.storage.states[0].mouse_location or { Point{} }, zoom_delta: delta, modifiers: core.storage.states[0].modifiers, phase: phase }
	}
	input(&core.host, windows[0], input_event)!
}
