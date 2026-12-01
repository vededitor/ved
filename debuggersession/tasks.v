// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

pub fn task_outcome(task &Task) Outcome {
	core := task.core.get()
	rlock core.storage {
		return core.storage.values[0].outcome.clone()
	}
}

pub fn poll_task(task &Task) Outcome {
	core := task.core.get()
	lock core.storage {
		if !core.storage.values[0].done { advance_task(mut core.storage.values[0], &core.host) }
		if core.storage.values[0].done && core.storage.values[0].log_errors {
			core.storage.values[0].log_errors = false
			if !core.storage.values[0].outcome.ok {
				log_message(&core.host, .error, core.storage.values[0].outcome.error)
			}
		}
		return core.storage.values[0].outcome.clone()
	}
}

fn finish_task(mut data TaskState, result Outcome) {
	data.outcome = result.clone()
	data.done = true
	// A completed Shared future retains only its result. Dropping a pending future
	// instead releases these same captures and cancels the owned receivers/children.
	data.receivers.clear()
	data.requests.clear()
	data.children.clear()
	data.commands.clear()
	data.handles.clear()
	data.captures.clear()
	data.weak_handles.clear()
	data.sessions.clear()
	data.parents.clear()
	data.running.clear()
	data.forward_process.clear()
	data.companion_process.clear()
	data.background.clear()
	data.args = Arguments{}
	data.result = Reply{}
	data.texts.clear()
	data.numbers.clear()
	data.signed.clear()
	data.flags.clear()
	data.paths.clear()
	data.errors.clear()
	data.raw_breakpoints.clear()
	data.binary = DebugBinary{}
	data.capabilities = Capabilities{}
	data.filters.clear()
	data.defaults.clear()
	data.messages.clear()
	data.launch.clear()
	data.kill.clear()
	data.server_request.clear()
	data.versions.clear()
	data.forwards.clear()
}

fn detach_and_log_task(task Task) {
	core := task.core.get()
	lock core.storage {
		core.storage.values[0].log_errors = true
	}
	detach_task(task.clone())
}

fn finish_ok(mut data TaskState, reply Reply) {
	finish_task(mut data, Outcome{ ready: true, reply: reply.clone() })
}

fn finish_error(mut data TaskState, message string) {
	finish_task(mut data, Outcome{ ready: true, ok: false, error: message.clone() })
}

fn finish_none(mut data TaskState) { finish_task(mut data, Outcome{ ready: true, present: false }) }

fn poll_receiver(host &Host, receiver &Native) Reply {
	reply := host.poll(host.context_id, receiver) or { return Reply{ state: .failed, error: err.msg() } }
	return retain_reply(&reply, host)
}

fn poll_awaited_request(mut data TaskState, host &Host) Reply {
	reply := poll_receiver(host, &data.receivers[0])
	if reply.state != .pending {
		data.receivers.clear()
		data.requests.clear()
	}
	return reply.clone()
}

fn await_request(mut data TaskState, host &Host, request Request) Reply {
	if data.receivers.len > 0 { return poll_awaited_request(mut data, host) }
	reply := call(host, &request) or { return Reply{ state: .failed, error: err.msg() } }
	if reply.state == .pending {
		if reply.handles.len != 1 || reply.handles[0].kind != .receiver {
			return Reply{ state: .failed, error: 'pending native operation must return one owning receiver' }
		}
		data.receivers = reply.handles.clone()
		data.requests = [request.clone()]
	}
	return reply.clone()
}

fn await_child(mut data TaskState, index int) Outcome {
	assert index >= 0 && index < data.children.len
	return task_outcome(&data.children[index])
}

fn ready_error(host &Host, message string) Task {
	return ready_task(host, Outcome{ ready: true, ok: false, error: message.clone() })
}

fn direct_request(running &RunningMode, command Command, host &Host) Task {
	return new_task(TaskState{ kind: .request, direct: true, commands: [command.clone()], handles: running.client.clone() }, host)
}

fn no_adapter_request_error(host &Host, command &Command) Task {
	debug := debug_command(command, host)
	return ready_error(host, 'no adapter running to send request: ${debug}')
}

fn state_request_dap(state &State, command Command, host &Host) Task {
	if state.running.len == 0 {
		return no_adapter_request_error(host, &command)
	}
	return direct_request(&state.running[0], command, host)
}

pub fn request_dap(session &Session, command Command) Task {
	core := session.core.get()
	rlock core.storage {
		return state_request_dap(&core.storage.values[0], command, &core.host)
	}
}

fn debug_command(command &Command, host &Host) string {
	reply := sync_call(host, Request{ op: .debug_format, commands: [command.clone()], texts: ['command'] })
	return reply.result.clone()
}

fn supported(command &Command, capabilities &Capabilities, host &Host) bool {
	reply := sync_call(host, Request{ op: .command_supported, commands: [command.clone()], capabilities: [capabilities.clone()] })
	return reply.flags.len > 0 && reply.flags[0]
}

fn request_inner(state &State, command Command, callback CallbackKind, host &Host, target &WeakSession, captures Natives) Task {
	mut data := TaskState{ kind: .request, sessions: [target.clone()], commands: [command.clone()], callback: callback, args: command_arguments(&command), captures: captures.values.clone() }
	if !supported(&command, &state.capabilities, host) {
		log_message(host, .warn, "Attempted to send a DAP request that isn't supported: ${debug_command(&command, host)}")
		data.result = Reply{ state: .failed, error: "Couldn't complete request because it's not supported" }
		data.command_stage = 3
	} else if state.running.len == 0 {
		data.result = Reply{ state: .failed, error: 'no adapter running to send request: ${debug_command(&command, host)}' }
		data.command_stage = 3
	} else {
		data.children = [direct_request(&state.running[0], command.clone(), host)]
	}
	// enqueue is deferred. Even unsupported processing executes on a later turn.
	return new_task(data.clone(), host)
}

pub fn request(session &Session, command Command, callback CallbackKind) Task {
	core := session.core.get()
	target := downgrade_session(session)
	rlock core.storage {
		return request_inner(&core.storage.values[0], command, callback, &core.host, &target, Natives{})
	}
}

fn poll_command(mut data TaskState, host &Host) Reply {
	if data.command_stage == 3 { return data.result.clone() }
	if data.command_stage == 0 {
		converted := sync_call(host, Request{ op: .command_to_dap, commands: data.commands.clone() })
		if converted.state == .failed {
			data.command_stage = 3
			data.result = converted.clone()
			return converted.clone()
		}
		data.result = converted.clone()
		data.command_stage = 1
	}
	if data.command_stage == 1 {
		response := await_request(mut data, host, Request{ op: .client_request, handles: data.handles.clone(), commands: data.commands.clone(), replies: [data.result.clone()] })
		if response.state == .pending { return response.clone() }
		if response.state == .failed {
			data.command_stage = 3
			data.result = response.clone()
			return response.clone()
		}
		data.result = response.clone()
		data.command_stage = 2
	}
	converted := sync_call(host, Request{ op: .command_from_dap, commands: data.commands.clone(), replies: [data.result.clone()] })
	data.result = converted.clone()
	data.command_stage = 3
	return converted.clone()
}

fn poll_request_task(mut data TaskState, host &Host) {
	if data.direct {
		response := poll_command(mut data, host)
		if response.state == .pending { return }
		if response.state == .failed {
			finish_error(mut data, response.error.clone())
		} else {
			finish_ok(mut data, response.clone())
		}
		return
	}
	response := request_result(&data)
	if response.state == .pending { return }
	if data.sessions.len == 0 {
		finish_none(mut data)
		return
	}
	targets := upgrade_session(&data.sessions[0])
	if targets.values.len == 0 {
		finish_none(mut data)
		return
	}
	core := targets.values[0].core.get()
	mut result := Outcome{ ready: true, present: false }
	lock core.storage {
		result = process_response(mut core.storage.values[0], &data, host, &data.sessions[0], &response)
	}
	if data.cache_result { finish_none(mut data) } else { finish_task(mut data, result.clone()) }
}

fn request_result(data &TaskState) Reply {
	if data.command_stage == 3 { return data.result.clone() }
	result := task_outcome(&data.children[0])
	if !result.ready { return Reply{ state: .pending } }
	if !result.ok { return Reply{ state: .failed, error: result.error.clone() } }
	return result.reply.clone()
}

// session.rs:L1661
// Ensure an idempotent command has a cached request in flight, sending it only
// when no equivalent concrete command is already cached.
fn fetch_state(mut state State, command Command, callback CallbackKind, host &Host, target &WeakSession, captures Natives) {
	assert command.core.get().cacheable, 'Only requests marked as cacheable should invoke fetch'
	type_key := command_type(&command)
	if (!thread_states_any_stopped(&state.active_snapshot.thread_states) && type_key != CommandKind.threads.str()) || state.selected_snapshot_index.present || state.terminated {
		return
	}
	if type_key !in state.request_types { state.request_types << type_key.clone() }
	for entry in state.requests {
		if cacheable_dyn_eq(&entry.slot.command, &command, host) { return }
	}
	task := request_inner(&state, command.clone(), callback, host, target, captures)
	core := task.core.get()
	lock core.storage {
		core.storage.values[0].cache_result = true
	}
	shared_task := new_task(TaskState{ kind: .cache_wait, children: [task.clone()] }, host)
	state.requests << CachedRequest{ slot: RequestSlot{ command: command.clone() }, task: shared_task.clone() }
	notify(host, target)
}

pub fn fetch(session &Session, command Command, callback CallbackKind) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		fetch_state(mut core.storage.values[0], command, callback, &core.host, &target, Natives{})
	}
}

fn invalidate_type_state(mut state State, type_key string) {
	mut kept := []CachedRequest{}
	for entry in state.requests {
		if command_type(&entry.slot.command) != type_key { kept << entry.clone() }
	}
	state.requests = kept.clone()
	state.request_types = state.request_types.filter(it != type_key)
}

pub fn invalidate_command_type(session &Session, type_key string) {
	core := session.core.get()
	lock core.storage {
		invalidate_type_state(mut core.storage.values[0], type_key)
	}
}

fn invalidate_key_state(mut state State, key &Command, host &Host) {
	mut kept := []CachedRequest{}
	for entry in state.requests {
		if !cacheable_dyn_eq(&entry.slot.command, key, host) { kept << entry.clone() }
	}
	state.requests = kept.clone()
	// Rust leaves the outer TypeId bucket present even when its final key is removed.
}

pub fn invalidate_state(session &Session, key &RequestSlot) {
	core := session.core.get()
	lock core.storage {
		invalidate_key_state(mut core.storage.values[0], &key.command, &core.host)
	}
}

fn clear_running_memory(state &State, host &Host) {
	if state.running.len > 0 {
		effect(host, Request{ op: .memory_clear, handles: state.memory.clone(), args: Arguments{ opaque: state.running[0].executor.clone() } })
	}
}

fn clear_memory(state &State, host &Host) {
	executor := sync_call(host, Request{ op: .background_executor })
	effect(host, Request{ op: .memory_clear, handles: state.memory.clone(), args: Arguments{ opaque: executor.handles.clone() } })
}

fn invalidate_generic_state(mut state State, host &Host) {
	for kind in [CommandKind.modules, .loaded_sources, .threads, .data_breakpoint_info, .read_memory] {
		invalidate_type_state(mut state, kind.str())
	}
	clear_running_memory(&state, host)
}

pub fn invalidate_generic(session &Session) {
	core := session.core.get()
	lock core.storage {
		invalidate_generic_state(mut core.storage.values[0], &core.host)
	}
}

fn advance_task(mut data TaskState, host &Host) {
	match data.kind {
		.ready { finish_task(mut data, data.outcome.clone()) }
		.request { poll_request_task(mut data, host) }
		.map_optional { poll_optional_map(mut data, host) }
		.cache_wait {
			result := await_child(mut data, 0)
			if result.ready { finish_none(mut data) }
		}
		.unset_breakpoints, .breakpoint_path, .source_breakpoints {
			poll_breakpoints(mut data, host)
		}
		.running_new, .boot, .messages, .console, .initialize, .configure, .initialization,
		.reconnect, .try_join {
			poll_startup(mut data, host)
		}
		.run_to_position, .terminal_request, .response, .restart, .shutdown, .hover, .load_hover,
		.watcher, .evaluate, .app_quit {
			poll_session_task(mut data, host)
		}
		.launch_browser, .kill_browser, .spawn_companion, .get_companion, .scan_companion,
		.log_result, .install_companion,
		.wait_process, .stderr_lines, .companion_status {
			poll_companion(mut data, host)
		}
	}
}

fn source_executor(data &TaskState) ExecutorKind {
	if data.kind == .request && data.direct { return .background }
	if data.kind in [.unset_breakpoints, .source_breakpoints, .try_join, .map_optional, .cache_wait,
		.response, .app_quit, .scan_companion, .install_companion] {
		return .background
	}
	return .foreground
}

pub fn task_executor(task &Task) ExecutorKind {
	core := task.core.get()
	rlock core.storage {
		return core.storage.values[0].executor
	}
}

fn map_optional_task(child Task, callback CallbackKind, host &Host) Task {
	return new_task(TaskState{ kind: .map_optional, children: [child.clone()], callback: callback }, host)
}

fn poll_optional_map(mut data TaskState, host &Host) {
	result := await_child(mut data, 0)
	if !result.ready { return }
	if !result.present {
		if data.callback == .completions {
			finish_error(mut data, 'failed to fetch completions')
		} else {
			finish_none(mut data)
		}
		return
	}
	if data.callback == .data_size {
		parsed := sync_call(host, Request{ op: .parse_u64, texts: [result.reply.result.clone()] })
		if parsed.numbers.len == 0 {
			finish_none(mut data)
		} else {
			finish_ok(mut data, parsed.clone())
		}
	} else if data.callback == .memory_reference && result.reply.memory_reference.len == 0 {
		finish_none(mut data)
	} else {
		finish_ok(mut data, result.reply.clone())
	}
}
