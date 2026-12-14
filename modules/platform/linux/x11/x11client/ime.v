// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn has_xim(s &State) bool { return s.xim_client.len > 0 && s.xim_handler.len > 0 }

pub fn take_xim(mut s State, h &Host) XimPair {
	if s.xim_client.len == 0 {
		h.log(.error, 'bug: XIM connection not set')
		return XimPair{}
	}
	if s.xim_handler.len == 0 {
		h.log(.error, 'bug: XIM handler not set')
		return XimPair{}
	}
	pair := XimPair{ client: s.xim_client.clone(), handler: s.xim_handler.clone(), handler_window: s.xim_handler_window, im_id: s.xim_im_id, ic_id: s.xim_ic_id, connected: s.xim_connected }
	s.xim_client.clear()
	s.xim_handler.clear()
	return pair
}

pub fn restore_xim(mut s State, pair XimPair) {
	s.xim_client = pair.client.clone()
	s.xim_handler = pair.handler.clone()
	s.xim_handler_window = pair.handler_window
	s.xim_im_id = pair.im_id
	s.xim_ic_id = pair.ic_id
	s.xim_connected = pair.connected
}

fn xim_handles(pair &XimPair) NativeList { return append_owners(&pair.client, &pair.handler) }

fn xim_attributes(pair &XimPair, area &[]Bounds, op NativeOp, report_errors bool, h &Host) {
	mut ints := []i64{}
	mut names := ['PREEDIT_CALLBACKS', 'ClientWindow', 'FocusWindow']
	if area.len > 0 {
		p := spot(area[0])
		ints = [p[0], p[1]]
		names << ['PreeditAttributes', 'SpotLocation']
	}
	handles := xim_handles(pair)
	request := Request{
		op:      op
		handles: handles.values.clone()
		ids:     [
			u64(pair.im_id),
			u64(pair.ic_id),
			u64(pair.handler_window),
		]
		ints:    ints
		texts:   names
	}
	effect(h, request) or { if report_errors { h.log(.error, 'X11 IME attributes: ' + err.msg()) } }
}

pub fn update_ime_position(pointer &WeakClient, bounds Bounds) {
	clients := get_client(pointer)
	if clients.values.len == 0 { return }
	mut core := clients.values[0].core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		if s.composing || s.xim_client.len == 0 { return }
		if s.xim_handler.len == 0 {
			core.host.log(.error, 'bug: xim handler not set')
			return
		}
		pair := take_xim(mut s, &core.host)
		if pair.client.len == 0 { return }
		scaled := Bounds{ origin: Point{ x: bounds.origin.x * s.scale_factor, y: bounds.origin.y * s.scale_factor }, width: bounds.width * s.scale_factor, height: bounds.height * s.scale_factor }
		xim_attributes(&pair, &[scaled], .xim_set_ic, true, &core.host)
		restore_xim(mut s, pair)
	}
}

pub fn enable_ime(client &Client) {
	mut core := client.core.get()
	mut pair := XimPair{}
	mut focused := ?u32(none)
	lock core.storage {
		mut s := &core.storage.states[0]
		if !has_xim(s) { return }
		pair = take_xim(mut s, &core.host)
		if id := s.keyboard_focus { focused = id }
	}
	if pair.client.len == 0 { return }
	mut areas := []Bounds{}
	if id := focused {
		windows := get_window(client, id)
		if windows.values.len == 0 {
			core.host.log(.error, 'Failed to get window for IME positioning')
			lock core.storage {
				restore_xim(mut core.storage.states[0], pair)
			}
			return
		}
		window_snapshot := snapshot(&core.host, &windows.values[0])
		areas = window_snapshot.ime_area.clone()
	}
	xim_attributes(&pair, &areas, .xim_create_ic, false, &core.host)
	lock core.storage {
		restore_xim(mut core.storage.states[0], pair)
	}
}

pub fn reset_ime(client &Client) {
	mut core := client.core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		s.composing = false
		if s.xim_client.len == 0 { return }
		if s.xim_handler.len == 0 {
			core.host.log(.error, 'bug: xim handler not set in reset_ime')
			return
		}
		pair := take_xim(mut s, &core.host)
		handles := xim_handles(&pair)
		effect(&core.host, Request{
			op:      .xim_reset_ic
			handles: handles.values.clone()
			ids:     [
				u64(pair.im_id),
				u64(pair.ic_id),
			]
		}) or {}
		restore_xim(mut s, pair)
	}
}

pub fn handle_xim_callback_event(client &Client, event XimCallback) {
	match event.kind {
		.x_event { handle_event(client, event.event.clone()) }
		.commit { xim_handle_commit(client, event.window, event.text.clone()) }
		.preedit { xim_handle_preedit(client, event.window, event.text.clone()) }
	}
}

pub fn xim_handle_event(client &Client, event Event) bool {
	if event.kind != .key_press && event.kind != .key_release {
		return handle_event(client, event.clone())
	}
	mut core := client.core.get()
	mut pair := XimPair{}
	lock core.storage {
		mut s := &core.storage.states[0]
		key := query(&core.host, Request{ op: .keystroke, handles: s.xkb.clone(), ids: [u64(event.detail)], input: Input{ modifiers: s.modifiers } }) or { panic(err.msg()) }
		s.pre_key_char_down = [key.key.clone()]
		pair = take_xim(mut s, &core.host)
	}
	if pair.client.len == 0 { return false }
	pair.handler_window = event.window
	handles := xim_handles(&pair)
	logged_effect(&core.host, Request{ op: .xim_set_window, handles: pair.handler.clone(), ids: [u64(event.window)] }, 'set XIM window')
	logged_effect(&core.host, Request{
		op:      .xim_forward
		handles: handles.values.clone()
		ids:     [
			u64(pair.im_id),
			u64(pair.ic_id),
			0,
		]
		event:   event.clone()
	}, 'X11: Failed to forward XIM event')
	lock core.storage {
		restore_xim(mut core.storage.states[0], pair)
	}
	return true
}

pub fn xim_handle_commit(client &Client, id u32, text string) bool {
	windows := get_window(client, id)
	mut core := client.core.get()
	if windows.values.len == 0 {
		core.host.log(.error, 'bug: Failed to get window for XIM commit')
		return false
	}
	lock core.storage {
		core.storage.states[0].composing = false
	}
	window_text(&core.host, &windows.values[0], .window_ime_commit, text)
	return true
}

pub fn xim_handle_preedit(client &Client, id u32, text string) bool {
	windows := get_window(client, id)
	mut core := client.core.get()
	if windows.values.len == 0 {
		core.host.log(.error, 'bug: Failed to get window for XIM preedit')
		return false
	}
	mut pair := XimPair{}
	lock core.storage {
		mut s := &core.storage.states[0]
		pair = take_xim(mut s, &core.host)
		if pair.client.len == 0 { return false }
		s.composing = text.len > 0
	}
	window_text(&core.host, &windows.values[0], .window_ime_preedit, text)
	window_snapshot := snapshot(&core.host, &windows.values[0])
	if window_snapshot.ime_area.len > 0 {
		xim_attributes(&pair, &window_snapshot.ime_area, .xim_set_ic, false, &core.host)
	}
	lock core.storage {
		restore_xim(mut core.storage.states[0], pair)
	}
	return true
}

pub fn handle_keyboard_layout_change(client &Client) {
	mut core := client.core.get()
	mut common := []Native{}
	mut callbacks := []Native{}
	lock core.storage {
		mut s := &core.storage.states[0]
		layout := query(&core.host, Request{ op: .xkb_layout_name, handles: s.xkb.clone() }) or { panic(err.msg()) }
		name := if layout.texts.len > 0 { layout.texts[0].clone() } else { '' }
		if s.keyboard_layout == name { return }
		s.keyboard_layout = name.clone()
		common = s.common.clone()
		reply := query(&core.host, Request{ op: .common_take_layout_callback, handles: common.clone() }) or {
			core.host.log(.error, err.msg())
			return
		}
		callbacks = reply.handles.clone()
	}
	if callbacks.len == 0 { return }
	logged_effect(&core.host, Request{ op: .invoke_callback, handles: callbacks.clone() }, 'keyboard layout callback')
	// The source restores the captured callback even when a callback re-enters and replaces it.
	common << callbacks.clone()
	logged_effect(&core.host, Request{ op: .common_restore_layout_callback, handles: common.clone() }, 'restore keyboard layout callback')
}
