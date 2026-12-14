// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn open_window(client &Client, handle u64, params WindowParams) !Native {
	mut core := client.core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		mut parent := []Native{}
		if focus := s.keyboard_focus {
			if focus in s.windows { parent << s.windows[focus].window.clone() }
		}
		id := acquire_context(&core.host, Request{ op: .generate_id, handles: s.connection.clone(), ints: [i64(NativeKind.window)] }, 'X11: Failed to generate window ID')!
		appearance := query(&core.host, Request{ op: .common_snapshot, handles: s.common.clone() })!
		rgba := query(&core.host, Request{
			op:      .resource_string
			handles: s.resource_database.clone()
			texts:   [
				'Xft.rgba',
				'Xft.Rgba',
			]
		}) or { Reply{} }
		bgr := rgba.texts.len > 0 && rgba.texts[0].to_lower() == 'bgr'
		mut handles := s.connection.clone()
		handles << s.common.clone()
		handles << s.gpu_context.clone()
		handles << s.compositor_gpu.clone()
		handles << parent.clone()
		handles << clone_native(&id)
		s.compositor_gpu.clear()
		window := acquire(&core.host, Request{
			op:          .new_window
			handles:     handles
			ids:         [
				handle,
				id.id,
				u64(s.root_index),
			]
			ints:        [i64(int(s.decorations_supported)), i64(int(s.supports_xinput_gestures)),
				i64(int(bgr))]
			float_value: s.scale_factor
			texts:       appearance.texts.clone()
			params:      params.clone()
			atoms:       s.atoms
			clients:     [downgrade_client(client)]
		})!
		logged_effect(&core.host, Request{
			op:      .property32
			handles: s.connection.clone()
			ids:     [
				id.id,
				u64(s.atoms.xdnd_aware),
				u64(s.atoms.xa_atom),
				5,
			]
		}, 'Failed to set XdndAware property')
		logged_effect(&core.host, connection_request(s, .flush), 'X11 flush')
		s.windows[u32(id.id)] = WindowRef{ window: clone_native(&window) }
		s.window_history << id.id
		s.window_operations << i64(1)
		return clone_native(&window)
	}
}

pub fn drop_window(pointer &WeakClient, id u32) {
	clients := get_client(pointer)
	if clients.values.len == 0 { return }
	mut core := clients.values[0].core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		if id in s.windows {
			w := s.windows[id].clone()
			s.windows.delete(id)
			s.window_history << u64(id)
			s.window_operations << i64(2)
			if w.refresh_state.kind == .periodic {
				for token in w.refresh_state.token { remove_registration(s, &core.host, &token) }
			}
		}
		if value := s.mouse_focus {
			if value == id { s.mouse_focus = none }
		}
		if value := s.keyboard_focus {
			if value == id { s.keyboard_focus = none }
		}
		if value := s.cursor_hidden_window {
			if value == id { s.cursor_hidden_window = none }
		}
		s.cursor_styles.delete(id)
	}
}

pub fn set_cursor_style(client &Client, style CursorStyle) {
	mut core := client.core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		focus := s.mouse_focus or { return }
		previous := if focus in s.cursor_styles {
			s.cursor_styles[focus]
		} else {
			CursorStyle.arrow
		}
		mut blocked := false
		if focus in s.windows {
			w := s.windows[focus].window.clone()
			blocked = snapshot(&core.host, &w).blocked
		}
		if previous == style || blocked { return }
		s.cursor_styles[focus] = style
		if hidden := s.cursor_hidden_window {
			if hidden == focus { return }
		}
		cursor := get_cursor_icon(mut s, style, &core.host)
		if cursor.values.len == 0 { return }
		set_native_cursor(s, focus, &cursor.values[0], &core.host, 'Failed to set cursor style')
	}
}

pub fn hide_cursor_until_mouse_moves(client &Client) {
	mut core := client.core.get()
	lock core.storage {
		state_hide_cursor_until_mouse_moves(mut core.storage.states[0], &core.host)
	}
}

pub fn is_cursor_visible(client &Client) bool {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].cursor_hidden_window == none
	}
}

pub fn open_uri(client &Client, uri string) {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		logged_effect(&core.host, Request{ op: .open_uri, handles: s.common.clone(), texts: [uri], environment: s.environment.clone() }, 'open URI')
	}
}

pub fn reveal_path(client &Client, path string) {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		logged_effect(&core.host, Request{ op: .reveal_path, handles: s.common.clone(), texts: [path], environment: s.environment.clone() }, 'reveal path')
	}
}

pub fn write_to_primary(client &Client, item ClipboardItem) {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		logged_debug_effect(&core.host, Request{
			op:         .clipboard_set
			handles:    s.clipboard.clone()
			texts:      [if item.text.len > 0 {
				item.text[0].clone()
			} else {
				''
			}]
			bool_value: true
		}, 'X11 Failed to write to clipboard (primary)')
	}
}

pub fn write_to_clipboard(client &Client, item ClipboardItem) {
	mut core := client.core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		logged_debug_effect(&core.host, Request{
			op:         .clipboard_set
			handles:    s.clipboard.clone()
			texts:      [if item.text.len > 0 {
				item.text[0].clone()
			} else {
				''
			}]
			bool_value: false
		}, 'X11: Failed to write to clipboard (clipboard)')
		s.clipboard_item = [item.clone()]
	}
}

pub fn read_from_primary(client &Client) ClipboardItems {
	mut core := client.core.get()
	rlock core.storage {
		r := query(&core.host, Request{ op: .clipboard_get, handles: core.storage.states[0].clipboard.clone(), bool_value: true }) or {
			core.host.log(.debug, 'X11: Failed to read from clipboard (primary): ' + err.msg())
			return ClipboardItems{}
		}
		return ClipboardItems{ values: r.clipboard.clone() }
	}
}

pub fn read_from_clipboard(client &Client) ClipboardItems {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		owner := query(&core.host, Request{ op: .clipboard_is_owner, handles: s.clipboard.clone() }) or { Reply{} }
		if owner.bool_value { return ClipboardItems{ values: s.clipboard_item.clone() } }
		r := query(&core.host, Request{ op: .clipboard_get, handles: s.clipboard.clone() }) or {
			core.host.log(.debug, 'X11: Failed to read from clipboard (clipboard): ' + err.msg())
			return ClipboardItems{}
		}
		return ClipboardItems{ values: r.clipboard.clone() }
	}
}

pub fn active_window(client &Client) ?u64 {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		id := s.keyboard_focus or { return none }
		if id in s.windows {
			w := s.windows[id].clone()
			return window_ref_handle(&w, &core.host)
		}
		return none
	}
}

pub struct Handles implements Owned {
pub:
	values []u64
	valid  bool
}

pub fn window_stack(client &Client) Handles {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		r := query(&core.host, Request{
			op:      .get_property
			handles: s.connection.clone()
			ids:     [
				u64(s.screens[s.root_index].root),
				u64(s.atoms.net_client_list_stacking),
				33,
				0,
				4294967295,
			]
		}) or { return Handles{} }
		mut handles := []u64{}
		for i := (r.bytes.len / 4 - 1) * 4; i >= 0; i -= 4 {
			id := native_u32(&r.bytes, i)
			if id in s.windows {
				window := s.windows[id].clone()
				handles << window_ref_handle(&window, &core.host)
			}
		}
		return Handles{ values: handles, valid: true }
	}
}

pub fn window_identifier(client &Client) ReadyIdentifier {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		if id := s.keyboard_focus {
			if id in s.windows { return ReadyIdentifier{ xid: u64(id) } }
		}
		return ReadyIdentifier{}
	}
}

pub fn update_refresh_loop(client &Client, id u32) {
	mut core := client.core.get()
	lock core.storage {
		mut s := &core.storage.states[0]
		if id !in s.windows { return }
		mut w := s.windows[id].clone()
		visible := window_ref_visibility(&w) == .visible
		if !visible {
			if w.refresh_state.kind == .periodic {
				for token in w.refresh_state.token { remove_registration(s, &core.host, &token) }
				w.refresh_state = RefreshState{ kind: .hidden, rate_us: w.refresh_state.rate_us }
				s.windows[id] = w.clone()
			}
			return
		}
		if w.refresh_state.kind == .periodic { return }
		mut rate := w.refresh_state.rate_us
		if w.refresh_state.kind == .absent {
			resources := query(&core.host, Request{ op: .randr_resources, handles: s.connection.clone(), ids: [u64(id)] }) or {
				core.host.log(.error, 'Failed to get screen resources: ' + err.msg())
				return
			}
			mut selected := ?ModeInfo(none)
			for crtc in resources.ids {
				cookie := crtc_request(&s.connection[0], u32(crtc), &core.host) or { continue }
				info := crtc_reply(&cookie, &core.host) or { continue }
				for mode in resources.modes {
					if mode.id == info.mode {
						selected = mode
						break
					}
				}
				if selected != none { break }
			}
			if mode := selected {
				rate = mode_refresh_rate_logged(mode, &core.host)
			} else {
				core.host.log(.error, 'Failed to get screen mode info from xrandr, defaulting to 60hz refresh rate.')
				rate = 1_000_000 / 60
			}
		}
		token := start_refresh_loop(s, client, id, rate, &core.host)
		if id !in s.windows { return }
		mut current := s.windows[id].clone()
		current.refresh_state = RefreshState{ kind: .periodic, rate_us: rate, token: [token] }
		s.windows[id] = current.clone()
	}
}

pub fn start_refresh_loop(state &State, client &Client, id u32, rate u64, h &Host) Native {
	mut handles := state.loop_handle.clone()
	handles << state.connection.clone()
	callback := Callback{ keepers: h.keepers.clone(), kind: .refresh, client: downgrade_client(client), connection: clone_native(&state.connection[0]), loop_handle: clone_native(&state.loop_handle[0]), window: id, rate_us: rate }
	return acquire(h, Request{ op: .register_source, handles: handles, callbacks: [callback], callback_kind: .refresh }) or { panic('Failed to initialize window refresh timer: ' + err.msg()) }
}

pub fn handle_visibility_changed(client &Client, id u32) {
	update_refresh_loop(client, id)
	mut core := client.core.get()
	mut windows := NativeList{}
	mut visibility := WindowVisibility.hidden
	rlock core.storage {
		s := &core.storage.states[0]
		if id !in s.windows { return }
		w := s.windows[id].clone()
		visibility = window_ref_visibility(&w)
		windows = NativeList{ values: [clone_native(&w.window)] }
	}
	logged_effect(&core.host, Request{ op: .window_set_visibility, handles: windows.values.clone(), visibility: visibility }, 'window visibility')
}
