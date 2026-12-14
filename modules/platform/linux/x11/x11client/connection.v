// SPDX-License-Identifier: Apache-2.0
module x11client

import encoding.utf8

pub fn attach(loop_handle Native, common Native, environment &GraphicalEnvironment, host Host) !Connection {
	if environment.x11_display.len == 0 || environment.x11_display[0].len == 0 {
		return error('DISPLAY is not set')
	}
	display := environment.x11_display[0].clone()
	if !utf8.validate_str(display) { return error('DISPLAY is not valid UTF-8') }
	if display.contains('\x00') { return error('X display name contains a NUL byte') }
	connected := query(&host, Request{ op: .connect, texts: [display.clone()] }) or {
		debug_display := query(&host, Request{ op: .rust_debug_string, texts: [display.clone()] }) or { panic('missing Rust string Debug adapter: ' + err.msg()) }
		if debug_display.texts.len != 1 {
			panic('Rust string Debug adapter must return one string')
		}
		return error('failed to connect to X server ' + debug_display.texts[0] + ': ' + err.msg())
	}
	if connected.handles.len != 1 || connected.ids.len == 0 {
		return error('XCB connect adapter must return one retained connection and root index')
	}
	connection := clone_native(&connected.handles[0])
	for extension in ['XKEYBOARD', 'RANDR', 'RENDER', 'XInputExtension'] {
		effect(&host, Request{ op: .prefetch_extension, handles: [clone_native(&connection)], texts: [extension.clone()] })!
	}
	version := query_context(&host, Request{
		op:      .query_xinput
		handles: [clone_native(&connection)]
		ids:     [
			u64(2),
			4,
		]
	}, 'XInput XiQueryVersion failed')!
	if version.major < 2 { return error('XInput version >= 2 required.') }
	gestures := version.major > 2 || (version.major == 2 && version.minor >= 4)
	host.log(.info, 'XInput version: ' + version.major.str() + '.' + version.minor.str() + ', gesture support: ' + gestures.str())
	pointer_states := current_pointer_device_states(&connection, &host, &map[u16]PointerDeviceState{})
	atom_reply := query_context(&host, Request{ op: .atoms, handles: [clone_native(&connection)] }, 'Failed to get XCB atoms')!
	setup := query(&host, Request{ op: .setup, handles: [clone_native(&connection)] })!
	root_index := int(connected.ids[0])
	if setup.screens.len == 0 || root_index < 0 || root_index >= setup.screens.len {
		return error('invalid XCB root index')
	}
	root := setup.screens[0].root
	compositor := check_compositor_present(&connection, root, &host)
	gtk := check_gtk_frame_extents_supported(&connection, atom_reply.atoms, root, &host)
	host.log(.info, 'x11: compositor present: ' + compositor.str() + ', gtk_frame_extents_supported: ' + gtk.str())
	extension := query_context(&host, Request{
		op:      .xkb_extension
		handles: [clone_native(&connection)]
		ids:     [
			u64(1),
			0,
		]
	}, 'Failed to initialize XKB extension')!
	if !extension.bool_value { return error('X server does not support XKB') }
	effect_context(&host, Request{
		op:      .xkb_select_events
		handles: [clone_native(&connection)]
		ids:     [
			u64(0x100),
			0,
			7,
			255,
			255,
		]
	}, 'Failed to select XKB events')!
	context := acquire(&host, Request{ op: .new_xkb_context })!
	device := query(&host, Request{ op: .xkb_device_id, handles: [clone_native(&connection)] })!
	keymap := acquire(&host, Request{
		op:      .keymap_from_device
		handles: [
			clone_native(&context),
			clone_native(&connection),
		]
		ints:    [device.int_value]
	})!
	xkb := acquire(&host, Request{
		op:      .xkb_from_device
		handles: [
			clone_native(&keymap),
			clone_native(&connection),
		]
		ints:    [device.int_value]
	})!
	compose := query(&host, Request{ op: .compose_new, handles: [clone_native(&context)] }) or { Reply{} }
	layout := query(&host, Request{ op: .xkb_layout_name, handles: [clone_native(&xkb)] })!
	database := acquire_context(&host, Request{ op: .resource_database, handles: [clone_native(&connection)] }, 'Failed to create resource database')!
	scale := get_scale_factor(&connection, &database, root_index, &host)
	cursor_handle := acquire_context(&host, Request{
		op:      .cursor_handle_new
		handles: [
			clone_native(&connection),
			clone_native(&database),
		]
		ids:     [u64(root_index)]
	}, 'Failed to initialize cursor theme handler')!
	clipboard := acquire_context(&host, Request{ op: .clipboard_new, texts: [display.clone()] }, 'Failed to initialize clipboard')!
	gpu_hint := detect_compositor_gpu(&connection, setup.screens[root_index], &host)
	xim := query(&host, Request{ op: .xim_new, handles: [clone_native(&connection)], ids: [u64(root_index)] }) or { Reply{} }
	mut xim_handler := []Native{}
	if xim.handles.len > 0 {
		handler := acquire(&host, Request{ op: .xim_handler_new })!
		xim_handler << handler
	}
	gpu := acquire(&host, Request{ op: .gpu_context_new })!
	state := State{
		environment:              GraphicalEnvironment{ x11_display: environment.x11_display.clone(), wayland_display: environment.wayland_display.clone(), variables: environment.variables.clone(), opaque: environment.opaque.clone() }
		connection:               [clone_native(&connection)]
		loop_handle:              [clone_native(&loop_handle)]
		common:                   [clone_native(&common)]
		gpu_context:              [gpu]
		compositor_gpu:           gpu_hint.values.clone()
		xkb_context:              [context]
		xkb:                      [xkb]
		compose:                  compose.handles.clone()
		resource_database:        [database]
		cursor_handle:            [cursor_handle]
		clipboard:                [clipboard]
		xim_client:               xim.handles.clone()
		xim_handler:              xim_handler
		root_index:               root_index
		screens:                  setup.screens.clone()
		atoms:                    atom_reply.atoms
		xkb_device_id:            i32(device.int_value)
		scale_factor:             scale
		decorations_supported:    compositor && gtk
		supports_xinput_gestures: gestures
		last_click_ns:            host.now_ns()
		keyboard_layout:          if layout.texts.len > 0 { layout.texts[0].clone() } else { '' }
		pointers:                 pointer_states.values.clone()
	}
	client := new_client(state, clone_host(&host))
	mut result := Connection{ clients: [clone_client(&client)] }
	register_sources(&client) or {
		drop_connection(mut result)
		return err
	}
	logged_effect(&host, Request{ op: .flush, handles: [clone_native(&connection)] }, 'X11 flush')
	return result
}

pub fn register_sources(client &Client) ! {
	mut core := client.core.get()
	mut handles := []Native{}
	mut common := []Native{}
	rlock core.storage {
		handles = core.storage.states[0].connection.clone()
		handles << core.storage.states[0].loop_handle.clone()
		common = core.storage.states[0].common.clone()
	}
	readable := Callback{ keepers: core.host.keepers.clone(), kind: .x11_readable, client: downgrade_client(client), connection: handles[0].clone(), loop_handle: handles[1].clone() }
	token := acquire(&core.host, Request{ op: .register_source, handles: handles.clone(), callbacks: [readable], callback_kind: .x11_readable })!
	lock core.storage {
		core.storage.states[0].registrations << clone_native(&token)
	}
	portal := Callback{ keepers: core.host.keepers.clone(), kind: .portal, client: downgrade_client(client), connection: handles[0].clone(), loop_handle: handles[1].clone() }
	mut portal_handles := handles.clone()
	portal_handles << common.clone()
	portal_token := acquire(&core.host, Request{ op: .register_source, handles: portal_handles, callbacks: [portal], callback_kind: .portal })!
	lock core.storage {
		core.storage.states[0].registrations << clone_native(&portal_token)
	}
	after := Callback{ keepers: core.host.keepers.clone(), kind: .after_runnable, client: downgrade_client(client), connection: handles[0].clone(), loop_handle: handles[1].clone() }
	effect(&core.host, Request{ op: .common_after_runnable, handles: common.clone(), callbacks: [after] })!
}

pub fn callback_dispatch(callback &Callback, portal &PortalEvent, instant_ns u64) !TimerResult {
	clients := get_client(&callback.client)
	if clients.values.len == 0 { return TimerResult{ repeat: callback.kind != .refresh } }
	client := clone_client(&clients.values[0])
	if callback.kind == .portal {
		portal_event(&client, portal)
		return TimerResult{ repeat: true }
	}
	if callback.kind == .refresh {
		windows := get_window(&client, callback.window)
		core := client.core.get()
		if windows.values.len > 0 {
			logged_effect(&core.host, Request{
				op:         .window_refresh
				handles:    [clone_native(&windows.values[0])]
				bool_value: false
				ids:        [
					instant_ns,
					0,
				]
			}, 'X11 periodic refresh')
		}
		process_x11_events(&client, &callback.connection) or { core.host.log(.error, err.msg()) }
		mut next := instant_ns
		now := core.host.now_ns()
		for next < now { next += callback.rate_us * 1000 }
		return TimerResult{ repeat: true, next_ns: next }
	}
	if callback.kind == .after_runnable {
		core := client.core.get()
		process_x11_events(&client, &callback.connection) or { core.host.log(.error, err.msg()) }
		return TimerResult{ repeat: true }
	}
	process_x11_events(&client, &callback.connection)!
	return TimerResult{ repeat: true }
}

pub fn portal_event(client &Client, event &PortalEvent) {
	mut core := client.core.get()
	mut common := []Native{}
	mut windows := NativeList{}
	rlock core.storage {
		common = core.storage.states[0].common.clone()
		windows = clone_windows(&core.storage.states[0], &core.host)
	}
	match event.kind {
		.appearance {
			logged_effect(&core.host, Request{ op: .common_set_appearance, handles: common.clone(), texts: [event.text.clone()] }, 'portal appearance')
			for window in windows.values {
				logged_effect(&core.host, Request{ op: .window_set_appearance, handles: [clone_native(&window)], texts: [event.text.clone()] }, 'window appearance')
			}
		}
		.button_layout {
			parsed := query(&core.host, Request{ op: .parse_button_layout, texts: [event.text.clone()] }) or {
				core.host.log(.error, err.msg())
				Reply{ texts: ['linux_default'] }
			}
			logged_effect(&core.host, Request{ op: .common_set_button_layout, handles: common.clone(), texts: parsed.texts.clone() }, 'portal button layout')
			for window in windows.values {
				window_effect(&core.host, &window, .window_set_button_layout)
			}
		}
		.cursor_theme, .cursor_size, .text_scale {}
	}
}

pub fn has_windows(client &Client) bool {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].windows.len > 0
	}
}

pub fn graphical_environment(client &Client) GraphicalEnvironment {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].environment.clone()
	}
}

pub fn compositor_name(_ &Client) string { return 'X11' }

pub fn with_common(client &Client, callback fn (&Native, &Host) !Reply) !Reply {
	mut core := client.core.get()
	mut common := []Native{}
	rlock core.storage {
		common = core.storage.states[0].common.clone()
	}
	common_owner := common[0].clone()
	return callback(&common_owner, &core.host)
}

pub fn keyboard_layout(client &Client) string {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].keyboard_layout.clone()
	}
}

pub fn displays(client &Client) NativeList {
	mut core := client.core.get()
	mut values := []Native{}
	rlock core.storage {
		s := &core.storage.states[0]
		for index, _ in s.screens {
			display := acquire(&core.host, Request{ op: .display_new, handles: s.connection.clone(), ids: [u64(index)], float_value: s.scale_factor }) or { continue }
			values << display
		}
	}
	return NativeList{ values: values }
}

pub fn primary_display(client &Client) NativeList {
	mut core := client.core.get()
	rlock core.storage {
		s := &core.storage.states[0]
		display := acquire(&core.host, Request{ op: .display_new, handles: s.connection.clone(), ids: [u64(s.root_index)], float_value: s.scale_factor }) or {
			core.host.log(.error, err.msg())
			return NativeList{}
		}
		return NativeList{ values: [display] }
	}
}

pub fn is_screen_capture_supported(_ &Client) bool { return true }

pub fn screen_capture_sources(client &Client) !Native {
	mut core := client.core.get()
	rlock core.storage {
		return acquire(&core.host, Request{ op: .screen_capture_sources, handles: core.storage.states[0].common.clone() })
	}
}
