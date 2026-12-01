// SPDX-License-Identifier: GPL-3.0-or-later
module debuggersession

import sync.arc

pub fn thread_id_from(id i64) ThreadId { return ThreadId{ value: id } }

pub fn stack_frame_from(frame DapStackFrame) StackFrame { return StackFrame{ dap: frame.clone() } }

pub fn thread_from(debug_thread DapThread) Thread { return Thread{ dap: debug_thread.clone() } }

pub fn thread_status_label(status ThreadStatus) string {
	return match status {
		.running { 'Running' }
		.stopped { 'Stopped' }
		.stepping { 'Stepping' }
		.exited { 'Exited' }
		.ended { 'Ended' }
	}
}

pub fn thread_states_status(states &ThreadStates, thread_id ThreadId) ThreadStatus {
	if thread_id.value in states.states { return states.states[thread_id.value] }
	if states.global_state.len != 0 { return states.global_state[0] }
	return .running
}

pub fn thread_states_state(states &ThreadStates, thread_id ThreadId) OptThreadStatus {
	if thread_id.value in states.states {
		return OptThreadStatus{ present: true, value: states.states[thread_id.value] }
	}
	if states.global_state.len > 0 {
		return OptThreadStatus{ present: true, value: states.global_state[0] }
	}
	return OptThreadStatus{}
}

fn set_thread_state(mut states ThreadStates, thread_id ThreadId, status ThreadStatus) {
	if thread_id.value !in states.states { states.ids << thread_id.value }
	states.states[thread_id.value] = status
}

pub fn thread_states_process_stop(mut states ThreadStates, thread_id ThreadId) {
	set_thread_state(mut states, thread_id, .stopped)
}

pub fn thread_states_process_exit(mut states ThreadStates, thread_id ThreadId) {
	set_thread_state(mut states, thread_id, .exited)
}

pub fn thread_states_process_continue(mut states ThreadStates, thread_id ThreadId) {
	set_thread_state(mut states, thread_id, .running)
}

pub fn thread_states_process_step(mut states ThreadStates, thread_id ThreadId) {
	set_thread_state(mut states, thread_id, .stepping)
}

fn set_all_threads(mut states ThreadStates, status ThreadStatus) {
	states.global_state = [status]
	states.ids.clear()
	states.states.clear()
}

pub fn thread_states_stop_all(mut states ThreadStates) { set_all_threads(mut states, .stopped) }

pub fn thread_states_exit_all(mut states ThreadStates) { set_all_threads(mut states, .exited) }

pub fn thread_states_continue_all(mut states ThreadStates) { set_all_threads(mut states, .running) }

pub fn thread_states_any_stopped(states &ThreadStates) bool {
	if states.global_state.len > 0 && states.global_state[0] == .stopped { return true }
	for id in states.ids { if states.states[id] == .stopped { return true } }
	return false
}

// session.rs:L825-L827
// Local sessions forward every new breakpoint to DAP. Remote peers forward only
// breakpoints created by that peer; the breakpoint-store subscription supplies updates.
pub fn new_session(config SessionConfig, host Host) !Session {
	validate_host(&host)!
	mut state := State{ id: config.id, label: config.label.clone(), adapter: config.adapter.clone(), quirks: config.quirks, parent: config.parent.clone() }
	for owner in config.breakpoint_store { state.breakpoint_store << retain_handle(&owner, &host) }
	for owner in config.task_context { state.task_context << retain_handle(&owner, &host) }
	for owner in config.remote_client { state.remote_client << retain_handle(&owner, &host) }
	for owner in config.node_runtime { state.node_runtime << retain_handle(&owner, &host) }
	for owner in config.http_client { state.http_client << retain_handle(&owner, &host) }
	memory := call_owned(&host, Request{ op: .memory_new })!
	if memory.state != .ready { return error('memory constructor must complete synchronously') }
	state.memory = memory.handles.clone()
	session := Session{ core: arc.new(SessionCore{ storage: SessionStorage{ values: [state.clone()] }, host: host.clone() }) }
	effect(&host, Request{ op: .subscribe_breakpoints, handles: config.breakpoint_store.clone(), sessions: [downgrade_session(&session)], numbers: [config.id] })
	return session.clone()
}

pub fn state_snapshot(session &Session) State {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].clone()
	}
}

pub fn session_state(session &Session) SessionSnapshot {
	core := session.core.get()
	rlock core.storage {
		return selected_state(&core.storage.values[0])
	}
}

fn selected_state(state &State) SessionSnapshot {
	if state.selected_snapshot_index.present && state.selected_snapshot_index.value < u64(state.snapshots.len) {
		return state.snapshots[int(state.selected_snapshot_index.value)].clone()
	}
	return state.active_snapshot.clone()
}

pub fn task_context(session &Session) Natives {
	core := session.core.get()
	rlock core.storage {
		return Natives{ values: core.storage.values[0].task_context.clone() }
	}
}

pub fn worktree(session &Session) Natives {
	core := session.core.get()
	rlock core.storage {
		state := &core.storage.values[0]
		if state.running.len > 0 && state.running[0].worktree.len > 0 {
			return upgrade_native(&state.running[0].worktree[0])
		}
	}
	return Natives{}
}

pub fn child_session_ids(session &Session) []u64 {
	state := state_snapshot(session)
	core := session.core.get()
	ordered := sync_call(&core.host, Request{ op: .u64_set_order, numbers: state.child_session_ids.clone() })
	assert ordered.numbers.len == state.child_session_ids.len
	for id in state.child_session_ids {
		assert id in ordered.numbers
	}
	return ordered.numbers.clone()
}

pub fn add_child_session(session &Session, id u64) {
	core := session.core.get()
	lock core.storage {
		if id !in core.storage.values[0].child_session_ids {
			core.storage.values[0].child_session_ids << id
		}
	}
}

pub fn remove_child_session(session &Session, id u64) {
	core := session.core.get()
	lock core.storage {
		core.storage.values[0].child_session_ids = core.storage.values[0].child_session_ids.filter(it != id)
	}
}

pub fn parent_session_id(session &Session) OptU64 {
	parents := parent_session(session)
	if parents.values.len == 0 { return OptU64{} }
	parent := state_snapshot(&parents.values[0])
	return OptU64{ present: true, value: parent.id }
}

pub fn parent_session(session &Session) Sessions {
	core := session.core.get()
	rlock core.storage {
		return Sessions{ values: core.storage.values[0].parent.clone() }
	}
}

pub fn is_started(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].running.len > 0 && core.storage.values[0].running[0].is_started
	}
}

pub fn is_building(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].running.len == 0
	}
}

pub fn as_running(session &Session) RunningModes {
	core := session.core.get()
	rlock core.storage {
		return RunningModes{ values: core.storage.values[0].running.clone() }
	}
}

// Mutable access remains inside the original Session lock. It never returns an unchecked borrowed view.
pub fn update_running(session &Session, running RunningMode) bool {
	core := session.core.get()
	lock core.storage {
		if core.storage.values[0].running.len == 0 { return false }
		core.storage.values[0].running[0] = running.clone()
		return true
	}
}

// session.rs:L595
// Whether this debug session has stopped at least once.
pub fn state_has_ever_stopped(state &State) bool {
	return state.running.len > 0 && state.running[0].has_ever_stopped
}

pub fn state_stopped(mut state State) {
	if state.running.len > 0 { state.running[0].has_ever_stopped = true }
}

fn emit(host &Host, target &WeakSession, event SessionEvent) {
	effect(host, Request{ op: .emit, sessions: [target.clone()], event: event.clone() })
}

fn notify(host &Host, target &WeakSession) {
	effect(host, Request{ op: .notify, sessions: [target.clone()] })
}

fn clear_active_debug_line_state(state &State, host &Host) {
	effect(host, Request{ op: .clear_active_position, handles: state.breakpoint_store.clone(), numbers: [state.id] })
}

pub fn clear_active_debug_line(session &Session) {
	core := session.core.get()
	rlock core.storage {
		clear_active_debug_line_state(&core.storage.values[0], &core.host)
	}
}

pub fn has_new_output(session &Session, last_token OutputToken) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].output_token > last_token.value
	}
}

pub fn output(session &Session, last_token OutputToken) OutputBatch {
	core := session.core.get()
	rlock core.storage {
		state := &core.storage.values[0]
		if state.output_token == 0 { return OutputBatch{} }
		mut count := u64(0)
		if state.output_token >= last_token.value { count = state.output_token - last_token.value }
		if count > u64(state.output.len) { count = u64(state.output.len) }
		return OutputBatch{ values: state.output[state.output.len - int(count)..].clone(), token: OutputToken{ value: state.output_token } }
	}
}

pub fn push_output_state(mut state State, event OutputEvent) {
	if state.output.len == max_tracked_output_events { state.output.delete(0) }
	state.output << event.clone()
	state.output_token++
}

pub fn push_output(session &Session, event OutputEvent) {
	core := session.core.get()
	lock core.storage {
		push_output_state(mut core.storage.values[0], event)
	}
}

pub fn push_history_state(mut state State) {
	if !state_has_ever_stopped(&state) { return }
	for state.snapshots.len >= debug_history_limit { state.snapshots.delete(0) }
	state.snapshots << state.active_snapshot.clone()
	state.active_snapshot = SessionSnapshot{}
}

pub fn push_history(session &Session) {
	core := session.core.get()
	lock core.storage {
		push_history_state(mut core.storage.values[0])
	}
}

fn select_history_state(mut state State, index OptU64, host &Host, target &WeakSession) {
	if optional_u64_equal(state.selected_snapshot_index, index) { return }
	// The original validates the previously selected index, not the requested one.
	if state.selected_snapshot_index.present && state.selected_snapshot_index.value >= u64(state.snapshots.len) {
		if host.debug_assertions { panic('snapshot index out of bounds') }
		return
	}
	state.selected_snapshot_index = index
	emit(host, target, SessionEvent{ kind: .historic_snapshot_selected })
	notify(host, target)
}

pub fn select_history(session &Session, index OptU64) {
	core := session.core.get()
	target := downgrade_session(session)
	lock core.storage {
		select_history_state(mut core.storage.values[0], index, &core.host, &target)
	}
}

pub fn any_stopped(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return thread_states_any_stopped(&core.storage.values[0].active_snapshot.thread_states)
	}
}

pub fn thread_status(session &Session, thread_id ThreadId) ThreadStatus {
	core := session.core.get()
	rlock core.storage {
		return thread_states_status(&core.storage.values[0].active_snapshot.thread_states, thread_id)
	}
}

pub fn thread_state(session &Session, thread_id ThreadId) OptThreadStatus {
	state := session_state(session)
	return thread_states_state(&state.thread_states, thread_id)
}

pub fn quirks(session &Session) SessionQuirks {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].quirks
	}
}

pub fn is_attached(session &Session) bool {
	core := session.core.get()
	rlock core.storage {
		return core.storage.values[0].running.len > 0 && core.storage.values[0].running[0].binary.request == .attach
	}
}

pub fn adapter_client(session &Session) Natives {
	core := session.core.get()
	rlock core.storage {
		if core.storage.values[0].running.len == 0 { return Natives{} }
		return Natives{ values: core.storage.values[0].running[0].client.clone() }
	}
}

pub fn completions_query_from_buffer(buffer Native, position Native, frame_id OptU64, host &Host) CompletionsQuery {
	assert position.kind == .anchor
	snapshot := sync_call(host, Request{ op: .buffer_snapshot, handles: [buffer.clone()] })
	assert snapshot.handles.len == 1
	point := sync_call(host, Request{
		op:      .anchor_to_utf16
		handles: [
			snapshot.handles[0].clone(),
			position.clone(),
		]
	})
	assert point.numbers.len == 2 && point.numbers[0] <= u64(0xffffffff) && point.numbers[1] <= u64(0xffffffff)
	contents := sync_call(host, Request{ op: .buffer_text, handles: [buffer.clone()] })
	return CompletionsQuery{ query: contents.result.clone(), column: u64(u32(point.numbers[1])), line: OptU64{ present: true, value: u64(u32(point.numbers[0])) }, frame_id: frame_id }
}

pub fn example_summary() string {
	mut states := ThreadStates{}
	thread_states_stop_all(mut states)
	thread_states_process_continue(mut states, ThreadId{ value: 1 })
	return 'debugger session: debug_thread 1 ${thread_status_label(thread_states_status(&states, ThreadId{ value: 1 }))}; other threads ${thread_status_label(thread_states_status(&states, ThreadId{ value: 2 }))}'
}
