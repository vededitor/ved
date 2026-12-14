// SPDX-License-Identifier: Apache-2.0
module waylandclient

struct GlobalSpec {
	kind     NativeKind
	name     string
	min      u32
	max      u32
	required string
}

pub fn globals_new(adverts &[]GlobalAdvert, seat &Native, queue &Native, executor &Native, ping &Native, host &Host) !Globals {
	specs := [
		GlobalSpec{ kind: .activation, name: 'xdg_activation_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .compositor, name: 'wl_compositor', min: 3, max: 6, required: 'Wayland compositor does not provide a compatible wl_compositor' },
		GlobalSpec{ kind: .cursor_shape_manager, name: 'wp_cursor_shape_manager_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .data_device_manager, name: 'wl_data_device_manager', min: 3, max: 3 },
		GlobalSpec{ kind: .primary_manager, name: 'zwp_primary_selection_device_manager_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .shm, name: 'wl_shm', min: 1, max: 1, required: 'Wayland compositor does not provide wl_shm' },
		GlobalSpec{ kind: .wm_base, name: 'xdg_wm_base', min: 1, max: 6, required: 'Wayland compositor does not provide xdg_wm_base' },
		GlobalSpec{ kind: .viewporter, name: 'wp_viewporter', min: 1, max: 1 },
		GlobalSpec{ kind: .fractional_manager, name: 'wp_fractional_scale_manager_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .decoration_manager, name: 'zxdg_decoration_manager_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .layer_shell, name: 'zwlr_layer_shell_v1', min: 1, max: 5 },
		GlobalSpec{ kind: .blur_manager, name: 'org_kde_kwin_blur_manager', min: 1, max: 1 },
		GlobalSpec{ kind: .background_effects_manager, name: 'ext_background_effect_manager_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .text_input_manager, name: 'zwp_text_input_manager_v3', min: 1, max: 1 },
		GlobalSpec{ kind: .gesture_manager, name: 'zwp_pointer_gestures_v1', min: 1, max: 3 },
		GlobalSpec{ kind: .dialog, name: 'xdg_wm_dialog_v1', min: 1, max: 1 },
		GlobalSpec{ kind: .system_bell, name: 'xdg_system_bell_v1', min: 1, max: 1 },
	]
	mut globals := Globals{ executor: [clone_native(executor)], queue: [clone_native(queue)], frame_ping: [clone_native(ping)] }
	globals.handles[int(NativeKind.seat)] = clone_native(seat)
	for spec in specs {
		mut found := false
		for advert in *adverts {
			if advert.interface_name != spec.name || advert.version < spec.min { continue }
			version := if advert.version < spec.max { advert.version } else { spec.max }
			bound := call_handle(host, Request{
				op:          .bind_global
				native_kind: spec.kind
				handles:     [clone_native(queue)]
				ids:         [
					u64(advert.name),
					u64(version),
				]
				texts:       [spec.name.clone()]
				ints:        [i64(int(spec.kind))]
			}) or {
				if spec.required.len > 0 { return error('${spec.required}: ${err.msg()}') }
				break
			}
			globals.handles[int(spec.kind)] = bound
			found = true
			break
		}
		if !found && spec.required.len > 0 { return error(spec.required.clone()) }
	}
	return globals
}

pub fn attach(options AttachOptions) !Connection {
	host := clone_host(&options.host)
	stream := attach_stream(&options, &host)!
	connection := call_handle(&host, Request{ op: .connection_from_socket, handles: [clone_native(&stream)] }) or { return error('failed to connect to Wayland compositor: ${err.msg()}') }
	registry_request := Request{ op: .registry_init, handles: [clone_native(&connection)] }
	registry := host.call(&registry_request) or { return error('failed to initialize Wayland registry: ${err.msg()}') }
	if registry.handles.len < 2 {
		return error('registry adapter must return queue and registry handles')
	}
	queue := clone_native(&registry.handles[0])
	mut state := State{ common: [clone_native(&options.common)], click: ClickState{ last_ns: host.now_ns() }, startup_token: options.activation_token.clone(), environment: GraphicalEnvironment{ wayland_display: options.environment.wayland_display.clone(), xdg_runtime_dir: options.environment.xdg_runtime_dir.clone(), variables: options.environment.variables.clone() } }
	state.resources[int(NativeKind.loop_handle)] = clone_native(&options.handle)
	state.resources[int(NativeKind.connection)] = clone_native(&connection)
	for advert in registry.globals {
		if advert.interface_name == 'wl_seat' {
			seat := call_handle(&host, Request{
				op:          .bind_global
				native_kind: .seat
				handles:     [clone_native(&queue)]
				ids:         [
					u64(advert.name),
					u64(wl_seat_version(advert.version)!),
				]
				texts:       ['wl_seat']
				ints:        [i64(int(NativeKind.seat))]
			})!
			state.resources[int(NativeKind.seat)] = seat
		} else if advert.interface_name == 'wl_output' {
			output := call_handle(&host, Request{
				op:          .bind_global
				native_kind: .output
				handles:     [clone_native(&queue)]
				ids:         [
					u64(advert.name),
					u64(wl_output_version(advert.version)!),
				]
				texts:       ['wl_output']
				ints:        [i64(int(NativeKind.output))]
			})!
			state.in_progress_outputs[output.id] = InProgressOutput{}
			state.output_globals[advert.name] = output.id
			state.wl_outputs[output.id] = clone_native(&output)
		}
	}
	gpu_hint := detect_compositor_gpu(&host)
	state.compositor_gpu = gpu_hint.values.clone()
	state.gpu_context = [call_handle(&host, Request{ op: .gpu_context_new })!]
	executor := call_handle(&host, Request{ op: .foreground_executor, handles: [clone_native(&options.common)] })!
	background := call_handle(&host, Request{ op: .background_executor, handles: [clone_native(&options.common)] })!
	ping := call_handle(&host, Request{ op: .frame_ping }) or { return error('failed to create Wayland frame ping: ${err.msg()}') }
	seats := state_resource(&state, .seat)
	if seats.values.len == 0 { return error('Wayland compositor does not provide wl_seat') }
	state.globals = globals_new(&registry.globals, &seats.values[0], &queue, &executor, &ping, &host) or { return error('failed to bind required Wayland globals: ${err.msg()}') }
	data_manager := global_resource(&state.globals, .data_device_manager)
	if data_manager.values.len > 0 {
		state.resources[int(NativeKind.data_device)] = call_handle(&host, Request{
			op:      .get_data_device
			handles: [
				clone_native(&data_manager.values[0]),
				clone_native(&seats.values[0]),
				clone_native(&queue),
			]
		})!
	}
	primary_manager := global_resource(&state.globals, .primary_manager)
	if primary_manager.values.len > 0 {
		state.resources[int(NativeKind.primary_device)] = call_handle(&host, Request{
			op:      .get_primary_device
			handles: [
				clone_native(&primary_manager.values[0]),
				clone_native(&seats.values[0]),
				clone_native(&queue),
			]
		})!
	}
	mut cursor_handles := [clone_native(&connection)]
	for _, global in state.globals.handles { cursor_handles << clone_native(&global) }
	state.resources[int(NativeKind.cursor)] = call_handle(&host, Request{ op: .cursor_new, handles: cursor_handles, ints: [i64(24)] })!
	state.clipboard = [call_handle(&host, Request{
		op:      .clipboard_new
		handles: [
			clone_native(&connection),
			clone_native(&options.handle),
		]
	})!]
	result := Connection{ client: new_client(state, clone_host(&host)) }
	weak := downgrade_client(&result.client)
	register_source(&result.client, Request{
		op:      .register_frame
		handles: [
			clone_native(&options.handle),
			clone_native(&ping),
		]
		clients: [clone_weak_client(&weak)]
	}, 'failed to register Wayland frame source')!
	register_source(&result.client, Request{
		op:      .register_portal
		handles: [
			clone_native(&options.handle),
			clone_native(&background),
		]
		clients: [clone_weak_client(&weak)]
	}, 'failed to register desktop portal source')!
	effect(&host, Request{ op: .roundtrip, handles: [clone_native(&queue)], clients: [clone_weak_client(&weak)] }) or { host.log('failed to receive initial Wayland state: ${err.msg()}') }
	register_source(&result.client, Request{
		op:      .register_connection
		handles: [
			clone_native(&options.handle),
			clone_native(&connection),
			clone_native(&queue),
		]
		clients: [clone_weak_client(&weak)]
	}, 'failed to register Wayland connection source')!
	return result
}

fn attach_stream(options &AttachOptions, host &Host) !Native {
	if options.inherited.len > 0 { return clone_native(&options.inherited[0]) }
	path := wayland_socket_path(&options.environment)!
	return call_handle(host, Request{ op: .connect_socket, texts: [path.clone()] }) or { return error('failed to connect to Wayland compositor at ${path}: ${err.msg()}') }
}

pub fn register_source(client &Client, request Request, description string) ! {
	mut core := client.core.get()
	token := call_handle(&core.host, request) or { return error('${description}: ${err.msg()}') }
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].registrations << token
	}
}

@[markused]
pub fn (mut connection Connection) drop() { drop_connection(mut connection) }

pub fn drop_connection(mut connection Connection) {
	mut core := connection.client.core.get()
	mut registrations := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		registrations = core.storage.states[0].registrations.clone()
		core.storage.states[0].registrations.clear()
	}
	for token in registrations {
		protocol(&core.host, &token, .unregister_source) or { core.host.log(err.msg()) }
	}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].windows.clear()
		for kind in [NativeKind.pointer, .cursor_shape_device, .data_device, .text_input] {
			resource := state_resource(&core.storage.states[0], kind)
			if resource.values.len > 0 {
				protocol(&core.host, &resource.values[0], if kind == .pointer || kind == .data_device {
					NativeOp.release
				} else {
					NativeOp.destroy
				}) or { core.host.log(err.msg()) }
			}
		}
	}
	connection.client.core.drop()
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

pub fn keyboard_layout(client &Client) string {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].layout.clone()
	}
}

pub fn displays(client &Client) Displays {
	mut core := client.core.get()
	mut result := []Display{}
	rlock core.storage {
		for id, output in core.storage.states[0].outputs {
			scale := f32(output.scale)
			result << Display{ id: id, name: output.name.clone(), bounds: Bounds{ origin: Point{ x: output.bounds.origin.x / scale, y: output.bounds.origin.y / scale }, width: output.bounds.width / scale, height: output.bounds.height / scale }, refresh_interval_ns: output.refresh_interval_ns }
		}
	}
	return Displays{ values: result }
}

pub fn primary_display(_ &Client) Displays { return Displays{} }

pub fn is_screen_capture_supported(_ &Client) bool { return true }

pub fn screen_capture_sources(_ &Client) !Displays {
	return error('Wayland screen capture not yet implemented.')
}

pub fn active_window(client &Client) !OptionalHandle {
	mut core := client.core.get()
	mut focused := []Native{}
	rlock core.storage {
		focused = core.storage.states[0].keyboard_focus.clone()
	}
	if focused.len == 0 { return OptionalHandle{} }
	snapshot := window_snapshot(&core.host, focused[0])!
	return OptionalHandle{ value: snapshot.handle }
}

pub fn window_stack(_ &Client) ?[]u64 { return none }

pub fn compositor_name(_ &Client) string { return 'Wayland' }

pub fn consume_startup_activation_token(mut state State, surface &Native, host &Host) ! {
	if state.startup_token.len == 0 { return }
	token := state.startup_token[0].clone()
	state.startup_token.clear()
	activation := global_resource(&state.globals, .activation)
	if activation.values.len == 0 { return }
	effect(host, Request{
		op:      .activate
		handles: [
			clone_native(&activation.values[0]),
			clone_native(surface),
		]
		texts:   [token]
	})!
}

pub fn open_window(client &Client, handle u64, params WindowParams) !Native {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		mut parent := []Native{}
		mut grab := []u64{}
		if params.kind == .anchored_popup {
			for _, window in core.storage.states[0].windows {
				snapshot := window_snapshot(&core.host, &window)!
				if snapshot.handle == params.parent_handle {
					parent << clone_native(&window)
					break
				}
			}
			if parent.len == 0 { return error('popup parent window not found') }
			if params.grab {
				serial := core.storage.states[0].serial.values[int(SerialKind.mouse_press)]
				keyboard_serial := core.storage.states[0].serial.values[int(SerialKind.key_press)]
				newest := if serial > keyboard_serial { serial } else { keyboard_serial }
				if newest != 0 { grab << u64(newest) }
			}
		} else {
			parent = core.storage.states[0].keyboard_focus.clone()
		}
		mut target := []Native{}
		if display_id := params.display_id {
			for id, output in core.storage.states[0].wl_outputs {
				if id == display_id {
					target << clone_native(&output)
					break
				}
			}
		}
		hint := core.storage.states[0].compositor_gpu.clone()
		core.storage.states[0].compositor_gpu.clear()
		mut popup_seat := NativeList{}
		if grab.len > 0 { popup_seat = state_resource(&core.storage.states[0], .seat) }
		request := Request{
			op:            .window_new
			ids:           [handle]
			params:        params.clone()
			window_parent: parent.clone()
			target_output: target.clone()
			popup_serial:  if grab.len > 0 {
				?u32(u32(grab[0]))
			} else {
				none
			}
			popup_seat:    popup_seat.values.clone()
			bound_globals: core.storage.states[0].globals.clone()
			common:        core.storage.states[0].common.clone()
			gpu_context:   core.storage.states[0].gpu_context.clone()
			gpu_hint:      hint.clone()
			clients:       [downgrade_client(client)]
		}
		reply := core.host.call(&request)!
		if reply.handles.len < 2 {
			return error('window adapter must return retained window and surface')
		}
		window := clone_native(&reply.handles[0])
		surface := clone_native(&reply.handles[1])
		if reply.window.toplevel {
			consume_startup_activation_token(mut core.storage.states[0], &surface, &core.host)!
		}
		core.storage.states[0].windows[surface.id] = clone_native(&window)
		return window
	}
}

pub fn drop_window(client &Client, surface u64) {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if surface !in core.storage.states[0].windows { panic('drop_window: unknown surface') }
		closed := core.storage.states[0].windows[surface].clone()
		core.storage.states[0].windows.delete(surface)
		if core.storage.states[0].mouse_focus.len > 0 && core.storage.states[0].mouse_focus[0].id == closed.id {
			core.storage.states[0].mouse_focus.clear()
		}
		if core.storage.states[0].keyboard_focus.len > 0 && core.storage.states[0].keyboard_focus[0].id == closed.id {
			core.storage.states[0].keyboard_focus.clear()
		}
		if core.storage.states[0].cursor_hidden.len > 0 && core.storage.states[0].cursor_hidden[0].id == closed.id {
			core.storage.states[0].cursor_hidden.clear()
		}
	}
}
