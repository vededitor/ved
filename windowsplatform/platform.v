module windowsplatform

import sync.arc

fn new_inner_state(environment &Environment, devices []Object) !InnerState {
	jump_list := environment.object(NativeCall{ op: .jump_list_new })!
	cursor := environment.call(NativeCall{ op: .load_cursor, cursor: .arrow })!
	coordinator := environment.object(NativeCall{ op: .draw_coordinator_new })!
	return InnerState{
		callbacks:        []CallbackSlot{len: int(CallbackKind.finish_launching) + 1}
		jump_list:        jump_list
		current_cursor:   if cursor.present { ?u64(cursor.number) } else { ?u64(none) }
		cursor_visible:   new_flag(true)
		draw_coordinator: coordinator
		devices:          devices
	}
}

pub fn new_inner(environment &Environment, mut context CreationContext) !Inner {
	mut devices := []Object{}
	for context.devices.len > 0 { devices << context.devices.pop() }
	state := new_inner_state(environment, devices)!
	if context.dispatchers.len == 0 { return error('missing dispatcher') }
	if context.receivers.len == 0 { return error('missing main receiver') }
	owner := arc.new(InnerCell{
		backend:    environment.clone()
		windows:    context.windows.clone()
		validation: context.validation_number
		dispatcher: context.dispatchers[0].clone()
		receiver:   context.receivers.pop()
		data:       state
	})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return Inner{ owner: owner }
}

pub fn new_platform(environment Environment, headless bool) !Platform {
	_ := environment.call(NativeCall{ op: .ole_initialize }) or { return error('unable to initialize Windows OLE: ${err.msg()}') }
	text_system := environment.object(NativeCall{
		op: if headless {
			NativeOp.noop_text_system_new
		} else {
			NativeOp.directwrite_new
		}
	}) or {
		return error('Error creating DirectWriteTextSystem: ${err.msg()}')
	}
	queue := environment.call(NativeCall{ op: .priority_queue_new })!
	if queue.objects.len < 2 {
		return error('PriorityQueueReceiver.new did not return sender and receiver')
	}
	validation := environment.call(NativeCall{ op: .random_validation, values: [u64(sizeof(voidptr) * 8)] })!.number
	windows := new_window_collection()
	register_platform_window_class(&environment)
	mut context := CreationContext{
		windows:           windows.downgrade()
		validation_number: validation
		senders:           [queue.objects[0].clone()]
		receivers:         [queue.objects[1].clone()]
	}
	mut create_error := ''
	// The adapter creates a hidden top-level WS_EX_TOOLWINDOW, invoking the local
	// WM_NCCREATE implementation synchronously with this borrowed context.
	spec := PlatformWindowSpec{ extended_style: 0x80, class_name: platform_window_class_name }
	handle := environment.owner.get().create_window(&environment.owner.get().resource, &environment, &spec, mut context) or {
		create_error = err.msg()
		u64(0)
	}
	if context.errors.len > 0 { return error(context.errors[0]) }
	if context.inners.len == 0 { return error('CreateWindowExW did not run correctly') }
	inner := context.inners.pop()
	power_status := environment.call(NativeCall{ op: .get_system_power_status }) or {
		environment.log(.warn, 'Failed to query Windows battery saver status: ${err.msg()}')
		NativeReply{}
	}
	if power_status.present {
		mut guard := inner.owner.get().borrow_mut()
		guard.data.low_power = power_status.number == 1
		drop_owned(guard)
	}
	if context.dispatchers.len == 0 { return error('CreateWindowExW did not run correctly') }
	dispatcher := context.dispatchers.pop()
	if create_error.len > 0 { return error(create_error) }
	option := environment.call(NativeCall{ op: .environment_variable, strings: ['GPUI_DISABLE_DIRECT_COMPOSITION'] }) or { NativeReply{} }
	disabled := option.text == 'true' || option.text == '1'
	background := environment.object(NativeCall{ op: .background_executor_new, objects: [dispatcher.clone()] })!
	foreground := environment.object(NativeCall{ op: .foreground_executor_new, objects: [dispatcher.clone()] })!
	mut helpers := []Object{}
	if !headless {
		helpers << environment.object(NativeCall{ op: .drop_target_helper_new }) or { return error('Error creating drop target helper: ${err.msg()}') }
	}
	icon := if headless { u64(0) } else { load_icon(&environment) or { 0 } }
	package_identity := has_package_identity(&environment)
	notifications := environment.object(NativeCall{ op: .notification_state_new })!
	owner := arc.new(PlatformCell{
		backend:                    environment
		inner:                      inner
		windows:                    windows
		foreground:                 foreground
		background:                 background
		text:                       text_system
		headless:                   headless
		icon:                       icon
		handle:                     handle
		drop_target_helpers:        helpers
		invalidate:                 new_flag(false)
		disable_direct_composition: disabled
		has_package_identity:       package_identity
		notifications:              notifications
	})
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
	return Platform{ owner: owner }
}

pub fn window_procedure(environment &Environment, message &Message, mut context CreationContext) !i64 {
	if message.kind == .nc_create {
		if context.senders.len == 0 {
			context.errors << 'missing main sender'
			return 0
		}
		sender := context.senders.pop()
		dispatcher := environment.object(NativeCall{ op: .dispatcher_new, hwnd: message.hwnd, values: [context.validation_number], objects: [sender.clone()] }) or {
			context.errors << err.msg()
			return 0
		}
		context.dispatchers << dispatcher
		inner := new_inner(environment, mut context) or {
			context.errors << err.msg()
			return 0
		}
		environment.owner.get().set_userdata(&environment.owner.get().resource, message.hwnd, inner.downgrade())!
		context.inners << inner
		return environment.default_proc(message)
	}
	// Native ABI bridges must abort on an escaping V panic, matching the Rust
	// debug unwind barrier; ordinary imported-operation errors remain explicit.
	weak := environment.owner.get().get_userdata(&environment.owner.get().resource, message.hwnd) or { return environment.default_proc(message) }
	result := if inner := weak.upgrade() {
		inner.handle_msg(message)!
	} else {
		environment.default_proc(message)!
	}
	if message.kind == .nc_destroy {
		if removed := environment.owner.get().take_userdata(&environment.owner.get().resource, message.hwnd) {
			drop_owned(removed)
		}
	}
	return result
}

pub fn (platform &Platform) window_from_hwnd(hwnd u64) ?WindowRecord {
	return platform.owner.get().inner.window_from_hwnd(hwnd)
}

pub fn (platform &Platform) post_message(kind MessageKind, wparam u64, lparam i64) {
	guard := platform.owner.get().windows.owner.get().borrow_read()
	defer { drop_owned(guard) }
	for index in 0 .. guard.data.windows.len {
		platform.owner.get().backend.post(Message{ hwnd: guard.data.windows[index].handle, kind: kind, wparam: wparam, lparam: lparam }) or { platform.owner.get().backend.log(.error, err.msg()) }
	}
}

pub fn (platform &Platform) generate_creation_info() WindowCreationInfo {
	mut guard := platform.owner.get().inner.owner.get().borrow_mut()
	if guard.data.devices.len == 0 || platform.owner.get().drop_target_helpers.len == 0 {
		guard.drop()
		panic('window creation requires DirectX devices and drop target helper')
	}
	info := WindowCreationInfo{
		icon:                       platform.owner.get().icon
		executor:                   platform.owner.get().foreground.clone()
		current_cursor:             guard.data.current_cursor
		cursor_visible:             guard.data.cursor_visible.clone()
		drop_target_helper:         platform.owner.get().drop_target_helpers[0].clone()
		validation_number:          platform.owner.get().inner.owner.get().validation
		main_receiver:              platform.owner.get().inner.owner.get().receiver.clone()
		platform_window_handle:     platform.owner.get().handle
		disable_direct_composition: platform.owner.get().disable_direct_composition
		directx_devices:            guard.data.devices[0].clone()
		invalidate_devices:         platform.owner.get().invalidate.clone()
		draw_coordinator:           guard.data.draw_coordinator.clone()
	}
	drop_owned(guard)
	return info
}

pub fn (platform &Platform) find_current_active_window() ?u64 {
	reply := platform.owner.get().backend.call(NativeCall{ op: .get_active_window }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return none
	}
	if reply.number == 0 { return none }
	guard := platform.owner.get().windows.owner.get().borrow_read()
	defer { drop_owned(guard) }
	for index in 0 .. guard.data.windows.len {
		if guard.data.windows[index].handle == reply.number { return reply.number }
	}
	return none
}

pub fn (platform &Platform) is_windowed() bool {
	guard := platform.owner.get().inner.owner.get().borrow_mut()
	result := guard.data.devices.len > 0
	drop_owned(guard)
	return result
}

pub fn (platform &Platform) set_initial_windowing(request WindowingRequest) {
	mut guard := platform.owner.get().borrow_mut()
	guard.data.initial = [request]
	drop_owned(guard)
}

pub fn (platform &Platform) connect_initially() {
	mut guard := platform.owner.get().borrow_mut()
	mut requests := []WindowingRequest{}
	if guard.data.initial.len > 0 { requests << guard.data.initial.pop() }
	drop_owned(guard)
	if requests.len == 0 {
		detected := platform.owner.get().backend.call(NativeCall{ op: .graphical_environment }) or { panic(err) }
		requests << WindowingRequest{ mode: .windowed, environment: detected.environment }
	}
	if requests[0].mode == .headless { return }
	check_can_show_windows(&platform.owner.get().backend, &requests[0].environment) or {
		platform.owner.get().backend.log(.info, 'starting headless: ${err.msg()}')
		return
	}
	platform.attach_gpu() or { panic('failed to initialize DirectX: ${err.msg()}') }
}

pub fn (platform &Platform) request_windowing(request WindowingRequest) Task {
	environment := &platform.owner.get().backend
	if platform.owner.get().headless {
		return failed_task(environment, "a platform created headless can't switch windowing modes")
	}
	windowed := platform.is_windowed()
	if request.mode == .headless {
		if !windowed { return failed_task(environment, 'already headless') }
		platform.detach_gpu()
	} else {
		if windowed { return failed_task(environment, 'already windowed') }
		check_can_show_windows(environment, &request.environment) or { return failed_task(environment, err.msg()) }
		platform.attach_gpu() or { return failed_task(environment, err.msg()) }
	}
	return ready_task(environment, TaskResult{})
}

pub fn (platform &Platform) graphical_environment() ?GraphicalEnvironment {
	if !platform.is_windowed() { return none }
	reply := platform.owner.get().backend.call(NativeCall{ op: .graphical_environment }) or {
		platform.owner.get().backend.log(.error, err.msg())
		return none
	}
	return reply.environment
}

@[markused]
fn (mut platform Platform) drop() {
	if platform.closed { return }
	platform.closed = true
	mut guard := platform.owner.get().borrow_mut()
	mut stops := []Flag{}
	for guard.data.stops.len > 0 { stops << guard.data.stops.pop() }
	suspends := guard.data.suspend_handles.clone()
	powers := guard.data.power_handles.clone()
	guard.data.suspend_handles.clear()
	guard.data.power_handles.clear()
	drop_owned(guard)
	for index in 0 .. stops.len { stops[index].store(true) }
	for handle in suspends {
		platform.owner.get().backend.log_call(NativeCall{ op: .unregister_suspend_resume, hwnd: handle })
	}
	for handle in powers {
		platform.owner.get().backend.log_call(NativeCall{ op: .unregister_power_setting, hwnd: handle })
	}
	platform.owner.get().backend.log_call(NativeCall{ op: .destroy_window, hwnd: platform.owner.get().handle })
	platform.owner.get().backend.log_call(NativeCall{ op: .ole_uninitialize })
	platform.owner.drop()
}
