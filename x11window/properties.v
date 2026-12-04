// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

pub enum WmHintPropertyState {
	// Remove = 0,
	// Add = 1,
	toggle = 2
}

pub fn (window &X11Window) set_wm_hints(context string, state WmHintPropertyState, first u32, second u32) ! {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	root := guard.data.root_window
	atom := guard.data.atoms.get(.net_wm_state)
	drop_owned(guard)
	check_reply(&owner.state.get().host, &owner.connection, context, XRequest{
		kind:       .send_event
		root:       root
		event_mask: root_event_mask
		message:    ClientMessage{
			window: owner.window_id
			atom:   atom
			data:   [
				u32(state),
				first,
				second,
				1,
				0,
			]!
		}
	})!
	xcb_flush(&owner.state.get().host, &owner.connection)
}

pub fn (window &X11Window) get_root_position(position Point) !CoordinatesReply {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	root := guard.data.root_window
	scale := guard.data.scale_factor
	drop_owned(guard)
	reply := get_reply(&owner.state.get().host, &owner.connection, 'X11 TranslateCoordinates failed.', XRequest{ kind: .translate_coordinates, window: owner.window_id, root: root, position: IntPoint{ x: rust_i16(position.x * scale), y: rust_i16(position.y * scale) } })!
	result := reply.coordinates
	drop_owned(reply)
	return result
}

pub fn (window &X11Window) send_moveresize(flag u32) ! {
	owner := window.inner()
	guard := owner.state.get().borrow_mut()
	root := guard.data.root_window
	atom := guard.data.atoms.get(.net_wm_moveresize)
	drop_owned(guard)
	host := owner.state.get().host
	check_reply(&host, &owner.connection, 'X11 UngrabPointer before move/resize of window failed.', XRequest{ kind: .ungrab_pointer })!
	pointer := get_reply(&host, &owner.connection, 'X11 QueryPointer before move/resize of window failed.', XRequest{ kind: .query_pointer, window: owner.window_id })!
	defer { drop_owned(pointer) }
	check_reply(&host, &owner.connection, 'X11 SendEvent to move/resize window failed.', XRequest{
		kind:       .send_event
		root:       root
		event_mask: root_event_mask
		message:    ClientMessage{
			window: owner.window_id
			atom:   atom
			data:   [u32(pointer.pointer.root_x), u32(pointer.pointer.root_y), flag, 0, // Left mouse button
			0]!
		}
	})!
	xcb_flush(&host, &owner.connection)
}

fn native_u32(bytes &[]u8, offset int) u32 {
	assert offset >= 0 && offset + 4 <= bytes.len
	mut value := u32(0)
	unsafe { C.memcpy(&value, &bytes[offset], 4) }
	return value
}

pub fn (owner &WindowPtr) property_notify(atom u32) ! {
	guard := owner.state.get().borrow_mut()
	state_atom := guard.data.atoms.get(.net_wm_state)
	edge_atom := guard.data.atoms.get(.gtk_edge_constraints)
	was_fullscreen := guard.data.fullscreen
	drop_owned(guard)
	if atom == state_atom {
		owner.set_wm_properties()!
		after := owner.state.get().borrow_mut()
		changed := after.data.fullscreen != was_fullscreen
		drop_owned(after)
		if changed { owner.notify_resize() }
	} else if atom == edge_atom {
		owner.set_edge_constraints()!
	}
}

pub fn (owner &WindowPtr) set_edge_constraints() ! {
	guard := owner.state.get().borrow_mut()
	atom := guard.data.atoms.get(.gtk_edge_constraints)
	cardinal := guard.data.atoms.get(.cardinal)
	drop_owned(guard)
	reply := get_reply(&owner.state.get().host, &owner.connection, 'X11 GetProperty for _GTK_EDGE_CONSTRAINTS failed.', XRequest{ kind: .get_property, window: owner.window_id, property: atom, type_atom: cardinal, property_length: 4 })!
	defer { drop_owned(reply) }
	if reply.property.value_len != 0 {
		prefix := &reply.property.value[0..4]
		if prefix.len == 4 {
			constraints := edge_constraints_from_atom(native_u32(prefix, 0))
			mut state := owner.state.get().borrow_mut()
			state.data.edge_constraints = constraints
			drop_owned(state)
		} else {
			owner.state.get().host.log_message(.error, 'Failed to parse GTK_EDGE_CONSTRAINTS')
		}
	}
}

pub fn (owner &WindowPtr) set_wm_properties() ! {
	before := owner.state.get().borrow_mut()
	atoms := before.data.atoms
	drop_owned(before)
	reply := get_reply(&owner.state.get().host, &owner.connection, 'X11 GetProperty for _NET_WM_STATE failed.', XRequest{ kind: .get_property, window: owner.window_id, property: atoms.get(.net_wm_state), type_atom: atoms.get(.atom), property_length: 0xffffffff })!
	mut guard := owner.state.get().borrow_mut()
	was_active := guard.data.active
	was_maximized := guard.data.maximized_vertical && guard.data.maximized_horizontal
	guard.data.active = false
	guard.data.fullscreen = false
	guard.data.maximized_vertical = false
	guard.data.maximized_horizontal = false
	guard.data.hidden = false
	for offset := 0; offset + 4 <= reply.property.value.len; offset += 4 {
		atom := native_u32(&reply.property.value, offset)
		if atom == atoms.get(.net_wm_state_focused) {
			guard.data.active = true
		} else if atom == atoms.get(.net_wm_state_fullscreen) {
			guard.data.fullscreen = true
		} else if atom == atoms.get(.net_wm_state_maximized_vert) {
			guard.data.maximized_vertical = true
		} else if atom == atoms.get(.net_wm_state_maximized_horz) {
			guard.data.maximized_horizontal = true
		} else if atom == atoms.get(.net_wm_state_hidden) {
			guard.data.hidden = true
		}
	}
	// The urgency hint has no withdrawal signal of its own; ICCCM leaves that to
	// the client, and focus is the conventional means for the user to zero it.
	clear_urgency := guard.data.active && !was_active
	// Maximized changes without a geometry change get no ConfigureNotify, so report them as a move.
	// This ignores `hidden`, since minimizing shouldn't notify bounds observers.
	maximized_changed := (guard.data.maximized_vertical && guard.data.maximized_horizontal) != was_maximized
	drop_owned(guard)
	drop_owned(reply)
	if clear_urgency {
		set_wm_hints_urgency(&owner.state.get().host, &owner.connection, owner.window_id, false)
	}
	if maximized_changed { notify_callback(owner, .moved, CallbackEvent{ kind: .moved }) }
}

pub fn (owner &WindowPtr) set_bounds(bounds IntBounds) ! {
	mut guard := owner.state.get().borrow_mut()
	logical := logical_bounds(bounds, guard.data.scale_factor)
	is_resize := logical.size.width != guard.data.bounds.size.width || logical.size.height != guard.data.bounds.size.height
	// If it's a resize event (only width/height changed), we ignore `bounds.origin`
	// because it contains wrong values.
	if is_resize {
		guard.data.bounds = Bounds{ origin: guard.data.bounds.origin, size: logical.size }
	} else {
		guard.data.bounds = logical
	}
	drop_owned(guard)
	gpu_size := query_render_extent(&owner.state.get().host, &owner.connection, owner.window_id)!
	renderers := renderer_for(owner)
	if renderers.len > 0 {
		owner.state.get().host.renderer_update(&renderers[0].get().native, RendererUpdate{ kind: .drawable_size, size: gpu_size })
	}
	drop_owned(renderers)
	mut state := owner.state.get().borrow_mut()
	size := state.data.content_size()
	scale := state.data.scale_factor
	counter_id := state.data.counter_id
	last_counter := state.data.last_sync_counter
	state.data.last_sync_counter = none
	drop_owned(state)
	if value := last_counter {
		check_reply(&owner.state.get().host, &owner.connection, 'X11 sync SetCounter failed.', XRequest{ kind: .sync_set_counter, counter: counter_id, counter_value: value })!
	}
	notify_callback(owner, .resize, CallbackEvent{ kind: .resize, size: size, scale_factor: scale })
	if !is_resize { notify_callback(owner, .moved, CallbackEvent{ kind: .moved }) }
}

pub fn (owner &WindowPtr) set_sync_counter(value SyncValue) {
	mut state := owner.state.get().borrow_mut()
	state.data.last_sync_counter = value
	drop_owned(state)
}

pub fn (owner &WindowPtr) update_transparency() {
	state := owner.state.get().borrow_mut()
	transparent := state.data.is_transparent()
	drop_owned(state)
	renderers := renderer_for(owner)
	if renderers.len > 0 {
		owner.state.get().host.renderer_update(&renderers[0].get().native, RendererUpdate{ kind: .transparency, enabled: transparent })
	}
	drop_owned(renderers)
}
