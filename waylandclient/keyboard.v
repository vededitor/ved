// SPDX-License-Identifier: Apache-2.0
module waylandclient

pub fn keyboard_event(client &Client, event &KeyboardEvent) ! {
	mut core := client.core.get()
	match event.kind {
		.repeat_info {
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].repeat.rate = u32(event.rate)
				core.storage.states[0].repeat.delay_ms = u64(event.delay)
			}
		}
		.keymap {
			if !event.format_known { return }
			if event.format != 1 {
				core.host.log('Received keymap format ${event.format}, expected XkbV1')
				return
			}
			context := call_handle(&core.host, Request{ op: .keymap_context }) or {
				core.host.log('Failed to process Wayland keymap: ${err.msg()}')
				return
			}
			mut handles := [clone_native(&context)]
			handles << event.handles.clone()
			keymap := call_handle(&core.host, Request{
				op:      .keymap_from_fd
				handles: handles
				ids:     [u64(event.size)]
				ints:    [
					i64(1),
					i64(0),
				]
			}) or { panic('Failed to create keymap: ${err.msg()}') }
			keymap_state := call_handle(&core.host, Request{ op: .keymap_state, handles: [clone_native(&keymap)] })!
			compose := call_handles(&core.host, Request{ op: .compose_state, handles: [clone_native(&context)] })!
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].keymap = [keymap_state]
				core.storage.states[0].compose = compose.values.clone()
			}
			handle_keyboard_layout_change(client)!
		}
		.enter {
			mut windows := NativeList{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				windows = get_window(&core.storage.states[0], event.surface)
				core.storage.states[0].keyboard_focus = windows.values.clone()
				core.storage.states[0].enter_token = true
			}
			if windows.values.len > 0 {
				effect(&core.host, Request{ op: .set_focused, handles: windows.values.clone(), bool_value: true })!
			}
		}
		.leave {
			mut windows := NativeList{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				windows = get_window(&core.storage.states[0], event.surface)
				core.storage.states[0].keyboard_focus.clear()
				core.storage.states[0].enter_token = false
				core.storage.states[0].repeat.current_id++
				restore_cursor_after_hide(mut core.storage.states[0], &core.host)!
				if windows.values.len > 0 {
					if core.storage.states[0].compose.len > 0 {
						protocol(&core.host, &core.storage.states[0].compose[0], .compose_reset)!
					}
					core.storage.states[0].pre_edit_text.clear()
				}
			}
			if windows.values.len > 0 {
				ime(&core.host, &windows.values[0], .delete_text, '')!
				effect(&core.host, Request{ op: .set_focused, handles: windows.values.clone(), bool_value: false })!
			}
		}
		.modifiers { keyboard_modifiers(client, event)! }
		.key {
			if event.state_known { keyboard_key(client, event)! }
		}
		.other {}
	}
}

fn keyboard_modifiers(client &Client, event &KeyboardEvent) ! {
	mut core := client.core.get()
	mut focused := []Native{}
	mut input_event := Input{}
	mut old_group := u32(0)
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		focused = core.storage.states[0].keyboard_focus.clone()
		if core.storage.states[0].keymap.len == 0 { panic('Wayland modifiers event before keymap') }
		request := Request{
			op:      .keymap_modifiers
			handles: core.storage.states[0].keymap.clone()
			ids:     [
				u64(event.depressed),
				u64(event.latched),
				u64(event.locked),
				u64(event.group),
			]
		}
		reply := core.host.call(&request)!
		old_group = reply.old_group
		core.storage.states[0].modifiers = reply.modifiers
		core.storage.states[0].capslock = reply.capslock
		input_event = Input{ kind: .modifiers_changed, modifiers: reply.modifiers, capslock: reply.capslock }
	}
	if focused.len > 0 { input(&core.host, focused[0], input_event)! }
	if event.group != old_group { handle_keyboard_layout_change(client)! }
}

fn focused_surface(host &Host, windows &[]Native) !NativeList {
	if windows.len == 0 { return NativeList{} }
	return NativeList{ values: [call_handle(host, Request{ op: .window_surface, handles: windows.clone() })!] }
}

fn keyboard_key(client &Client, event &KeyboardEvent) ! {
	mut core := client.core.get()
	mut focused := []Native{}
	mut key := KeyInfo{}
	mut modifiers := Modifiers{}
	keycode := event.key + min_keycode
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		if event.pressed {
			surfaces := focused_surface(&core.host, &core.storage.states[0].keyboard_focus)!
			update_serial(mut core.storage.states[0].serial, .key_press, event.serial, &surfaces.values)
		}
		focused = core.storage.states[0].keyboard_focus.clone()
		if focused.len == 0 { return }
		if core.storage.states[0].keymap.len == 0 { panic('Wayland key event before keymap') }
		modifiers = core.storage.states[0].modifiers
		request := Request{ op: .keymap_key, handles: core.storage.states[0].keymap.clone(), ids: [u64(keycode)], modifiers: modifiers }
		reply := core.host.call(&request)!
		key = reply.key.clone()
	}
	if key.modifier { return }
	if event.pressed {
		mut stroke := Keystroke{ key: key.key.clone(), key_char: key.key_char.clone(), modifiers: modifiers }
		compose_key(client, focused[0], &key, mut stroke)!
		mut repeat_id := u64(0)
		mut rate := u32(0)
		mut delay := u64(0)
		lock core.storage {
			core.borrowed.add(1)
			defer { core.borrowed.sub(1) }

			core.storage.states[0].repeat.current_id++
			core.storage.states[0].repeat.keycode = keycode
			repeat_id = core.storage.states[0].repeat.current_id
			rate = core.storage.states[0].repeat.rate
			delay = core.storage.states[0].repeat.delay_ms
		}
		timer := Timer{
			kind:        .key_repeat
			client:      downgrade_client(client)
			delay_ns:    delay * 1_000_000
			interval_ns: u64(1_000_000_000) / u64(if rate == 0 {
				u32(1)
			} else {
				rate
			})
			repeat_id:   repeat_id
			rate:        rate
			input:       Input{ kind: .key_down, keystroke: stroke.clone(), held: true }
		}
		registration := core.host.schedule(timer)!
		drop_owned(registration)
		input(&core.host, focused[0], Input{ kind: .key_down, keystroke: stroke.clone() })!
	} else {
		lock core.storage {
			core.borrowed.add(1)
			defer { core.borrowed.sub(1) }

			if current := core.storage.states[0].repeat.keycode {
				if current == keycode {
					core.storage.states[0].repeat.keycode = none
				}
			}
		}
		input(&core.host, focused[0], Input{ kind: .key_up, keystroke: Keystroke{ key: key.key.clone(), key_char: key.key_char.clone(), modifiers: modifiers } })!
	}
}

fn compose_key(client &Client, window &Native, key &KeyInfo, mut stroke Keystroke) ! {
	mut core := client.core.get()
	mut compose := []Native{}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		compose = core.storage.states[0].compose.clone()
		core.storage.states[0].compose.clear()
	}
	if compose.len == 0 { return }
	effect(&core.host, Request{ op: .compose_feed, handles: compose.clone(), ids: [key.keysym] })!
	request := Request{ op: .compose_info, handles: compose.clone() }
	reply := core.host.call(&request)!
	match reply.compose.status {
		.composing {
			stroke.key_char.clear()
			pre_edit := if reply.compose.text.len > 0 {
				reply.compose.text.clone()
			} else {
				key.dead_key.clone()
			}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].pre_edit_text = pre_edit.clone()
			}
			text := if pre_edit.len > 0 { pre_edit[0].clone() } else { ''.to_owned() }
			ime(&core.host, window, .set_marked_text, text)!
		}
		.composed {
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].pre_edit_text.clear()
			}
			stroke.key_char = reply.compose.text.clone()
			if reply.compose.keysym_name.len > 0 {
				stroke.key = reply.compose.keysym_name[0].clone()
			}
		}
		.cancelled {
			mut previous := []string{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				previous = core.storage.states[0].pre_edit_text.clone()
				core.storage.states[0].pre_edit_text = key.dead_key.clone()
			}
			if previous.len > 0 { ime(&core.host, window, .insert_text, previous[0].clone())! }
			if key.dead_key.len > 0 {
				ime(&core.host, window, .set_marked_text, key.dead_key[0].clone())!
			}
			effect(&core.host, Request{ op: .compose_feed, handles: compose.clone(), ids: [key.keysym] })!
		}
		.nothing {}
	}
	lock core.storage {
		core.borrowed.add(1)
		defer { core.borrowed.sub(1) }

		core.storage.states[0].compose = compose.clone()
	}
}

pub fn text_input_event(client &Client, text_input &Native, event &TextEvent) ! {
	mut core := client.core.get()
	match event.kind {
		.enter { enable_ime(client)! }
		.leave { disable_ime(client)! }
		.commit_string {
			mut focused := []Native{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].composing = false
				focused = core.storage.states[0].keyboard_focus.clone()
			}
			if focused.len == 0 || event.text.len == 0 { return }
			text := event.text[0].clone()
			if text.len == 1 {
				input(&core.host, focused[0], Input{ kind: .key_down, keystroke: Keystroke{ key: text.clone(), key_char: [text.clone()] } })!
			} else {
				ime(&core.host, focused[0], .insert_text, text)!
			}
		}
		.preedit_string {
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				core.storage.states[0].composing = true
				core.storage.states[0].ime_pre_edit = event.text.clone()
			}
		}
		.done {
			mut last_serial := u32(0)
			mut focused := []Native{}
			mut pre_edit := []string{}
			lock core.storage {
				core.borrowed.add(1)
				defer { core.borrowed.sub(1) }

				last_serial = core.storage.states[0].serial.values[int(SerialKind.input_method)]
				update_serial(mut core.storage.states[0].serial, .input_method, event.serial, &[]Native{})
				focused = core.storage.states[0].keyboard_focus.clone()
				if focused.len == 0 { return }
				pre_edit = core.storage.states[0].ime_pre_edit.clone()
				core.storage.states[0].ime_pre_edit.clear()
				if pre_edit.len == 0 { core.storage.states[0].composing = false }
			}
			if pre_edit.len > 0 {
				ime(&core.host, focused[0], .set_marked_text, pre_edit[0].clone())!
				snapshot := window_snapshot(&core.host, focused[0])!
				if bounds := snapshot.ime_area {
					lock core.storage {
						core.borrowed.add(1)
						defer { core.borrowed.sub(1) }

						set_ime_cursor_rectangle_after_done(&core.host, text_input, mut core.storage.states[0].last_ime_cursor_rectangle, bounds, last_serial == event.serial)!
					}
				}
			} else {
				ime(&core.host, focused[0], .delete_text, '')!
			}
		}
		.other {}
	}
}
