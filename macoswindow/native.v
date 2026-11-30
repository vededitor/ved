// SPDX-License-Identifier: Apache-2.0
module macoswindow

fn missing_native_call(call &NativeCall) !NativeReply {
	return error('missing ${call.domain} adapter: ${call.name}')
}

fn missing_schedule(task Task) ! {
	return error('missing foreground/timer executor for ${task.kind}')
}

fn default_log(level string, message string) { eprintln('macoswindow ${level}: ${message}') }

fn log_runtime(runtime &Runtime, level string, message string) {
	runtime.core.get().host.log(level, message)
}

fn log_window(window &WindowRef, level string, message string) {
	log_runtime(&window.core.get().runtime, level, message)
}

fn host_call(runtime &Runtime, call NativeCall) !NativeReply {
	return runtime.core.get().host.call(&call)
}

fn invoke(window &WindowRef, call NativeCall) !NativeReply {
	mut request := call
	if request.state.len == 0 { request.state << clone_window_state(window) }
	return window.core.get().runtime.core.get().host.call(&request)
}

fn native_boolean(runtime &Runtime, target u64, name string) !bool {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.boolean
}

fn native_integer(runtime &Runtime, target u64, name string) !i64 {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.integer
}

fn native_number(runtime &Runtime, target u64, name string) !f64 {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.number
}

fn native_text(runtime &Runtime, target u64, name string) !string {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.text.clone()
}

fn native_rect(runtime &Runtime, target u64, name string) !Rect {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.rect
}

fn native_objects(runtime &Runtime, target u64, name string) ![]NativeHandle {
	result := host_call(runtime, NativeCall{ target: target, name: name })!
	return result.objects.clone()
}

fn required_object(runtime &Runtime, call NativeCall) !NativeHandle {
	result := host_call(runtime, call)!
	mut values := result.objects.clone()
	if values.len == 0 { return error('native operation did not return its required owner') }
	return values.pop()
}

fn window_id(window &WindowRef) u64 {
	core := window.core.get()
	rlock core.state {
		return core.state.native_window_id
	}
}

fn view_id(window &WindowRef) u64 {
	core := window.core.get()
	rlock core.state {
		return core.state.native_view_id
	}
}

fn native_window_owners(window &WindowRef) []NativeHandle {
	core := window.core.get()
	rlock core.state {
		return core.state.native_window.clone()
	}
}

fn native_view_owners(window &WindowRef) []NativeHandle {
	core := window.core.get()
	rlock core.state {
		return core.state.native_view.clone()
	}
}

fn frame_owners(window &WindowRef) []NativeHandle {
	core := window.core.get()
	rlock core.state {
		return core.state.frame_source.clone()
	}
}

fn renderer_owners(window &WindowRef) []NativeHandle {
	core := window.core.get()
	rlock core.state {
		return core.state.renderer.clone()
	}
}

fn schedule(window &WindowRef, kind TaskKind, size Size, integers []i64, booleans []bool) ! {
	core := window.core.get()
	task := Task{ kind: kind, runtime: clone_runtime(&core.runtime), state: [clone_window_state(window)], closed: [core.closed.clone()], size: size, integers: integers, booleans: booleans }
	core.runtime.core.get().host.schedule(task)!
}

fn send_native(window &WindowRef, name string) ! {
	invoke(window, NativeCall{ target: window_id(window), name: name })!
}

fn renderer_call(window &WindowRef, name string, booleans []bool, size Size) !NativeReply {
	owners := renderer_owners(window)
	if owners.len == 0 { return error('window renderer has been destroyed') }
	return invoke(window, NativeCall{ domain: .renderer, target: owners[0].id, objects: owners, name: name, booleans: booleans, size: size })
}

fn take_callback(window &WindowRef, kind CallbackKind) []Callback {
	core := window.core.get()
	lock core.state {
		values := core.state.callbacks[int(kind)].values.clone()
		core.state.callbacks[int(kind)].values.clear()
		return values
	}
}

fn put_callback(window &WindowRef, kind CallbackKind, callbacks []Callback) {
	core := window.core.get()
	lock core.state {
		core.state.callbacks[int(kind)].values = callbacks
	}
}

fn set_callback(window &WindowRef, kind CallbackKind, callback Callback) {
	put_callback(window, kind, [callback])
}

fn call_callback(window &WindowRef, event CallbackEvent, restore bool) ![]CallbackReply {
	mut callbacks := take_callback(window, event.kind)
	if callbacks.len == 0 { return []CallbackReply{} }
	callback := callbacks.pop()
	result := callback.call(callback.owner.id, &event) or {
		if restore { put_callback(window, event.kind, [callback]) }
		return err
	}
	if restore { put_callback(window, event.kind, [callback]) }
	return [result]
}

fn signal_now(window &WindowRef) !NativeReply {
	result := invoke(window, NativeCall{ domain: .clock, name: 'PlatformFrameSignal.capture' })!
	return result
}

fn native_style(runtime &Runtime, target u64) !WindowStyle {
	reply := host_call(runtime, NativeCall{ target: target, name: 'styleMask' })!
	return reply.style
}

// Rust Drop cannot stop between release operations. Native bridge failures are
// collected while all remaining source cleanup steps are still attempted.
fn cleanup_host_call(runtime &Runtime, call NativeCall, mut errors []string) {
	reply := host_call(runtime, call) or {
		errors << err.msg()
		return
	}
	_ = reply.present
}

fn cleanup_invoke(window &WindowRef, call NativeCall, mut errors []string) {
	reply := invoke(window, call) or {
		errors << err.msg()
		return
	}
	_ = reply.present
}

fn report_cleanup_errors(errors &[]string) ! {
	if errors.len > 0 { return error(errors[0].clone()) }
}
