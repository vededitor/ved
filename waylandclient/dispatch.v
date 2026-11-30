// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn dmabuf_registry_event() {}

pub fn dmabuf_event() {}

pub fn dmabuf_feedback_event(bytes &[]u8) ?u64 {
	if bytes.len != 8 { return none }
	mut result := u64(0)
	$if little_endian {
		for i, c in *bytes { result |= u64(c) << u32(i * 8) }
	} $else {
		for c in *bytes { result = (result << 8) | u64(c) }
	}
	return result
}

pub fn detect_compositor_gpu(host &Host) NativeList {
	connection := call_handle(host, Request{ op: .gpu_connect }) or { return NativeList{} }
	registry := call_handle(host, Request{ op: .gpu_registry, handles: [clone_native(&connection)] }) or { return NativeList{} }
	dmabuf := call_handle(host, Request{
		op:      .gpu_bind
		handles: [clone_native(&registry)]
		ints:    [
			i64(4),
			i64(4),
		]
	}) or { return NativeList{} }
	feedback := call_handle(host, Request{ op: .gpu_feedback, handles: [clone_native(&dmabuf)] }) or { return NativeList{} }
	request := Request{ op: .gpu_roundtrip, handles: [clone_native(&registry), clone_native(&feedback)] }
	reply := host.call(&request) or { return NativeList{} }
	protocol(host, &feedback, .destroy) or { return NativeList{} }
	protocol(host, &dmabuf, .destroy) or { return NativeList{} }
	device := dmabuf_feedback_event(&reply.bytes) or { return NativeList{} }
	hint := call_handle(host, Request{ op: .gpu_hint, ids: [device] }) or { return NativeList{} }
	return NativeList{ values: [hint] }
}

pub fn registry_event(client &Client, event &RegistryEvent) ! {
	mut core := client.core.get()
	mut changed := false
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if event.kind == .global {
			if event.interface_name == 'wl_seat' {
				version := wl_seat_version(event.version) or {
					core.host.log('ignoring wl_seat below the required version')
					return
				}
				for kind in [NativeKind.pointer, .keyboard] {
					old := state_resource(&core.storage.states[0], kind)
					core.storage.states[0].resources.delete(int(kind))
					if old.values.len > 0 { protocol(&core.host, &old.values[0], .release)! }
				}
				seat := state_resource(&core.storage.states[0], .seat)
				if seat.values.len > 0 { protocol(&core.host, &seat.values[0], .release)! }
				core.storage.states[0].resources[int(NativeKind.seat)] = call_handle(&core.host, Request{
					op:          .bind_global
					native_kind: .seat
					handles:     core.storage.states[0].globals.queue.clone()
					ids:         [
						u64(event.name),
						u64(version),
					]
					texts:       ['wl_seat']
					ints:        [i64(int(NativeKind.seat))]
				})!
			} else if event.interface_name == 'wl_output' {
				version := wl_output_version(event.version) or {
					core.host.log('ignoring wl_output below the required version')
					return
				}
				output := call_handle(&core.host, Request{
					op:          .bind_global
					native_kind: .output
					handles:     core.storage.states[0].globals.queue.clone()
					ids:         [
						u64(event.name),
						u64(version),
					]
					texts:       ['wl_output']
					ints:        [i64(int(NativeKind.output))]
				})!
				core.storage.states[0].in_progress_outputs[output.id] = InProgressOutput{}
				core.storage.states[0].output_globals[event.name] = output.id
				core.storage.states[0].wl_outputs[output.id] = clone_native(&output)
			}
		} else if event.kind == .remove {
			if event.name !in core.storage.states[0].output_globals { return }
			id := core.storage.states[0].output_globals[event.name]
			core.storage.states[0].output_globals.delete(event.name)
			changed = id in core.storage.states[0].outputs
			core.storage.states[0].outputs.delete(id)
			core.storage.states[0].in_progress_outputs.delete(id)
			if id in core.storage.states[0].wl_outputs {
				output := core.storage.states[0].wl_outputs[id].clone()
				core.storage.states[0].wl_outputs.delete(id)
				if output.version >= 3 { protocol(&core.host, &output, .release)! }
			}
		}
	}
	if changed { report_displays_changed(client)! }
}

pub fn callback_event(client &Client, surface u64, done bool) ! {
	if !done { return }
	mut core := client.core.get()
	mut windows := NativeList{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = get_window(&core.storage.states[0], surface)
	}
	if windows.values.len > 0 {
		effect(&core.host, Request{ op: .frame_fired, handles: windows.values.clone(), ids: [core.host.now_ns()] })!
	}
}

pub fn surface_event(client &Client, surface u64, event &ProtocolEvent) ! {
	mut core := client.core.get()
	mut windows := NativeList{}
	mut outputs := Outputs{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = get_window(&core.storage.states[0], surface)
		if windows.values.len == 0 { return }
		outputs = snapshot_outputs(&core.storage.states[0])
	}
	effect(&core.host, Request{ op: .surface_event, handles: windows.values.clone(), payload: event.clone(), outputs: outputs.values.clone() })!
}

pub fn output_event(client &Client, output &Native, event &OutputEvent) ! {
	mut core := client.core.get()
	mut complete := Outputs{}
	mut windows := NativeList{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		id := output.id
		if id !in core.storage.states[0].in_progress_outputs { return }
		mut progress := core.storage.states[0].in_progress_outputs[id].clone()
		match event.kind {
			.name { progress.name = [event.text.clone()] }
			.scale { progress.scale = event.factor }
			.geometry {
				progress.position = Point{ x: f32(event.x), y: f32(event.y) }
				if subpixel := event.subpixel { progress.subpixel = subpixel }
			}
			.mode {
				if event.flags_known && event.current {
					progress.dimensions = [Point{ x: f32(event.width), y: f32(event.height) }]
					progress.refresh_interval_ns = if event.refresh > 0 {
						?u64(u64(1_000_000_000_000) / u64(event.refresh))
					} else {
						none
					}
				}
			}
			.done {
				complete = in_progress_output_complete(&progress, id)
				if complete.values.len > 0 {
					core.storage.states[0].outputs[id] = complete.values[0].clone()
					windows = cloned_windows(&core.storage.states[0])
				}
			}
			.other {}
		}
		core.storage.states[0].in_progress_outputs[id] = progress
	}
	if complete.values.len == 0 { return }
	for window in windows.values {
		effect(&core.host, Request{ op: .output_changed, handles: [clone_native(&window)], ids: [output.id], output: complete.values[0].clone() })!
	}
	report_displays_changed(client)!
}

fn dispatch_window_event(client &Client, surface u64, event &ProtocolEvent, op NativeOp, closeable bool) ! {
	mut core := client.core.get()
	mut windows := NativeList{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows = get_window(&core.storage.states[0], surface)
	}
	if windows.values.len == 0 { return }
	request := Request{ op: op, handles: windows.values.clone(), payload: event.clone() }
	reply := core.host.call(&request)!
	if closeable && reply.bool_value { window_call(&core.host, &windows.values[0], .close_window)! }
}

pub fn xdg_surface_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .xdg_surface_event, false)!
}

pub fn toplevel_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .toplevel_event, true)!
}

pub fn layer_surface_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .layer_surface_event, true)!
}

pub fn popup_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .popup_event, true)!
}

pub fn fractional_scale_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .fractional_event, false)!
}

pub fn decoration_event(client &Client, surface u64, event &ProtocolEvent) ! {
	dispatch_window_event(client, surface, event, .decoration_event, false)!
}

pub fn wm_base_event(host &Host, wm_base &Native, event &ProtocolEvent) ! {
	if event.kind == 'ping' {
		effect(host, Request{ op: .pong, handles: [clone_native(wm_base)], ids: [u64(event.serial)] })!
	}
}

pub fn seat_event(client &Client, seat &Native, known bool, keyboard bool, pointer bool) ! {
	if !known { return }
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if keyboard {
			new_keyboard := call_handle(&core.host, Request{ op: .get_keyboard, handles: [clone_native(seat)] })!
			text := state_resource(&core.storage.states[0], .text_input)
			if text.values.len > 0 {
				core.storage.states[0].resources.delete(int(NativeKind.text_input))
				protocol(&core.host, &text.values[0], .destroy)!
				core.storage.states[0].ime_pre_edit.clear()
				core.storage.states[0].composing = false
			}
			manager := global_resource(&core.storage.states[0].globals, .text_input_manager)
			if manager.values.len > 0 {
				core.storage.states[0].resources[int(NativeKind.text_input)] = call_handle(&core.host, Request{
					op:      .get_text_input
					handles: [
						clone_native(&manager.values[0]),
						clone_native(seat),
					]
				})!
			}
			old_keyboard := state_resource(&core.storage.states[0], .keyboard)
			if old_keyboard.values.len > 0 {
				protocol(&core.host, &old_keyboard.values[0], .release)!
			}
			core.storage.states[0].resources[int(NativeKind.keyboard)] = new_keyboard
		}
		if pointer {
			new_pointer := call_handle(&core.host, Request{ op: .get_pointer, handles: [clone_native(seat)] })!
			shape := state_resource(&core.storage.states[0], .cursor_shape_device)
			core.storage.states[0].resources.delete(int(NativeKind.cursor_shape_device))
			if shape.values.len > 0 { protocol(&core.host, &shape.values[0], .destroy)! }
			shape_manager := global_resource(&core.storage.states[0].globals, .cursor_shape_manager)
			if shape_manager.values.len > 0 {
				core.storage.states[0].resources[int(NativeKind.cursor_shape_device)] = call_handle(&core.host, Request{
					op:      .get_cursor_shape
					handles: [
						clone_native(&shape_manager.values[0]),
						clone_native(&new_pointer),
					]
				})!
			}
			gesture := global_resource(&core.storage.states[0].globals, .gesture_manager)
			core.storage.states[0].resources.delete(int(NativeKind.pinch))
			if gesture.values.len > 0 {
				core.storage.states[0].resources[int(NativeKind.pinch)] = call_handle(&core.host, Request{
					op:      .get_pinch
					handles: [
						clone_native(&gesture.values[0]),
						clone_native(&new_pointer),
					]
				})!
			}
			old_pointer := state_resource(&core.storage.states[0], .pointer)
			if old_pointer.values.len > 0 {
				protocol(&core.host, &old_pointer.values[0], .release)!
			}
			core.storage.states[0].resources[int(NativeKind.pointer)] = new_pointer
		}
	}
}

pub fn gesture_manager_event() {}

pub fn wm_dialog_event() {}

pub fn dialog_event() {}

// Each delegate_noop! expansion consumes an event of its named protocol and deliberately ignores it.
pub fn ignored_protocol_event(_ NativeKind, _ &ProtocolEvent) {}

pub fn data_device_child_opcode(opcode u16) ?NativeKind {
	return if opcode == 0 { ?NativeKind(NativeKind.data_offer) } else { none }
}

pub fn primary_device_child_opcode(opcode u16) ?NativeKind {
	return if opcode == 0 { ?NativeKind(NativeKind.primary_offer) } else { none }
}
