module etwtracing

struct WprText implements Owned {
mut:
	value string
}

pub fn wpr_error_context(hresult &HResult, source &Resource) string {
	mut out := WprText{ value: 'HRESULT: ${hresult.display}' }
	runtime := source.runtime()
	if formatted := runtime.native_format_error(hresult.code, source.id()) {
		if formatted.message.len > 0 { out.value += '\n  Message: ${formatted.message}' }
		if formatted.description.len > 0 {
			out.value += '\n  Description: ${formatted.description}'
		}
		if formatted.detail.len > 0 { out.value += '\n  Detail: ${formatted.detail}' }
	}
	append_parsing_context(mut out, source)
	append_control_chain(mut out, source)
	append_automation_context(mut out, source)
	return out.value
}

fn append_parsing_context(mut out WprText, source &Resource) {
	info := source.cast(.parsing_error_info) or { return }
	defer { drop_owned(info) }
	runtime := info.runtime()
	if line := runtime.native_parsing_line(info.id()) {
		out.value += '\n  Parse error at line: ${line}'
		if column := runtime.native_parsing_column(info.id()) { out.value += ', column: ${column}' }
	}
	// Rust evaluates the complete getter array before formatting its entries.
	element_type := runtime.native_info_string(info.id(), .element_type)
	element_id := runtime.native_info_string(info.id(), .element_id)
	description := runtime.native_info_string(info.id(), .description)
	if value := element_type {
		if value.len > 0 { out.value += '\n  Element type: ${value}' }
	}
	if value := element_id {
		if value.len > 0 { out.value += '\n  Element ID: ${value}' }
	}
	if value := description {
		if value.len > 0 { out.value += '\n  Description: ${value}' }
	}
}

fn append_control_chain(mut out WprText, source &Resource) {
	info := source.cast(.control_error_info) or { return }
	defer { drop_owned(info) }
	runtime := info.runtime()
	if kind := runtime.native_control_object_type(info.id()) {
		name := match kind {
			.profile { 'Profile' }
			.collector { 'Collector' }
			.provider { 'Provider' }
			.unknown { 'Unknown' }
		}
		out.value += '\n  Object type: ${name}'
	}
	if code := runtime.native_control_hresult(info.id()) {
		out.value += '\n  Inner HRESULT: ${code.display}'
	}
	if description := runtime.native_info_string(info.id(), .description) {
		if description.len > 0 { out.value += '\n  Description: ${description}' }
	}
	if id := runtime.native_inner_error(info.id()) {
		inner := resource(runtime, .unknown, id)
		defer { drop_owned(inner) }
		out.value += '\n  Caused by:'
		append_control_chain(mut out, &inner)
	}
}

fn append_automation_context(mut out WprText, source &Resource) {
	info := source.cast(.error_info) or { return }
	defer { drop_owned(info) }
	if description := info.runtime().native_info_string(info.id(), .description) {
		if description.len > 0 { out.value += '\n  IErrorInfo: ${description}' }
	}
}

pub fn wpr_context[T](result ComResult[T], source &Resource) !T {
	if failure := result.failure {
		unknown := source.cast(.unknown) or { panic('cast to IUnknown') }
		defer { drop_owned(unknown) }
		return error(wpr_error_context(&failure, &unknown))
	}
	return result.value or { return error('missing successful COM result') }
}

fn check_wpr_call(call ComCall, source &Resource) ! {
	if failure := call.failure {
		unknown := source.cast(.unknown) or { panic('cast to IUnknown') }
		defer { drop_owned(unknown) }
		return error(wpr_error_context(&failure, &unknown))
	}
}

pub fn create_wpr(class_id ClassId, runtime &Runtime) !Resource {
	name := instance_name
	id := runtime.native_create_instance(&name, class_id, 1) or {
		return error('WPRCCreateInstance failed: ${err.msg()}')
	}
	kind := match class_id {
		.profile_collection { ResourceKind.profile_collection }
		.profile { ResourceKind.profile }
		.control_manager { ResourceKind.control_manager }
	}
	return resource(runtime, kind, id)
}

pub fn build_profile_collection(heap_pid ?u32, runtime &Runtime) !Resource {
	collection := create_wpr(.profile_collection, runtime)!
	for profile_name in builtin_profiles {
		add_builtin_profile(&collection, &profile_name, runtime)!
	}
	xml := heap_tracing_profile(heap_pid)
	heap_profile := create_wpr(.profile, runtime)!
	defer { drop_owned(heap_profile) }
	check_wpr_call(runtime.native_profile_load_string(heap_profile.id(), &xml), &heap_profile) or {
		return error('Load profile from XML string: ${err.msg()}')
	}
	check_wpr_call(runtime.native_collection_add(collection.id(), heap_profile.id(), 0), &collection) or {
		return error('Add ZedHeap profile to collection: ${err.msg()}')
	}
	return collection
}

fn add_builtin_profile(collection &Resource, profile_name &string, runtime &Runtime) ! {
	profile := create_wpr(.profile, runtime)!
	defer { drop_owned(profile) }
	empty := ''
	check_wpr_call(runtime.native_profile_load_file(profile.id(), profile_name, &empty), &profile) or {
		return error("Load built-in profile '${*profile_name}': ${err.msg()}")
	}
	check_wpr_call(runtime.native_collection_add(collection.id(), profile.id(), 0), collection) or {
		return error("Add profile '${*profile_name}' to collection: ${err.msg()}")
	}
}

struct ControlCancelGuard implements Owned, Drop {
mut:
	control Resource
	armed   bool = true
}

fn (mut guard ControlCancelGuard) abort() { guard.armed = false }

fn (mut guard ControlCancelGuard) drop() {
	if guard.armed {
		guard.armed = false
		ignored := guard.control.runtime().native_control_cancel(guard.control.id())
		drop_owned(ignored)
	}
	guard.control.drop()
}

pub fn record_etw_trace(heap_pid ?u32, socket_path &string, runtime &Runtime) ! {
	runtime.native_co_initialize_multithreaded() or { return error('COM initialization failed: ${err.msg()}') }
	id := runtime.native_connect_socket(socket_path) or { return error('Connect to parent socket: ${err.msg()}') }
	stream := resource(runtime, .socket, id)
	defer { drop_owned(stream) }
	record_etw_trace_inner(heap_pid, &stream) or {
		cause := err.msg()
		message := status_message(&StatusMessage{ kind: .error, message: cause.clone() })
		send_json(&stream, &message) or {
			failure := err.msg()
			runtime.native_log_error(&failure)
		}
		return error(cause)
	}
}

pub fn record_etw_trace_inner(heap_pid ?u32, stream &Resource) ! {
	runtime := stream.runtime()
	collection := build_profile_collection(heap_pid, runtime)!
	defer { drop_owned(collection) }
	control := create_wpr(.control_manager, runtime)!
	defer { drop_owned(control) }
	// Cancel any leftover sessions with the same name that might exist
	ignored := runtime.native_control_cancel(control.id())
	drop_owned(ignored)
	check_wpr_call(runtime.native_control_start(control.id(), collection.id()), &control) or {
		return error('Start WPR recording: ${err.msg()}')
	}
	// We must call Save or Cancel before returning or we'll leak the kernel buffers used to record the ETW session.
	mut guard := ControlCancelGuard{ control: control.clone() }
	defer { guard.drop() }
	started := status_message(&StatusMessage{ kind: .started })
	send_json(stream, &started)!
	wire := recv_json(stream, .command) or { return error('Receive command from Zed: ${err.msg()}') }
	command := decoded_command(wire)
	match command.kind {
		.cancel {
			check_wpr_call(runtime.native_control_cancel(control.id()), &control) or {
				return error('Cancel WPR recording: ${err.msg()}')
			}
			guard.abort()
			message := status_message(&StatusMessage{ kind: .cancelled })
			send_json(stream, &message) or {
				failure := err.msg()
				runtime.native_log_error(&failure)
			}
		}
		.save {
			check_wpr_call(runtime.native_control_save(control.id(), &command.output_path, collection.id()), &control) or {
				return error('Stop WPR recording: ${err.msg()}')
			}
			guard.abort()
			message := status_message(&StatusMessage{ kind: .stopped, output_path: command.output_path.clone() })
			send_json(stream, &message) or {
				failure := err.msg()
				runtime.native_log_error(&failure)
			}
		}
	}
}
