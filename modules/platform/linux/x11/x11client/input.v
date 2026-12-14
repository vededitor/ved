// SPDX-License-Identifier: Apache-2.0
module x11client

pub fn modifiers_from_event(mask u16) Modifiers {
	return Modifiers{ shift: mask & 1 != 0, control: mask & 4 != 0, alt: mask & 8 != 0, platform: mask & 64 != 0 }
}

fn event_position(event &Event, scale f32) Point {
	return Point{ x: f32(event.event_x) / f32(u16(65535)) / scale, y: f32(event.event_y) / f32(u16(65535)) / scale }
}

fn button_from_detail(detail u32) ?MouseButton {
	return match detail {
		1 { MouseButton.left }
		2 { MouseButton.middle }
		3 { MouseButton.right }
		8 { MouseButton.back }
		9 { MouseButton.forward }
		else { none }
	}
}

fn pressed_button(mask u32) ?MouseButton {
	for id in [u32(1), 2, 3] {
		if mask & (u32(1) << id) != 0 { return button_from_detail(id) }
	}
	return none
}

fn handle_xkb_state(client &Client, event &Event) bool {
	mut core := client.core.get()
	mut old_layout := u32(0)
	mut windows := NativeList{}
	mut modifiers := Modifiers{}
	mut capslock := false
	lock core.storage {
		mut s := &core.storage.states[0]
		before := query(&core.host, Request{ op: .xkb_snapshot, handles: s.xkb.clone() }) or { panic(err.msg()) }
		old_layout = before.masks.effective_layout
		logged_effect(&core.host, Request{ op: .xkb_update_mask, handles: s.xkb.clone(), masks: XkbMasks{ depressed_mods: event.base_mods, latched_mods: event.latched_mods, locked_mods: event.locked_mods, depressed_layout: u32(i32(event.base_group)), latched_layout: u32(i32(event.latched_group)), locked_layout: u32(event.locked_group) } }, 'update XKB state')
		after := query(&core.host, Request{ op: .xkb_snapshot, handles: s.xkb.clone() }) or { panic(err.msg()) }
		modifiers = after.modifiers
		capslock = after.capslock
		if s.last_modifiers != modifiers || s.last_capslock != capslock {
			focused := s.keyboard_focus or { return false }
			s.modifiers = modifiers
			s.last_modifiers = modifiers
			s.capslock = capslock
			s.last_capslock = capslock
			windows = state_window(s, focused)
			if windows.values.len == 0 { return false }
		}
	}
	if windows.values.len > 0 {
		window_input(&core.host, &windows.values[0], Input{ kind: .modifiers_changed, modifiers: modifiers, capslock: capslock })
	}
	if u32(event.group) != old_layout { handle_keyboard_layout_change(client) }
	return true
}

fn handle_key(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut key := Keystroke{}
	mut symbol := u64(0)
	mut compose := []Native{}
	lock core.storage {
		mut s := &core.storage.states[0]
		s.modifiers = modifiers_from_event(event.state)
		if event.kind == .key_press { s.pre_key_char_down.clear() }
		xkb := xkb_state_for_key_event(&s.xkb[0], event.state, &core.host)
		key_reply := query(&core.host, Request{ op: .keystroke, handles: [clone_native(&xkb)], ids: [u64(event.detail)], input: Input{ modifiers: s.modifiers } }) or { panic(err.msg()) }
		key = key_reply.key.clone()
		symbol_reply := query(&core.host, Request{ op: .keysym, handles: [clone_native(&xkb)], ids: [u64(event.detail)] }) or { panic(err.msg()) }
		if symbol_reply.ids.len > 0 { symbol = symbol_reply.ids[0] }
		modifier := query(&core.host, Request{ op: .is_modifier, ids: [symbol] }) or { panic(err.msg()) }
		if modifier.bool_value { return true }
		if event.kind == .key_press {
			compose = s.compose.clone()
			s.compose.clear()
		}
	}
	if event.kind == .key_press && compose.len > 0 {
		logged_effect(&core.host, Request{ op: .compose_feed, handles: compose.clone(), ids: [symbol] }, 'compose feed')
		status := query(&core.host, Request{ op: .compose_status, handles: compose.clone() }) or { panic(err.msg()) }
		match status.compose_status {
			.composed {
				lock core.storage {
					core.storage.states[0].pre_edit_text.clear()
				}
				text := query(&core.host, Request{ op: .compose_utf8, handles: compose.clone() }) or { Reply{} }
				key.key_char = text.texts.clone()
				composed := query(&core.host, Request{ op: .compose_keysym, handles: compose.clone() }) or { Reply{} }
				if composed.ids.len > 0 {
					name := query(&core.host, Request{ op: .keysym_name, ids: composed.ids.clone() }) or { Reply{} }
					if name.texts.len > 0 { key.key = name.texts[0].clone() }
				}
			}
			.composing {
				key.key_char.clear()
				text := query(&core.host, Request{ op: .compose_utf8, handles: compose.clone() }) or { Reply{} }
				mut preedit := text.texts.clone()
				if preedit.len == 0 {
					dead := query(&core.host, Request{ op: .dead_key, ids: [symbol] }) or { Reply{} }
					preedit = dead.texts.clone()
				}
				lock core.storage {
					core.storage.states[0].pre_edit_text = preedit.clone()
				}
				window_text(&core.host, &windows.values[0], .window_ime_preedit, if preedit.len > 0 {
					preedit[0].clone()
				} else {
					''
				})
			}
			.cancelled {
				mut preedit := []string{}
				lock core.storage {
					preedit = core.storage.states[0].pre_edit_text.clone()
					core.storage.states[0].pre_edit_text.clear()
				}
				if preedit.len > 0 {
					window_text(&core.host, &windows.values[0], .window_ime_commit, preedit[0].clone())
				}
				dead := query(&core.host, Request{ op: .dead_key, ids: [symbol] }) or { Reply{} }
				if dead.texts.len > 0 {
					window_text(&core.host, &windows.values[0], .window_ime_preedit, dead.texts[0].clone())
				}
				logged_effect(&core.host, Request{ op: .compose_feed, handles: compose.clone(), ids: [symbol] }, 'compose feed')
			}
			.nothing {}
		}
		lock core.storage {
			core.storage.states[0].compose = compose.clone()
		}
	}
	window_input(&core.host, &windows.values[0], Input{
		kind:                   if event.kind == .key_press {
			InputKind.key_down
		} else {
			InputKind.key_up
		}
		keystroke:              key.clone()
		held:                   false
		prefer_character_input: false
	})
	return true
}

fn handle_button(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut position := Point{}
	mut composing := false
	mut text := []string{}
	lock core.storage {
		mut s := &core.storage.states[0]
		s.modifiers = event.modifiers
		position = event_position(event, s.scale_factor)
		if event.kind == .button_press {
			composing = s.composing && s.xim_client.len > 0
			if !composing {
				text = s.pre_edit_text.clone()
				s.pre_edit_text.clear()
				if text.len > 0 && s.compose.len > 0 {
					logged_effect(&core.host, Request{ op: .compose_reset, handles: s.compose.clone() }, 'reset compose')
				}
			}
		}
	}
	if composing {
		reset_ime(client)
		window_effect(&core.host, &windows.values[0], .window_ime_unmark)
	} else if text.len > 0 {
		window_text(&core.host, &windows.values[0], .window_ime_commit, text[0].clone())
	}
	if button := button_from_detail(event.detail) {
		mut count := u64(0)
		lock core.storage {
			mut s := &core.storage.states[0]
			if event.kind == .button_press {
				now := core.host.now_ns()
				elapsed := if now >= s.last_click_ns { now - s.last_click_ns } else { u64(0) }
				if elapsed < core.host.double_click_interval_ns && same_button(s.last_button, button) && core.host.within_click_distance(s.last_location, position) {
					s.click_count++
				} else {
					s.click_count = 1
				}
				s.last_click_ns = now
				s.last_button = button
				s.last_location = position
			}
			count = s.click_count
		}
		window_input(&core.host, &windows.values[0], Input{
			kind:        if event.kind == .button_press {
				InputKind.mouse_down
			} else {
				InputKind.mouse_up
			}
			position:    position
			modifiers:   event.modifiers
			button:      button
			click_count: count
			first_mouse: false
		})
	} else if event.detail >= 4 && event.detail <= 7 {
		if event.kind == .button_press && !event.pointer_emulated {
			delta := match event.detail {
				4 { Point{ y: scroll_lines } }
				5 { Point{ y: -scroll_lines } }
				6 { Point{ x: scroll_lines } }
				else { Point{ x: -scroll_lines } }
			}
			window_input(&core.host, &windows.values[0], make_scroll_wheel_event(position, delta, event.modifiers))
		}
	} else if event.kind == .button_press {
		core.host.log(.error, 'Unknown x11 button: ' + event.detail.str())
	}
	return true
}

fn handle_motion(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut position := Point{}
	lock core.storage {
		mut s := &core.storage.states[0]
		restore_cursor_after_hide(mut s, &core.host)
		info := snapshot(&core.host, &windows.values[0])
		if info.blocked {
			previous := if event.window in s.cursor_styles {
				s.cursor_styles[event.window]
			} else {
				CursorStyle.arrow
			}
			if previous != .arrow {
				cursor := get_cursor_icon(mut s, .arrow, &core.host)
				if cursor.values.len > 0 {
					s.cursor_styles[event.window] = .arrow
					set_native_cursor(s, event.window, &cursor.values[0], &core.host, 'Failed to set cursor style')
				}
			}
		}
		position = event_position(event, s.scale_factor)
		s.modifiers = event.modifiers
	}
	button := if event.button_mask.len > 0 {
		pressed_button(event.button_mask[0])
	} else {
		?MouseButton(none)
	}
	if event.valuator_mask.len > 0 && event.valuator_mask[0] & 3 != 0 {
		window_input(&core.host, &windows.values[0], Input{ kind: .mouse_move, position: position, button: button, modifiers: event.modifiers })
	}
	mut delta := ?Point(none)
	lock core.storage {
		mut s := &core.storage.states[0]
		if event.source_id in s.pointers {
			mut pointer := s.pointers[event.source_id].clone()
			delta = get_scroll_delta_and_update_state(mut pointer, event, &core.host)
			s.pointers[event.source_id] = pointer
		}
	}
	if d := delta {
		window_input(&core.host, &windows.values[0], make_scroll_wheel_event(position, d, event.modifiers))
	}
	return true
}

fn handle_leave(client &Client, event &Event) bool {
	mut core := client.core.get()
	mut position := Point{}
	lock core.storage {
		mut s := &core.storage.states[0]
		reset_all_pointer_device_scroll_positions(mut s)
		s.mouse_focus = none
		s.modifiers = event.modifiers
		position = event_position(event, s.scale_factor)
	}
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	button := if event.button_mask.len > 0 {
		pressed_button(event.button_mask[0])
	} else {
		?MouseButton(none)
	}
	window_input(&core.host, &windows.values[0], Input{ kind: .mouse_exit, position: position, button: button, modifiers: event.modifiers })
	logged_effect(&core.host, Request{ op: .window_set_hovered, handles: windows.values.clone(), bool_value: false }, 'hover left')
	return true
}

fn handle_pinch(client &Client, event &Event) bool {
	windows := get_window(client, event.window)
	if windows.values.len == 0 { return false }
	mut core := client.core.get()
	mut position := Point{}
	mut delta := f32(0)
	mut phase := TouchPhase.started
	lock core.storage {
		mut s := &core.storage.states[0]
		s.modifiers = event.modifiers
		position = event_position(event, s.scale_factor)
		match event.kind {
			.pinch_update {
				scale := f32(event.scale) / 65536
				delta = scale - s.pinch_scale
				s.pinch_scale = scale
				phase = .moved
			}
			.pinch_end {
				s.pinch_scale = 1
				phase = .ended
			}
			else { s.pinch_scale = 1 }
		}
	}
	window_input(&core.host, &windows.values[0], Input{ kind: .pinch, position: position, zoom_delta: delta, modifiers: event.modifiers, phase: phase })
	return true
}

fn same_button(previous ?MouseButton, current MouseButton) bool {
	if b := previous { return b == current }
	return false
}
