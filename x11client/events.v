// SPDX-License-Identifier: Apache-2.0
module x11client

import encoding.utf8

fn flush_pending(mut pending []Event, mut events []Event) {
	if pending.len > 0 {
		events << pending[0].clone()
		pending.clear()
	}
}

pub fn poll_event_batch(connection &Native, h &Host) !EventBatch {
	mut batch := EventBatch{}
	mut release := []Event{}
	mut keymap := []Event{}
	mut exposure_insertions := []u32{}
	for {
		reply := query(h, Request{ op: .poll_event, handles: [clone_native(connection)] })!
		match reply.poll {
			.empty { break }
			.io_error { return connection_error_from(reply.failure.clone(), reply.failure.clone()) }
			.other_error {
				logged_effect(h, Request{ op: .handle_connection_error, texts: [reply.failure.clone()] }, 'X11 connection error')
				h.log(.warn, 'error while polling for X11 events: ' + reply.failure)
				break
			}
			.event {
				e := reply.event.clone()
				match e.kind {
					.expose {
						exposure_insertions << e.window
						if e.window !in batch.refresh { batch.refresh << e.window }
					}
					.key_release {
						if keymap.len > 0 {
							flush_pending(mut release, mut batch.values)
							flush_pending(mut keymap, mut batch.values)
						}
						release = [e.clone()]
					}
					.key_press {
						if keymap.len > 0 {
							flush_pending(mut release, mut batch.values)
							flush_pending(mut keymap, mut batch.values)
						}
						if release.len > 0 {
							previous := release[0].clone()
							release.clear()
							delta := if e.time < previous.time {
								u32(0)
							} else {
								e.time - previous.time
							}
							if previous.detail != e.detail || delta > 20 {
								batch.values << previous.clone()
							}
						}
						batch.values << e.clone()
					}
					.xkb_new_keyboard, .xkb_map {
						flush_pending(mut release, mut batch.values)
						keymap = [e.clone()]
					}
					else {
						flush_pending(mut release, mut batch.values)
						batch.values << e.clone()
					}
				}
			}
		}
	}
	flush_pending(mut release, mut batch.values)
	flush_pending(mut keymap, mut batch.values)
	if exposure_insertions.len > 0 {
		order := rust_collection_order(&exposure_insertions, &[]int{}, 'std::collections::HashSet<Window>', h)
		batch.refresh = order.values.clone()
	}
	return batch
}

pub fn process_x11_events(client &Client, connection &Native) ! {
	mut core := client.core.get()
	for {
		batch := poll_event_batch(connection, &core.host)!
		if batch.values.len == 0 && batch.refresh.len == 0 { break }
		for event in batch.values {
			mut use_xim := false
			rlock core.storage {
				use_xim = has_xim(&core.storage.states[0])
			}
			if !use_xim {
				handle_event(client, event.clone())
				continue
			}
			mut pair := XimPair{}
			lock core.storage {
				pair = take_xim(mut core.storage.states[0], &core.host)
			}
			if pair.client.len == 0 { continue }
			handles := xim_handles(&pair)
			initial := query(&core.host, Request{ op: .xim_snapshot, handles: pair.handler.clone() }) or { Reply{ connected: pair.connected, handler_window: pair.handler_window, im_id: pair.im_id, ic_id: pair.ic_id } }
			was_connected := initial.connected
			filtered := query(&core.host, Request{ op: .xim_filter, handles: handles.values.clone(), event: event.clone() }) or { Reply{ failure: err.msg(), connected: initial.connected, handler_window: initial.handler_window, im_id: initial.im_id, ic_id: initial.ic_id } }
			pair.connected = filtered.connected
			pair.handler_window = filtered.handler_window
			pair.im_id = filtered.im_id
			pair.ic_id = filtered.ic_id
			lock core.storage {
				restore_xim(mut core.storage.states[0], pair)
			}
			if filtered.xim_callbacks.len > 0 {
				handle_xim_callback_event(client, filtered.xim_callbacks[filtered.xim_callbacks.len - 1].clone())
			}
			if filtered.failure.len > 0 {
				core.host.log(.error, 'XIMClientError: ' + filtered.failure)
				lock core.storage {
					core.storage.states[0].xim_client.clear()
					core.storage.states[0].xim_handler.clear()
				}
				handle_event(client, event.clone())
			} else if !filtered.handled {
				if was_connected {
					xim_handle_event(client, event.clone())
				} else {
					handle_event(client, event.clone())
				}
			}
		}
		for id in batch.refresh {
			mut windows := NativeList{}
			rlock core.storage {
				s := &core.storage.states[0]
				if id in s.windows && s.windows[id].is_mapped { windows = state_window(s, id) }
			}
			if windows.values.len > 0 {
				logged_effect(&core.host, Request{
					op:         .window_refresh
					handles:    windows.values.clone()
					bool_value: true
					ids:        [
						core.host.now_ns(),
						1,
					]
				}, 'X11 native expose refresh')
			}
		}
	}
}

pub fn handle_event(client &Client, event Event) bool {
	mut core := client.core.get()
	match event.kind {
		.unmap, .map, .visibility {
			lock core.storage {
				mut s := &core.storage.states[0]
				if event.window in s.windows {
					mut window := s.windows[event.window].clone()
					if event.kind == .visibility {
						window.last_visibility = event.visibility
					} else {
						window.is_mapped = event.kind == .map
					}
					s.windows[event.window] = window.clone()
				}
			}
			handle_visibility_changed(client, event.window)
		}
		.client_message { return handle_client_message(client, &event) }
		.selection { return handle_selection(client, &event) }
		.configure, .property {
			windows := get_window(client, event.window)
			if windows.values.len == 0 { return false }
			if event.kind == .configure {
				logged_effect(&core.host, Request{ op: .window_set_bounds, handles: windows.values.clone(), bounds: Bounds{ origin: event.position, width: f32(event.width), height: f32(event.height) } }, 'X11: failed to set window bounds')
			} else {
				logged_effect(&core.host, Request{ op: .window_property, handles: windows.values.clone(), event: event.clone() }, 'X11: failed to handle property notify')
			}
		}
		.focus_in {
			windows := get_window(client, event.window)
			if windows.values.len == 0 { return false }
			logged_effect(&core.host, Request{ op: .window_set_active, handles: windows.values.clone(), bool_value: true }, 'X11 focus in')
			lock core.storage {
				mut s := &core.storage.states[0]
				s.keyboard_focus = event.window
				if s.xim_handler.len > 0 {
					s.xim_handler_window = event.window
					logged_effect(&core.host, Request{ op: .xim_set_window, handles: s.xim_handler.clone(), ids: [u64(event.window)] }, 'set XIM window')
				}
			}
			enable_ime(client)
		}
		.focus_out {
			windows := get_window(client, event.window)
			if windows.values.len == 0 { return false }
			logged_effect(&core.host, Request{ op: .window_set_active, handles: windows.values.clone(), bool_value: false }, 'X11 focus out')
			lock core.storage {
				mut s := &core.storage.states[0]
				reset_all_pointer_device_scroll_positions(mut s)
				s.keyboard_focus = none
				if s.compose.len > 0 {
					logged_effect(&core.host, Request{ op: .compose_reset, handles: s.compose.clone() }, 'reset compose')
				}
				s.pre_edit_text.clear()
				restore_cursor_after_hide(mut s, &core.host)
			}
			reset_ime(client)
			window_effect(&core.host, &windows.values[0], .window_ime_delete)
		}
		.xkb_new_keyboard, .xkb_map {
			lock core.storage {
				mut s := &core.storage.states[0]
				owners := append_owners(&s.xkb_context, &s.connection)
				keymap := acquire(&core.host, Request{ op: .keymap_from_device, handles: owners.values.clone(), ints: [i64(s.xkb_device_id)] }) or { panic(err.msg()) }
				mut handles := s.connection.clone()
				handles << clone_native(&keymap)
				xkb := acquire(&core.host, Request{ op: .xkb_from_device, handles: handles, ints: [i64(s.xkb_device_id)] }) or { panic(err.msg()) }
				s.xkb = [xkb]
			}
			handle_keyboard_layout_change(client)
		}
		.xkb_state { return handle_xkb_state(client, &event) }
		.key_press, .key_release { return handle_key(client, &event) }
		.button_press, .button_release { return handle_button(client, &event) }
		.motion { return handle_motion(client, &event) }
		.enter {
			if event.normal_mode {
				windows := get_window(client, event.window)
				if windows.values.len == 0 { return false }
				logged_effect(&core.host, Request{ op: .window_set_hovered, handles: windows.values.clone(), bool_value: true }, 'hover entered')
				lock core.storage {
					mut s := &core.storage.states[0]
					s.mouse_focus = event.window
					restore_cursor_after_hide(mut s, &core.host)
				}
			}
		}
		.leave {
			if event.normal_mode { return handle_leave(client, &event) }
		}
		.hierarchy {
			lock core.storage {
				mut s := &core.storage.states[0]
				for info in event.devices {
					if is_pointer_device(info.device_type) { s.pointers.delete(info.device_id) }
				}
				updated := current_pointer_device_states(&s.connection[0], &core.host, &s.pointers)
				if updated.valid { s.pointers = updated.values.clone() }
			}
		}
		.device_changed {
			lock core.storage {
				mut s := &core.storage.states[0]
				if event.source_id in s.pointers {
					mut p := s.pointers[event.source_id].clone()
					reset_pointer_device_scroll_positions(mut p)
					s.pointers[event.source_id] = p
				}
			}
		}
		.pinch_begin, .pinch_update, .pinch_end { return handle_pinch(client, &event) }
		else {}
	}
	return true
}

fn handle_client_message(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut atoms := Atoms{}
	rlock core.storage {
		atoms = core.storage.states[0].atoms
	}
	atom := event.data[0]
	if atom == atoms.wm_delete_window {
		info := snapshot(&core.host, &windows.values[0])
		if info.should_close { window_effect(&core.host, &windows.values[0], .window_close) }
		return true
	}
	if atom == atoms.net_wm_sync_request {
		logged_effect(&core.host, Request{ op: .window_sync_counter, handles: windows.values.clone(), ids: [u64(event.data[2])], ints: [i64(i32(event.data[3]))] }, 'set sync counter')
	}
	if event.message_type == atoms.xdnd_enter {
		lock core.storage {
			mut s := &core.storage.states[0]
			s.xdnd.other_window = atom
			if event.data[1] & 1 != 0 {
				s.xdnd.drag_type = xdnd_get_supported_atom(&s.connection[0], atoms, s.xdnd.other_window, &core.host)
			} else {
				for value in [event.data[2], event.data[3], event.data[4]] {
					if xdnd_is_atom_supported(value, atoms) {
						s.xdnd.drag_type = value
						break
					}
				}
			}
		}
	} else if event.message_type == atoms.xdnd_leave {
		mut position := Point{}
		rlock core.storage {
			position = core.storage.states[0].xdnd.position
		}
		window_input(&core.host, &windows.values[0], Input{ kind: .file_pending, position: position })
		window_input(&core.host, &windows.values[0], Input{ kind: .file_exited })
		lock core.storage {
			core.storage.states[0].xdnd = Xdnd{}
		}
	} else if event.message_type == atoms.xdnd_position {
		mut position := Point{}
		lock core.storage {
			mut s := &core.storage.states[0]
			pointer := query(&core.host, Request{ op: .query_pointer, handles: s.connection.clone(), ids: [u64(event.window)] }) or { Reply{} }
			if pointer.bool_value {
				s.xdnd.position = Point{ x: pointer.point.x / s.scale_factor, y: pointer.point.y / s.scale_factor }
			}
			if !s.xdnd.retrieved {
				logged_effect(&core.host, Request{
					op:      .convert_selection
					handles: s.connection.clone()
					ids:     [
						u64(event.window),
						u64(atoms.xdnd_selection),
						u64(s.xdnd.drag_type),
						u64(atoms.xdnd_data),
						u64(event.data[3]),
					]
				}, 'convert XDnD selection')
			}
			xdnd_send_status(&s.connection[0], atoms, event.window, s.xdnd.other_window, event.data[4], &core.host)
			position = Point{ x: s.xdnd.position.x, y: s.xdnd.position.y }
		}
		window_input(&core.host, &windows.values[0], Input{ kind: .file_pending, position: position })
	} else if event.message_type == atoms.xdnd_drop {
		mut position := Point{}
		lock core.storage {
			s := &core.storage.states[0]
			xdnd_send_finished(&s.connection[0], atoms, event.window, s.xdnd.other_window, &core.host)
			position = Point{ x: s.xdnd.position.x, y: s.xdnd.position.y }
		}
		window_input(&core.host, &windows.values[0], Input{ kind: .file_submit, position: position })
		lock core.storage {
			core.storage.states[0].xdnd = Xdnd{}
		}
	}
	return true
}

fn handle_selection(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut reply := Reply{}
	mut position := Point{}
	rlock core.storage {
		s := &core.storage.states[0]
		reply = query(&core.host, Request{
			op:      .get_property
			handles: s.connection.clone()
			ids:     [
				u64(event.window),
				u64(s.atoms.xdnd_data),
				0,
				0,
				1024,
			]
		}) or {
			core.host.log(.error, err.msg())
			return true
		}
		position = Point{ x: s.xdnd.position.x, y: s.xdnd.position.y }
	}
	text := reply.bytes.bytestr()
	if !utf8.validate_str(text) { return true }
	mut paths := []string{}
	lines := rust_lines(text)
	for line in lines.values {
		path := query(&core.host, Request{ op: .file_uri_to_path, texts: [line.clone()] }) or {
			core.host.log(.error, err.msg())
			continue
		}
		if path.texts.len > 0 {
			paths << path.texts[0].clone()
		} else {
			core.host.log(.error, 'Could not convert XDnD URL to file path')
		}
	}
	window_input(&core.host, &windows.values[0], Input{ kind: .file_entered, position: position, paths: paths })
	lock core.storage {
		core.storage.states[0].xdnd.retrieved = true
	}
	return true
}

pub struct TextLines implements Owned {
pub:
	values []string
}

pub fn rust_lines(text string) TextLines {
	mut lines := []string{}
	mut start := 0
	for index, b in text.bytes() {
		if b != 10 { continue }
		mut end := index
		if end > start && text[end - 1] == 13 { end-- }
		lines << text[start..end].clone()
		start = index + 1
	}
	if start < text.len { lines << text[start..].clone() }
	return TextLines{ values: lines }
}
