// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn start_external_drag(client &Client, surface &Native, paths &[]string) !bool {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		windows := get_window(&core.storage.states[0], surface.id)
		if windows.values.len == 0 { return false }
		manager := global_resource(&core.storage.states[0].globals, .data_device_manager)
		device := state_resource(&core.storage.states[0], .data_device)
		if manager.values.len == 0 || device.values.len == 0 { return false }
		uris := file_uri_list(paths, &core.host)!
		if uris.len == 0 { return false }
		serial := core.storage.states[0].serial.values[int(SerialKind.mouse_press)]
		source := call_handle(&core.host, Request{ op: .create_data_source, handles: manager.values.clone(), ints: [i64(int(DataSourceKind.drag))] })!
		effect(&core.host, Request{ op: .offer, handles: [clone_native(&source)], texts: [file_list_mime_type] })!
		effect(&core.host, Request{ op: .set_actions, handles: [clone_native(&source)], ints: [i64(3)] })!
		effect(&core.host, Request{
			op:      .start_drag
			handles: [
				clone_native(&device.values[0]),
				clone_native(&source),
				clone_native(surface),
			]
			ids:     [u64(serial)]
		})!
		core.storage.states[0].external_drag = [ExternalDrag{ source: clone_native(&source), bytes: uris.bytes(), window: clone_native(&windows.values[0]) }]
		return true
	}
}

pub fn data_device_event(client &Client, event &DataDeviceEvent) ! {
	mut core := client.core.get()
	match event.kind {
		.data_offer {
			if event.offers.len == 0 { return error('data offer event requires its created child') }
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].data_offers << DataOffer{ inner: event.offers.clone() }
				if core.storage.states[0].data_offers.len > 2 {
					old := core.storage.states[0].data_offers[0].clone()
					core.storage.states[0].data_offers.delete(0)
					protocol(&core.host, &old.inner[0], .destroy)!
				}
			}
		}
		.selection {
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				mut offers := []Native{}
				mut mimes := []string{}
				if event.offers.len > 0 {
					for wrapper in core.storage.states[0].data_offers {
						if wrapper.inner.len > 0 && wrapper.inner[0].id == event.offers[0].id {
							offers = wrapper.inner.clone()
							mimes = wrapper.mime_types.clone()
							break
						}
					}
				}
				mut handles := core.storage.states[0].clipboard.clone()
				handles << offers
				effect(&core.host, Request{ op: .clipboard_set_offer, handles: handles, texts: mimes })!
			}
		}
		.enter { begin_drag_read(client, event)! }
		.motion {
			mut windows := []Native{}
			position := Point{ x: f32(event.x), y: f32(event.y) }
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				windows = core.storage.states[0].drag.windows.clone()
				if windows.len == 0 { return }
				core.storage.states[0].drag.position = position
			}
			input(&core.host, windows[0], Input{ kind: .file_pending, position: position })!
		}
		.leave, .drop {
			mut result := DragResult{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				if event.kind == .leave {
					result = drag_handle_leave(mut core.storage.states[0].drag, &core.host)!
				} else {
					result = drag_handle_drop(mut core.storage.states[0].drag, &core.host)!
				}
			}
			if result.windows.len > 0 {
				input(&core.host, &result.windows[0], result.input.clone())!
			}
		}
		.other {}
	}
}

fn begin_drag_read(client &Client, event &DataDeviceEvent) ! {
	mut core := client.core.get()
	mut windows := NativeList{}
	mut generation := u64(0)
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		update_serial(mut core.storage.states[0].serial, .data_device, event.serial, &[]Native{})
		if event.offers.len == 0 { return }
		windows = get_window(&core.storage.states[0], event.surface)
		if windows.values.len == 0 { return }
		generation = begin_uri_read(mut core.storage.states[0].drag)
	}
	offer := clone_native(&event.offers[0])
	effect(&core.host, Request{
		op:      .set_actions
		handles: [clone_native(&offer)]
		ints:    [
			i64(1),
			i64(1),
		]
	})!
	receiver := start_pipe_read(&core.host, &offer)!
	core.host.detach_drag(DragRead{ client: downgrade_client(client), host: clone_host(&core.host), offer: clone_native(&offer), window: clone_native(&windows.values[0]), receiver: receiver, generation: generation, position: Point{ x: f32(event.x), y: f32(event.y) } })!
}

fn start_pipe_read(host &Host, offer &Native) !Native {
	mut pipe := call_handles(host, Request{ op: .pipe_new })!
	if pipe.values.len != 2 { return error('pipe adapter must return read and write owners') }
	effect(host, Request{ op: .receive, handles: [clone_native(offer), pipe.values[1].clone()], texts: [file_list_mime_type] })!
	reader := pipe.values[0].clone()
	pipe.values.clear()
	return call_handle(host, Request{ op: .begin_read, handles: [clone_native(&reader)], ids: [host.pipe_read_timeout_ms] })
}

pub fn poll_drag_read(mut task DragRead) !TaskStatus {
	if task.status != .pending { return task.status }
	request := Request{ op: .poll_read, handles: [clone_native(&task.receiver)] }
	reply := task.host.call(&request) or {
		task.host.log('error reading drag and drop pipe: ${err.msg()}')
		task.status = .failed
		return .failed
	}
	if reply.pending { return .pending }
	paths := parse_file_list(&reply.bytes, &task.host) or {
		task.host.log('error reading drag and drop pipe: ${err.msg()}')
		task.status = .failed
		return .failed
	}
	if paths.len == 0 {
		file_drag_destroy(&task.host, &task.offer)!
		task.status = .done
		return .done
	}
	clients := try_get_client(&task.client)
	if clients.values.len == 0 {
		file_drag_destroy(&task.host, &task.offer)!
		task.status = .done
		return .done
	}
	mut core := clients.values[0].core.get()
	mut result := DragResult{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		result = complete_uri_read(mut core.storage.states[0].drag, task.generation, clone_native(&task.offer), clone_native(&task.window), task.position, &paths, &task.host)!
	}
	if result.windows.len > 0 { input(&task.host, &result.windows[0], result.input.clone())! }
	task.status = .done
	return .done
}

pub fn data_offer_event(client &Client, offer &Native, mime_type string) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if mime_type == file_list_mime_type {
			effect(&core.host, Request{ op: .accept, handles: [clone_native(offer)], ids: [u64(core.storage.states[0].serial.values[int(SerialKind.data_device)])], texts: [mime_type.clone()] })!
		}
		for i in 0 .. core.storage.states[0].data_offers.len {
			if core.storage.states[0].data_offers[i].inner.len > 0 && core.storage.states[0].data_offers[i].inner[0].id == offer.id {
				core.storage.states[0].data_offers[i].mime_types << mime_type.clone()
				break
			}
		}
	}
}

pub fn data_source_event(client &Client, source &Native, kind DataSourceKind, event &SourceEvent) ! {
	mut core := client.core.get()
	mut completed_windows := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if kind == .clipboard {
			if event.kind == .send {
				mut handles := core.storage.states[0].clipboard.clone()
				handles << event.fd.clone()
				effect(&core.host, Request{ op: .clipboard_send, handles: handles, texts: [event.mime_type.clone()] })!
			} else if event.kind == .cancelled {
				protocol(&core.host, source, .destroy)!
			}
		} else {
			if event.kind == .send {
				if core.storage.states[0].external_drag.len == 0 { return }
				mut handles := core.storage.states[0].clipboard.clone()
				handles << event.fd.clone()
				effect(&core.host, Request{ op: .clipboard_send_bytes, handles: handles, bytes: core.storage.states[0].external_drag[0].bytes.clone() })!
			} else if event.kind == .cancelled || event.kind == .dnd_finished {
				if core.storage.states[0].external_drag.len == 0 { return }
				completed_windows = [clone_native(&core.storage.states[0].external_drag[0].window)]
				protocol(&core.host, &core.storage.states[0].external_drag[0].source, .destroy)!
				core.storage.states[0].external_drag.clear()
			}
		}
	}
	if completed_windows.len > 0 {
		input(&core.host, completed_windows[0], Input{ kind: .file_ended })!
	}
}

pub fn primary_device_event(client &Client, event &PrimaryEvent) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		match event.kind {
			.data_offer {
				if event.offers.len == 0 {
					return error('primary offer event requires its created child')
				}
				old := core.storage.states[0].primary_data_offer.clone()
				core.storage.states[0].primary_data_offer = [DataOffer{ inner: event.offers.clone() }]
				if old.len > 0 && old[0].inner.len > 0 {
					protocol(&core.host, &old[0].inner[0], .destroy)!
				}
			}
			.selection {
				mut handles := core.storage.states[0].clipboard.clone()
				mut mimes := []string{}
				if event.offers.len > 0 && core.storage.states[0].primary_data_offer.len > 0 {
					handles << core.storage.states[0].primary_data_offer[0].inner.clone()
					mimes = core.storage.states[0].primary_data_offer[0].mime_types.clone()
				}
				effect(&core.host, Request{ op: .clipboard_set_primary_offer, handles: handles, texts: mimes })!
			}
			.other {}
		}
	}
}

pub fn primary_offer_event(client &Client, mime_type string) {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if core.storage.states[0].primary_data_offer.len > 0 {
			core.storage.states[0].primary_data_offer[0].mime_types << mime_type
		}
	}
}

pub fn primary_source_event(client &Client, source &Native, event &SourceEvent) ! {
	mut core := client.core.get()
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if event.kind == .send {
			mut handles := core.storage.states[0].clipboard.clone()
			handles << event.fd.clone()
			effect(&core.host, Request{ op: .clipboard_send_primary, handles: handles, texts: [event.mime_type.clone()] })!
		} else if event.kind == .cancelled {
			protocol(&core.host, source, .destroy)!
		}
	}
}
