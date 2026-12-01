// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn detect_compositor_gpu(connection &Native, screen Screen, h &Host) NativeList {
	ext := query(h, Request{ op: .extension_present, handles: [clone_native(connection)], texts: ['DRI3'] }) or { return NativeList{} }
	if !ext.bool_value { return NativeList{} }
	fd := acquire(h, Request{
		op:      .dri3_open
		handles: [clone_native(connection)]
		ids:     [
			u64(screen.root),
			0,
		]
	}) or { return NativeList{} }
	metadata := query(h, Request{ op: .fd_metadata, handles: [clone_native(&fd)], texts: ['/proc/self/fd/' + fd.id.str()] }) or { return NativeList{} }
	hint := acquire(h, Request{ op: .compositor_gpu_hint, ids: metadata.ids.clone() }) or { return NativeList{} }
	return NativeList{ values: [hint] }
}

pub fn check_compositor_present(connection &Native, root u32, h &Host) bool {
	first_name := '_NET_WM_CM_S' + root.str()
	first := query(h, Request{ op: .intern_atom, handles: [clone_native(connection)], texts: [first_name.clone()] }) or {
		h.log(.debug, 'Failed to intern ' + first_name + ': ' + err.msg())
		Reply{}
	}
	mut method1 := false
	if first.ids.len > 0 && first.ids[0] != 0 {
		owner := query(h, Request{ op: .selection_owner, handles: [clone_native(connection)], ids: first.ids.clone() }) or {
			h.log(.debug, 'Failed to get ' + first_name + ' owner: ' + err.msg())
			Reply{}
		}
		method1 = owner.ids.len > 0 && owner.ids[0] != 0
	}
	second := query(h, Request{ op: .intern_atom, handles: [clone_native(connection)], texts: ['_NET_WM_CM_OWNER'] }) or {
		h.log(.debug, 'Failed to intern _NET_WM_CM_OWNER: ' + err.msg())
		return false
	}
	if second.ids.len == 0 || second.ids[0] == 0 { return false }
	second_property := query(h, Request{
		op:      .get_property
		handles: [clone_native(connection)]
		ids:     [
			u64(root),
			second.ids[0],
			33,
			0,
			1,
		]
	}) or { Reply{} }
	method2 := second_property.int_value > 0
	third := query(h, Request{ op: .intern_atom, handles: [clone_native(connection)], texts: ['_NET_SUPPORTING_WM_CHECK'] }) or {
		h.log(.debug, 'Failed to intern _NET_SUPPORTING_WM_CHECK: ' + err.msg())
		return false
	}
	if third.ids.len == 0 || third.ids[0] == 0 { return false }
	third_property := query(h, Request{
		op:      .get_property
		handles: [clone_native(connection)]
		ids:     [
			u64(root),
			third.ids[0],
			33,
			0,
			1,
		]
	}) or { Reply{} }
	method3 := third_property.int_value > 0
	h.log(.debug, 'Compositor detection: _NET_WM_CM_S?=' + method1.str() + ', _NET_WM_CM_OWNER=' + method2.str() + ', _NET_SUPPORTING_WM_CHECK=' + method3.str())
	return method1 || method2 || method3
}

fn native_u32(bytes &[]u8, index int) u32 {
	$if little_endian {
		return u32(bytes[index]) | u32(bytes[index + 1]) << 8 | u32(bytes[index + 2]) << 16 | u32(bytes[index + 3]) << 24
	}
	return u32(bytes[index]) << 24 | u32(bytes[index + 1]) << 16 | u32(bytes[index + 2]) << 8 | u32(bytes[index + 3])
}

pub fn check_gtk_frame_extents_supported(connection &Native, atoms Atoms, root u32, h &Host) bool {
	r := query(h, Request{
		op:      .get_property
		handles: [clone_native(connection)]
		ids:     [
			u64(root),
			u64(atoms.net_supported),
			4,
			0,
			1024,
		]
	}) or {
		h.log(.debug, 'Failed to get _NET_SUPPORTED: ' + err.msg())
		return false
	}
	for i := 0; i + 4 <= r.bytes.len; i += 4 {
		if native_u32(&r.bytes, i) == atoms.gtk_frame_extents { return true }
	}
	return false
}

pub fn xdnd_is_atom_supported(atom u32, atoms Atoms) bool {
	return atom == atoms.text || atom == atoms.string_atom || atom == atoms.utf8_string || atom == atoms.text_plain || atom == atoms.text_plain_utf8 || atom == atoms.text_uri_list
}

pub fn xdnd_get_supported_atom(connection &Native, atoms Atoms, target u32, h &Host) u32 {
	r := query(h, Request{
		op:      .get_property
		handles: [clone_native(connection)]
		ids:     [
			u64(target),
			u64(atoms.xdnd_type_list),
			0,
			0,
			1024,
		]
	}) or {
		h.log(.warn, 'Failed to get XDnD supported atoms: ' + err.msg())
		return 0
	}
	if r.format != 32 { return 0 }
	for i := 0; i + 4 <= r.bytes.len; i += 4 {
		atom := native_u32(&r.bytes, i)
		if xdnd_is_atom_supported(atom, atoms) { return atom }
	}
	return 0
}

pub fn xdnd_send_finished(connection &Native, atoms Atoms, source u32, target u32, h &Host) {
	logged_effect(h, Request{
		op:      .send_event
		handles: [clone_native(connection)]
		event:   Event{
			kind:         .client_message
			window:       target
			message_type: atoms.xdnd_finished
			data:         [
				source,
				u32(1),
				atoms.xdnd_action_copy,
				u32(0),
				u32(0),
			]!
		}
		ids:     [u64(target), 0, 32]
	}, 'Failed to send XDnD finished event')
	logged_effect(h, Request{ op: .flush, handles: [clone_native(connection)] }, 'X11 flush')
}

pub fn xdnd_send_status(connection &Native, atoms Atoms, source u32, target u32, action u32, h &Host) {
	logged_effect(h, Request{
		op:      .send_event
		handles: [clone_native(connection)]
		event:   Event{
			kind:         .client_message
			window:       target
			message_type: atoms.xdnd_status
			data:         [
				source,
				u32(1),
				u32(0),
				u32(0),
				action,
			]!
		}
		ids:     [u64(target), 0, 32]
	}, 'Failed to send XDnD status event')
	logged_effect(h, Request{ op: .flush, handles: [clone_native(connection)] }, 'X11 flush')
}

pub fn create_invisible_cursor(connection &Native, h &Host) !Native {
	pixmap := acquire(h, Request{ op: .generate_id, handles: [clone_native(connection)], ints: [i64(NativeKind.pixmap)] })!
	setup := query(h, Request{ op: .setup, handles: [clone_native(connection)] })!
	if setup.screens.len == 0 { return error('X11 setup has no screens') }
	effect(h, Request{
		op:      .create_pixmap
		handles: [clone_native(connection), clone_native(&pixmap)]
		ids:     [
			1,
			u64(setup.screens[0].root),
			1,
			1,
		]
	})!
	cursor := acquire(h, Request{ op: .generate_id, handles: [clone_native(connection)], ints: [i64(NativeKind.cursor)] })!
	effect(h, Request{
		op:      .create_cursor
		handles: [clone_native(connection), clone_native(&cursor), clone_native(&pixmap)]
		ids:     [u64(0), 0, 0, 0, 0, 0, 0, 0]
	})!
	effect(h, Request{ op: .free_pixmap, handles: [clone_native(connection), clone_native(&pixmap)] })!
	logged_effect(h, Request{ op: .flush, handles: [clone_native(connection)] }, 'X11 flush')
	return clone_native(&cursor)
}

pub fn get_cursor_icon(mut state State, style CursorStyle, h &Host) NativeList {
	key := int(style)
	cursor_owners := append_owners(&state.connection, &state.cursor_handle)
	if key in state.cursor_cache {
		return NativeList{ values: state.cursor_cache[key].values.clone() }
	}
	names := query(h, Request{ op: .cursor_names, ints: [i64(int(style))] }) or { panic(err.msg()) }
	mut found := []Native{}
	mut errors := ''
	for name in names.texts {
		result := query(h, Request{ op: .load_cursor, handles: cursor_owners.values.clone(), texts: [name.clone()] }) or {
			errors += err.msg() + '\n'
			continue
		}
		if result.handles.len > 0 && result.handles[0].id != 0 {
			found << clone_native(&result.handles[0])
			break
		}
	}
	if found.len == 0 {
		// Preserve the source's intentionally counterintuitive empty-error branch.
		description := if errors.len == 0 {
			'errors while loading cursor icons ' + cursor_names_debug(&names.texts, h) + ':\n' + errors
		} else {
			'did not find cursor icons ' + cursor_names_debug(&names.texts, h)
		}
		result := query(h, Request{ op: .load_cursor, handles: cursor_owners.values.clone(), texts: ['left_ptr'] }) or {
			cursor_warning(h, "X11: error loading default cursor fallback 'left_ptr': " + err.msg() + ': ' + description)
			Reply{}
		}
		if result.handles.len > 0 {
			cursor_warning(h, "X11: error loading cursor icon, falling back on default icon 'left_ptr': " + description)
			found << clone_native(&result.handles[0])
		}
	}
	state.cursor_cache[key] = CursorEntry{ values: found.clone() }
	return NativeList{ values: found }
}

pub fn get_or_create_invisible_cursor(mut state State, h &Host) NativeList {
	if state.invisible_cursor.len > 0 {
		return NativeList{ values: state.invisible_cursor.clone() }
	}
	cursor := create_invisible_cursor(&state.connection[0], h) or {
		h.log(.error, 'X11: error while creating invisible cursor: ' + err.msg())
		return NativeList{}
	}
	state.invisible_cursor = [clone_native(&cursor)]
	return NativeList{ values: [cursor] }
}

pub fn state_hide_cursor_until_mouse_moves(mut state State, h &Host) {
	if state.cursor_hidden_window != none { return }
	window := state.mouse_focus or { return }
	cursor := get_or_create_invisible_cursor(mut state, h)
	if cursor.values.len == 0 { return }
	set_native_cursor(state, window, &cursor.values[0], h, 'Failed to hide cursor')
	state.cursor_hidden_window = window
}

pub fn restore_cursor_after_hide(mut state State, h &Host) {
	window := state.cursor_hidden_window or { return }
	state.cursor_hidden_window = none
	style := if window in state.cursor_styles {
		state.cursor_styles[window]
	} else {
		CursorStyle.arrow
	}
	cursor := get_cursor_icon(mut state, style, h)
	if cursor.values.len == 0 {
		h.log(.warn, 'X11: no cursor icon available to restore ' + cursor_style_debug(style) + ' after hide; cursor may stay invisible')
		return
	}
	set_native_cursor(state, window, &cursor.values[0], h, 'Failed to restore cursor style after hide')
}

fn set_native_cursor(state &State, window u32, cursor &Native, h &Host, message string) {
	mut handles := state.connection.clone()
	handles << clone_native(cursor)
	logged_effect(h, Request{ op: .change_cursor, handles: handles, ids: [u64(window)] }, message)
	logged_effect(h, connection_request(state, .flush), 'X11 flush')
}

fn cursor_warning(h &Host, text string) {
	effect(h, Request{ op: .log_cursor_warning, texts: [text] }) or { h.log(.error, err.msg()) }
}
