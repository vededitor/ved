// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

pub fn client_source(path string, host &Host) Source {
	parts := sync_call(host, Request{ op: .path_parts, texts: [path.clone()] })
	return Source{ name: parts.texts.clone(), path: [parts.result.clone()] }
}

pub fn running_worktree(running &RunningMode) WeakNatives {
	return WeakNatives{ values: running.worktree.clone() }
}

fn paths_equal(a string, b string, host &Host) bool {
	reply := sync_call(host, Request{ op: .path_equal, texts: [a.clone(), b.clone()] })
	return reply.flags.len > 0 && reply.flags[0]
}

pub fn running_unset_breakpoints_from_paths(running &RunningMode, paths []string, host &Host) Task {
	mut data := TaskState{ kind: .unset_breakpoints }
	for path in paths {
		command := new_command(.set_breakpoints, Arguments{ source: [client_source(path, host)] }, false)
		data.children << direct_request(running, command, host)
	}
	return new_task(data.clone(), host)
}

fn breakpoint_path_task(running &RunningMode, path BreakpointPath, modified OptBool, store &Native, session_id u64, log_failure bool, host &Host) Task {
	command := new_command(.set_breakpoints, Arguments{ source: [client_source(path.path, host)], source_modified: modified, breakpoints: path.breakpoints.clone() }, false)
	return new_task(TaskState{ kind: .breakpoint_path, children: [direct_request(running, command, host)], weak_handles: [downgrade_native(store)], numbers: [session_id], paths: [path.clone()], flags: [log_failure] }, host)
}

pub fn running_send_breakpoints_from_path(running &RunningMode, path string, reason BreakpointReason, store &Native, session_id u64, host &Host) Task {
	sources := sync_call(host, Request{ op: .source_breakpoints, handles: [store.clone()], texts: [path.clone()] })
	raw := sync_call(host, Request{ op: .raw_breakpoints, handles: [store.clone()], texts: [path.clone()] })
	mut enabled := []SourceBreakpoint{}
	for entry in sources.paths {
		for breakpoint in entry.breakpoints {
			if breakpoint.enabled { enabled << breakpoint.clone() }
		}
	}
	if running.tmp_breakpoint.len > 0 && paths_equal(running.tmp_breakpoint[0].path, path, host) {
		enabled << running.tmp_breakpoint[0].clone()
	}
	mut originals := []RawBreakpoint{}
	for breakpoint in raw.raw_breakpoints {
		if breakpoint.enabled { originals << breakpoint.clone() }
	}
	return breakpoint_path_task(running, BreakpointPath{ path: path.clone(), breakpoints: enabled.clone(), raw: originals.clone() }, OptBool{ present: true, value: reason == .file_saved }, store, session_id, true, host)
}

pub fn running_send_exception_breakpoints(running &RunningMode, filters []ExceptionFilter, supports_options bool, host &Host) Task {
	return direct_request(running, new_command(.set_exception_breakpoints, Arguments{ exception_filters: filters.clone(), use_filter_options: supports_options }, false), host)
}

pub fn running_send_source_breakpoints(running &RunningMode, ignore bool, store &Native, session_id u64, host &Host) Task {
	sources := sync_call(host, Request{ op: .all_source_breakpoints, handles: [store.clone()] })
	raw := sync_call(host, Request{ op: .raw_breakpoints, handles: [store.clone()] })
	if host.debug_assertions {
		assert sources.paths.len == raw.paths.len
	}
	mut data := TaskState{ kind: .source_breakpoints }
	for path in sources.paths {
		mut enabled := []SourceBreakpoint{}
		if !ignore {
			for bp in path.breakpoints { if bp.enabled { enabled << bp.clone() } }
		}
		mut originals := []RawBreakpoint{}
		for raw_path in raw.paths {
			if paths_equal(raw_path.path, path.path, host) {
				for bp in raw_path.raw { if bp.enabled { originals << bp.clone() } }
				break
			}
		}
		input := BreakpointPath{ path: path.path.clone(), breakpoints: enabled.clone(), raw: originals.clone() }
		data.paths << input.clone()
		data.children << breakpoint_path_task(running, input, OptBool{ present: true }, store, session_id, false, host)
	}
	return new_task(data.clone(), host)
}

fn poll_breakpoints(mut data TaskState, host &Host) {
	if data.kind == .breakpoint_path {
		result := await_child(mut data, 0)
		if !result.ready { return }
		if !result.ok {
			if data.flags[0] {
				log_message(host, .warn, 'Set breakpoints request failed for path: ${result.error}')
				finish_ok(mut data, Reply{})
				return
			}
			finish_error(mut data, result.error.clone())
			return
		}
		mut verified := []VerifiedBreakpoint{}
		count := if result.reply.breakpoints.len < data.paths[0].raw.len {
			result.reply.breakpoints.len
		} else {
			data.paths[0].raw.len
		}
		for index in 0 .. count {
			bp := result.reply.breakpoints[index].clone()
			if bp.id.present {
				verified << VerifiedBreakpoint{ raw: data.paths[0].raw[index].clone(), id: bp.id.value, verified: bp.verified }
			}
		}
		stores := upgrade_native(&data.weak_handles[0])
		if stores.values.len > 0 {
			_ = call_owned(host, Request{ op: .mark_verified, handles: [stores.values[0].clone()], numbers: data.numbers.clone(), texts: [data.paths[0].path.clone()], verified: verified.clone() }) or { Reply{ state: .failed, error: err.msg() } }
		}
		finish_ok(mut data, Reply{})
		return
	}
	mut all_ready := true
	mut errors := []PathError{}
	for index in 0 .. data.children.len {
		result := await_child(mut data, index)
		if !result.ready {
			all_ready = false
			continue
		}
		if !result.ok && data.kind == .source_breakpoints {
			errors << PathError{ path: data.paths[index].path.clone(), error: result.error.clone() }
		}
	}
	if !all_ready { return }
	if data.kind == .unset_breakpoints {
		for child in data.children {
			result := task_outcome(&child)
			if !result.ok {
				log_message(host, .warn, 'Set breakpoints request failed: ${result.error}')
			}
		}
		// The source joins and logs unit-returning unset requests. Only the bulk
		// source-breakpoint operation below constructs a path-error map.
		finish_ok(mut data, Reply{})
		return
	}
	ordered := sync_call(host, Request{ op: .error_map_order, replies: [Reply{ errors: errors.clone() }] })
	finish_ok(mut data, Reply{ errors: ordered.errors.clone() })
}

pub fn handle_breakpoint_store_event(session &Session, kind BreakpointStoreEventKind, paths []string, reason BreakpointReason) {
	core := session.core.get()
	lock core.storage {
		state := &core.storage.values[0]
		if state.ignore_breakpoints || state.running.len == 0 || state.breakpoint_store.len == 0 {
			return
		}
		match kind {
			.updated {
				for path in paths {
					task := running_send_breakpoints_from_path(&state.running[0], path, reason, &state.breakpoint_store[0], state.id, &core.host)
					detach_task(task)
				}
			}
			.cleared {
				task := running_unset_breakpoints_from_paths(&state.running[0], paths.clone(), &core.host)
				detach_task(task)
			}
			.set_debug_lines, .clear_debug_lines {}
		}
	}
}

pub fn ignore_breakpoints(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].ignore_breakpoints
	}
}

pub fn toggle_ignore_breakpoints(session &Session) Task {
	return set_ignore_breakpoints(session, !ignore_breakpoints(session))
}

pub fn set_ignore_breakpoints(session &Session, ignore bool) Task {
	core := session.core.get()
	lock core.storage {
		mut state := &core.storage.values[0]
		if state.ignore_breakpoints == ignore {
			return ready_task(&core.host, Outcome{ ready: true })
		}
		state.ignore_breakpoints = ignore
		if state.running.len == 0 {
			// session.rs:L2011
			// TODO(debugger): Propagate the change downstream and send it upstream.
			panic('unimplemented: propagate breakpoint changes while booting')
		}
		assert state.breakpoint_store.len == 1
		return running_send_source_breakpoints(&state.running[0], ignore, &state.breakpoint_store[0], state.id, &core.host)
	}
}

pub fn data_breakpoints(session &Session) BreakpointStates {
	state := state_snapshot(session)
	mut keys := state.data_breakpoints.keys()
	keys.sort()
	mut entries := []DataBreakpointState{}
	for key in keys { entries << state.data_breakpoints[key].clone() }
	return BreakpointStates{ values: entries.clone() }
}

pub fn exception_breakpoints(session &Session) ExceptionEntries {
	state := state_snapshot(session)
	mut keys := state.exception_breakpoints.keys()
	keys.sort()
	mut entries := []ExceptionEntry{}
	for key in keys { entries << state.exception_breakpoints[key].clone() }
	return ExceptionEntries{ values: entries.clone() }
}

fn send_exception_breakpoints_state(state &State, host &Host) {
	if state.running.len == 0 {
		if host.debug_assertions { panic('Not implemented') }
		return
	}
	mut keys := state.exception_breakpoints.keys()
	keys.sort()
	mut filters := []ExceptionFilter{}
	for key in keys {
		entry := state.exception_breakpoints[key].clone()
		if entry.enabled { filters << entry.filter.clone() }
	}
	task := running_send_exception_breakpoints(&state.running[0], filters.clone(), opt_false(state.capabilities.supports_exception_filter_options), host)
	detach_and_log_task(task)
}

pub fn send_exception_breakpoints(session &Session) {
	core := session.core.get()
	rlock core.storage {
		send_exception_breakpoints_state(&core.storage.values[0], &core.host)
	}
}

pub fn toggle_exception_breakpoint(session &Session, id string) {
	core := session.core.get()
	lock core.storage {
		mut state := &core.storage.values[0]
		if id in state.exception_breakpoints {
			mut entry := state.exception_breakpoints[id].clone()
			entry.enabled = !entry.enabled
			state.exception_breakpoints[id] = entry.clone()
			send_exception_breakpoints_state(state, &core.host)
		}
	}
}

pub fn toggle_data_breakpoint(session &Session, id string) {
	core := session.core.get()
	lock core.storage {
		mut state := &core.storage.values[0]
		if id in state.data_breakpoints {
			mut entry := state.data_breakpoints[id].clone()
			entry.is_enabled = !entry.is_enabled
			state.data_breakpoints[id] = entry.clone()
			// This unusual call is present in the source.
			send_exception_breakpoints_state(state, &core.host)
		}
	}
}

fn send_data_breakpoints_state(state &State, host &Host) {
	if state.running.len == 0 { return }
	mut keys := state.data_breakpoints.keys()
	keys.sort()
	mut breakpoints := []DataBreakpoint{}
	for key in keys {
		entry := state.data_breakpoints[key].clone()
		if entry.is_enabled { breakpoints << entry.dap.clone() }
	}
	task := direct_request(&state.running[0], new_command(.set_data_breakpoints, Arguments{ data_breakpoints: breakpoints.clone() }, false), host)
	detach_and_log_task(task)
}

pub fn send_data_breakpoints(session &Session) {
	core := session.core.get()
	rlock core.storage {
		send_data_breakpoints_state(&core.storage.values[0], &core.host)
	}
}

pub fn create_data_breakpoint(session &Session, context Native, data_id string, breakpoint DataBreakpoint) {
	core := session.core.get()
	lock core.storage {
		mut state := &core.storage.values[0]
		if data_id in state.data_breakpoints {
			state.data_breakpoints.delete(data_id)
		} else {
			state.data_breakpoints[data_id] = DataBreakpointState{ dap: breakpoint.clone(), is_enabled: true, context: [retain_handle(&context, &core.host)] }
		}
		send_data_breakpoints_state(state, &core.host)
	}
}
