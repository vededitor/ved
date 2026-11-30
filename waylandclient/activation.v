// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn open_uri(client &Client, uri &string) ! {
	request_activation(client, PendingActivation{ kind: .uri, text: uri.clone() })!
}

pub fn reveal_path(client &Client, path string) ! {
	request_activation(client, PendingActivation{ kind: .path, text: path })!
}

fn request_activation(client &Client, pending PendingActivation) ! {
	mut core := client.core.get()
	contexts := activation_context(client)!
	mut activation := NativeList{}
	mut seat := NativeList{}
	mut common := []Native{}
	mut environment := GraphicalEnvironment{}
	rlock core.storage {
		activation = global_resource(&core.storage.states[0].globals, .activation)
		seat = state_resource(&core.storage.states[0], .seat)
		common = core.storage.states[0].common.clone()
		environment = core.storage.states[0].environment.clone()
	}
	if activation.values.len > 0 && contexts.values.len > 0 {
		token := call_handle(&core.host, Request{ op: .create_token, handles: activation.values.clone(), texts: [pending.text.clone()], ints: [i64(int(pending.kind))], ids: [pending.window] })!
		mut handles := [clone_native(&token)]
		handles << seat.values.clone()
		effect(&core.host, Request{ op: .set_serial, handles: handles, ids: [u64(contexts.values[0].serial)] })!
		effect(&core.host, Request{
			op:      .set_surface
			handles: [clone_native(&token), clone_native(&contexts.values[0].surfaces[0])]
		})!
		protocol(&core.host, &token, .commit_token)!
	} else {
		effect(&core.host, Request{
			op:          if pending.kind == .uri {
				NativeOp.open_uri
			} else {
				NativeOp.reveal_path
			}
			handles:     common.clone()
			texts:       [pending.text.clone()]
			environment: environment.clone()
		})!
	}
}

pub fn activation_token_event(client &Client, token &Native, done bool, text string, pending &PendingActivation) ! {
	core := client.core.get()
	if done {
		activation_token_done(client, &text, pending) or {
			protocol(&core.host, token, .destroy) or { core.host.log(err.msg()) }
			return err
		}
	}
	protocol(&core.host, token, .destroy)!
}

fn activation_token_done(client &Client, text &string, pending &PendingActivation) ! {
	mut core := client.core.get()
	mut common := []Native{}
	mut environment := GraphicalEnvironment{}
	mut activation := NativeList{}
	mut windows := NativeList{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		common = core.storage.states[0].common.clone()
		environment = core.storage.states[0].environment.clone()
		if pending.kind == .window {
			activation = global_resource(&core.storage.states[0].globals, .activation)
			windows = get_window(&core.storage.states[0], pending.window)
		}
	}
	match pending.kind {
		.uri, .path {
			effect(&core.host, Request{
				op:          if pending.kind == .uri {
					NativeOp.open_uri
				} else {
					NativeOp.reveal_path
				}
				handles:     common.clone()
				texts:       [pending.text.clone(), text.clone()]
				environment: environment.clone()
			})!
		}
		.window {
			if windows.values.len > 0 && activation.values.len > 0 {
				surface := call_handle(&core.host, Request{ op: .window_surface, handles: windows.values.clone() })!
				effect(&core.host, Request{
					op:      .activate
					handles: [
						clone_native(&activation.values[0]),
						surface,
					]
					texts:   [text.clone()]
				})!
			}
		}
	}
}

pub fn window_identifier(client &Client) IdentifierTask {
	mut core := client.core.get()
	mut surface := []Native{}
	rlock core.storage {
		if core.storage.states[0].keyboard_focus.len > 0 {
			native := call_handle(&core.host, Request{ op: .window_surface, handles: core.storage.states[0].keyboard_focus.clone() }) or { panic(err.msg()) }
			surface << native
		}
	}
	return IdentifierTask{ host: clone_host(&core.host), surface: surface }
}

pub fn identifier_inner(mut task IdentifierTask) !TaskStatus {
	if task.status != .pending { return task.status }
	if !task.started {
		task.started = true
		if task.surface.len == 0 {
			task.status = .done
			return .done
		}
		request := Request{ op: .begin_identifier, handles: task.surface.clone() }
		reply := task.host.call(&request) or {
			task.status = .failed
			return err
		}
		task.receiver = reply.handles.clone()
		if !reply.pending {
			task.result = reply.texts.clone()
			task.status = .done
			task.surface.clear()
			task.receiver.clear()
			return .done
		}
	}
	request := Request{ op: .poll_identifier, handles: task.receiver.clone() }
	reply := task.host.call(&request) or {
		task.status = .failed
		return err
	}
	if reply.pending { return .pending }
	task.result = reply.texts.clone()
	task.surface.clear()
	task.receiver.clear()
	task.status = .done
	return .done
}

pub fn read_from_primary(client &Client) !Reply {
	mut core := client.core.get()
	mut clipboard := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		clipboard = core.storage.states[0].clipboard.clone()
	}
	request := Request{ op: .clipboard_read_primary, handles: clipboard.clone() }
	return core.host.call(&request)
}

pub fn read_from_clipboard(client &Client) !Reply {
	mut core := client.core.get()
	mut clipboard := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		clipboard = core.storage.states[0].clipboard.clone()
	}
	request := Request{ op: .clipboard_read, handles: clipboard.clone() }
	return core.host.call(&request)
}

pub fn write_to_primary(client &Client, item Native) ! { write_selection(client, item, true)! }

pub fn write_to_clipboard(client &Client, item Native) ! { write_selection(client, item, false)! }

fn write_selection(client &Client, item Native, primary bool) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		manager := global_resource(&core.storage.states[0].globals, if primary {
			NativeKind.primary_manager
		} else {
			NativeKind.data_device_manager
		})
		device := state_resource(&core.storage.states[0], if primary {
			NativeKind.primary_device
		} else {
			NativeKind.data_device
		})
		if manager.values.len == 0 || device.values.len == 0 { return }
		if core.storage.states[0].mouse_focus.len == 0 && core.storage.states[0].keyboard_focus.len == 0 {
			return
		}
		mut clip := core.storage.states[0].clipboard.clone()
		clip << clone_native(&item)
		effect(&core.host, Request{
			op:      if primary {
				NativeOp.clipboard_set_primary
			} else {
				NativeOp.clipboard_set
			}
			handles: clip
		})!
		serial := core.storage.states[0].serial.selection or {
			core.host.log('Skipping Wayland selection ownership request because no keyboard or pointer press serial has been received')
			return
		}
		source := call_handle(&core.host, Request{
			op:      if primary {
				NativeOp.create_primary_source
			} else {
				NativeOp.create_data_source
			}
			handles: manager.values.clone()
			ints:    [i64(int(DataSourceKind.clipboard))]
		})!
		for mime_type in text_mime_types {
			effect(&core.host, Request{ op: .offer, handles: [clone_native(&source)], texts: [mime_type.clone()] })!
		}
		request := Request{ op: .clipboard_self_mime, handles: core.storage.states[0].clipboard.clone() }
		reply := core.host.call(&request)!
		if reply.texts.len == 0 { return error('clipboard adapter omitted self MIME type') }
		effect(&core.host, Request{ op: .offer, handles: [clone_native(&source)], texts: [reply.texts[0].clone()] })!
		effect(&core.host, Request{
			op:      .set_selection
			handles: [
				clone_native(&device.values[0]),
				clone_native(&source),
			]
			ids:     [u64(serial)]
		})!
	}
}
