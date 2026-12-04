module windowsplatform

pub fn (inner &Inner) window_from_hwnd(hwnd u64) ?WindowRecord {
	all := inner.owner.get().windows.upgrade() or { return none }
	defer { drop_owned(all) }
	guard := all.owner.get().borrow_read()
	defer { drop_owned(guard) }
	for index in 0 .. guard.data.windows.len {
		if guard.data.windows[index].handle == hwnd {
			reply := inner.owner.get().backend.call(NativeCall{ op: .lookup_window, hwnd: hwnd }) or { return none }
			defer { drop_owned(reply) }
			if reply.windows.len == 0 { return none }
			return reply.windows[0].clone()
		}
	}
	return none
}

pub fn (inner &Inner) translate_accelerator(message &Message) bool {
	if message.kind != .key_down && message.kind != .sys_key_down { return false }
	window := inner.window_from_hwnd(message.hwnd) or { return false }
	defer { drop_owned(window) }
	reply := inner.owner.get().backend.call(NativeCall{ op: .window_key_down, hwnd: window.handle, objects: window.objects.clone(), message: message.clone() }) or { return false }
	return reply.present && reply.integer == 0
}

pub fn (inner &Inner) handle_msg(message &Message) !i64 {
	result := match message.kind {
		.close_one_window, .task_dispatched, .dock_menu_action, .keyboard_layout_changed,
		.displays_changed, .gpu_device_lost {
			inner.handle_gpui_events(message)!
		}
		.power_broadcast { inner.handle_power_broadcast(message)! }
		.display_change { inner.handle_display_change(message.hwnd) }
		.query_end_session { handled(1) }
		.end_session {
			if message.wparam != 0 { inner.handle_end_session()! } else { Handled{} }
		}
		else { Handled{} }
	}
	if result.present { return result.value }
	return inner.owner.get().backend.default_proc(message)
}

pub fn (inner &Inner) handle_gpui_events(message &Message) !Handled {
	if message.wparam != inner.owner.get().validation {
		inner.owner.get().backend.log(.error, 'Wrong validation number while processing message: ${message.raw_message}')
		return Handled{}
	}
	match message.kind {
		.close_one_window {
			inner.close_one_window(u64(message.lparam))
			return handled(0)
		}
		.task_dispatched { return inner.run_foreground_task() }
		.dock_menu_action { return inner.handle_dock_action_event(u64(message.lparam)) }
		.keyboard_layout_changed { return inner.handle_keyboard_layout_change() }
		.displays_changed { return inner.handle_displays_changed() }
		.gpu_device_lost { return inner.handle_device_lost(message) }
		else { panic('unreachable GPUI platform message') }
	}
}

pub fn (inner &Inner) handle_display_change(hwnd u64) Handled {
	inner.owner.get().backend.post(Message{ hwnd: hwnd, kind: .displays_changed, wparam: inner.owner.get().validation }) or { inner.owner.get().backend.log(.error, err.msg()) }
	return handled(0)
}

pub fn (inner &Inner) handle_displays_changed() !Handled {
	_ := inner.with_callback(.displays_changed, CallbackEvent{ kind: .displays_changed })!
	return handled(0)
}

pub fn (inner &Inner) handle_keyboard_layout_change() !Handled {
	_ := inner.with_callback(.keyboard_layout_change, CallbackEvent{ kind: .keyboard_layout_change })!
	return handled(0)
}

pub fn (inner &Inner) handle_end_session() !Handled {
	reply := inner.with_callback(.quit, CallbackEvent{ kind: .quit })!
	_ := inner.owner.get().backend.call(NativeCall{ op: .flush_log })!
	if reply.boolean {
		_ := inner.owner.get().backend.call(NativeCall{ op: .process_exit, values: [u64(0)] })!
		// Production adapters never return from process_exit. A test may record it.
		return handled(0)
	}
	_ := inner.owner.get().backend.call(NativeCall{ op: .post_quit, values: [u64(0)] })!
	return handled(0)
}

pub fn (inner &Inner) close_one_window(target u64) bool {
	all := inner.owner.get().windows.upgrade() or {
		inner.owner.get().backend.log(.error, 'Failed to upgrade raw window handles')
		return false
	}
	mut guard := all.owner.get().borrow_mut()
	mut remaining := []TrackedWindow{}
	mut removed := []TrackedWindow{}
	mut found := false
	// Move the removed owner out of the guard before releasing native resources.
	for guard.data.windows.len > 0 {
		window := guard.data.windows.pop()
		if window.handle == target && !found {
			removed << window
			found = true
		} else {
			remaining << window
		}
	}
	remaining.reverse_in_place()
	guard.data.windows = remaining
	empty := guard.data.windows.len == 0
	drop_owned(guard)
	drop_owned(removed)
	if !found { panic('closing an untracked window') }
	return empty
}

fn (inner &Inner) process_message(message &Message) ! {
	if !inner.translate_accelerator(message) {
		_ := inner.owner.get().backend.call(NativeCall{ op: .translate_message, message: message.clone() })!
		_ := inner.owner.get().backend.call(NativeCall{ op: .dispatch_message, message: message.clone() })!
	}
}

fn (inner &Inner) pop_runnable() ?Object {
	reply := inner.owner.get().backend.call(NativeCall{ op: .queue_try_pop, objects: [inner.owner.get().receiver.clone()] }) or { return none }
	defer { drop_owned(reply) }
	if reply.objects.len == 0 { return none }
	return reply.objects[0].clone()
}

fn (inner &Inner) wake_posted(value bool) ! {
	_ := inner.owner.get().backend.call(NativeCall{ op: .dispatcher_wake_store, objects: [inner.owner.get().dispatcher.clone()], boolean: value })!
}

pub fn (inner &Inner) run_foreground_task() !Handled {
	environment := &inner.owner.get().backend
	start := environment.call(NativeCall{ op: .monotonic_millis })!.number
	for {
		for {
			now := environment.call(NativeCall{ op: .monotonic_millis })!.number
			if now - start >= main_task_timeout_ms {
				environment.log(.debug, 'foreground task timeout reached')
				paint := environment.call(NativeCall{ op: .peek_paint_message })!
				if paint.present && paint.messages.len > 0 {
					inner.process_message(&paint.messages[0])!
				}
				for {
					input := environment.call(NativeCall{ op: .peek_input_message })!
					if !input.present || input.messages.len == 0 { break }
					inner.process_message(&input.messages[0])!
				}
				dispatcher := environment.call(NativeCall{ op: .dispatcher_window, objects: [inner.owner.get().dispatcher.clone()] })!
				environment.post(Message{ hwnd: dispatcher.number, kind: .task_dispatched, wparam: inner.owner.get().validation }) or { inner.wake_posted(false)! }
				return handled(0)
			}
			runnable := inner.pop_runnable() or { break }
			_ := environment.call(NativeCall{ op: .run_runnable, objects: [runnable] })!
		}
		inner.wake_posted(false)!
		// The second pop closes the enqueue/wake race after clearing wake_posted.
		runnable := inner.pop_runnable() or { break }
		inner.wake_posted(true)!
		_ := environment.call(NativeCall{ op: .run_runnable, objects: [runnable] })!
	}
	return handled(0)
}

pub fn (inner &Inner) handle_dock_action_event(index u64) !Handled {
	guard := inner.owner.get().borrow_mut()
	if index >= u64(guard.data.dock.len) {
		drop_owned(guard)
		inner.owner.get().backend.log(.error, 'Dock menu for index ${index} not found')
		return handled(1)
	}
	original := guard.data.dock[int(index)].action.clone()
	defer { drop_owned(original) }
	drop_owned(guard)
	action := inner.owner.get().backend.object(NativeCall{ op: .action_boxed_clone, objects: [original.clone()] })!
	_ := inner.with_callback(.app_menu_action, CallbackEvent{ kind: .app_menu_action, objects: [action] })!
	return handled(0)
}

pub fn (inner &Inner) handle_power_broadcast(message &Message) !Handled {
	match message.power_event {
		.suspend { _ := inner.with_callback(.system_sleep, CallbackEvent{ kind: .system_sleep })! }
		.resume_automatic {
			_ := inner.with_callback(.system_wake, CallbackEvent{ kind: .system_wake })!
		}
		.setting_change {
			if enabled := power_saving_status(&message.power_setting) {
				mut guard := inner.owner.get().borrow_mut()
				changed := guard.data.low_power != enabled
				guard.data.low_power = enabled
				drop_owned(guard)
				if changed {
					_ := inner.with_callback(.low_power_mode_change, CallbackEvent{ kind: .low_power_mode_change })!
				}
			}
		}
		else {}
	}
	return handled(1)
}

pub fn (inner &Inner) handle_device_lost(message &Message) !Handled {
	if message.objects.len == 0 {
		return error('GPU_DEVICE_LOST requires a borrowed DirectXDevices object')
	}
	mut guard := inner.owner.get().borrow_mut()
	mut replaced := []Object{}
	if guard.data.devices.len > 0 {
		replaced << guard.data.devices.pop()
		guard.data.devices << message.objects[0].clone()
	}
	drop_owned(guard)
	drop_owned(replaced)
	return handled(0)
}
