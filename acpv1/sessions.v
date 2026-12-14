// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

pub fn (c &AcpConnection) session_directories_from_work_dirs(work_dirs []string) !SessionDirectories {
	return session_directories_from_work_dirs(work_dirs, c.supports_session_additional_directories())
}

pub fn (mut c AcpConnection) new_thread(session_id string, project_id u64, work_dirs []string, title ?string, parent_session_id ?string) u64 {
	c.next_thread_id++
	c.next_action_log_id++
	id := c.next_thread_id
	c.threads[id] = ThreadState{
		id:                  id
		session_id:          session_id.clone()
		project_id:          project_id
		work_dirs:           work_dirs.clone()
		title:               cfg_optional_string(title)
		parent_session_id:   cfg_optional_string(parent_session_id)
		action_log_id:       c.next_action_log_id
		// ACP v1 has no per-session or dynamically changing prompt capabilities.
		prompt_capabilities: c.prompt_capabilities()
	}
	return id
}

pub fn (mut c AcpConnection) retain_thread(thread_id u64) ! {
	mut thread_state := c.thread_snapshot(thread_id) or { return error('Thread has been released') }
	if !thread_state.alive { return error('Thread has been released') }
	thread_state.strong_refs++
	c.threads[thread_id] = thread_state
}

pub fn (mut c AcpConnection) release_thread(thread_id u64) {
	mut thread_state := c.thread_snapshot(thread_id) or { return }
	if thread_state.strong_refs == 0 { return }
	thread_state.strong_refs--
	if thread_state.strong_refs > 0 {
		c.threads[thread_id] = thread_state
		return
	}
	thread_state.alive = false
	session_id := thread_state.session_id.clone()
	c.threads[thread_id] = thread_state
	c.release_session(session_id, thread_id)
}

pub fn (mut c AcpConnection) register_session(session_id string, thread_id u64, replay ?SessionReplay, mode_id ?u64, config_id ?u64, default_config_task ?u64) {
	c.next_release_subscription++
	c.sessions[session_id] = AcpSession{
		thread_id:            thread_id
		replay:               replay
		mode_id:              mode_id
		config_id:            config_id
		default_config_task:  default_config_task
		release_subscription: c.next_release_subscription
	}
}

pub fn (mut c AcpConnection) remove_session(session_id string, thread_id u64) {
	session := c.session_snapshot(session_id.clone()) or { return }
	if session.thread_id != thread_id { return }
	c.sessions.delete(session_id)
	mut children := []string{}
	for id, candidate in (&c).sessions {
		if root := candidate.subagent_root {
			if root == session_id { children << id.clone() }
		}
	}
	for id in children {
		child := c.session_snapshot(id.clone()) or { continue }
		c.sessions.delete(id)
		if c.thread_alive(child.thread_id) {
			mut thread_state := c.thread_snapshot(child.thread_id) or { continue }
			thread_state.connection_lost = true
			c.threads[child.thread_id] = thread_state
			c.connection_lost_events << child.thread_id
		}
	}
}

pub fn (mut c AcpConnection) remove_pending_session(session_id string, thread_id u64) {
	pending := c.pending_session_snapshot(session_id.clone()) or { return }
	if pending.thread_id == thread_id { c.pending_sessions.delete(session_id) }
}

pub fn (mut c AcpConnection) release_session(session_id string, thread_id u64) {
	if session_id in c.pending_sessions { return }
	mut session := c.session_snapshot(session_id.clone()) or { return }
	if session.thread_id != thread_id { return }
	if task_id := session.default_config_task { c.cancel_default_operation(task_id) }
	session.default_config_task = none
	c.sessions[session_id] = session
	c.next_session_operation++
	id := c.next_session_operation
	c.session_operations[id] = SessionOperation{
		id:         id
		kind:       .close
		phase:      .prepare
		session_id: session_id.clone()
		thread_id:  thread_id
	}
	c.pending_sessions[session_id] = PendingAcpSession{ thread_id: thread_id, operation_id: id }
}

pub fn (c &AcpConnection) agent_supports_session_close() bool {
	return c.capabilities.session_close
}

// session/options remains a draft and therefore requires the ACP beta flag.
pub fn (c &AcpConnection) agent_supports_initial_config_options() bool {
	return c.acp_beta && c.capabilities.session_options
}

fn (mut c AcpConnection) allocate_session_task(operation_id u64, thread_id ?u64, ready bool) !SessionTask {
	c.next_session_task++
	id := c.next_session_task
	if thread_state := thread_id { c.retain_thread(thread_state)! }
	c.session_tasks[id] = SessionTaskRecord{
		id:             id
		operation_id:   operation_id
		thread_id:      thread_id
		status:         if ready { .ready } else { .pending }
		holding_thread: thread_id != none
	}
	return SessionTask{ id: id }
}

// Abandoning a caller releases its strong Entity lease. The shared operation
// retains only the weak thread_state ID and can safely finish/close the wire request.
pub fn (mut c AcpConnection) abandon_session_task(task_id u64) {
	mut task := c.session_task_record(task_id) or { return }
	if task.status == .abandoned { return }
	held := task.holding_thread
	operation_id := task.operation_id
	thread_id := task.thread_id
	task.holding_thread = false
	task.status = .abandoned
	c.session_tasks[task_id] = task
	if held {
		if thread_state := thread_id { c.release_thread(thread_state) }
	}
	operation := c.session_operation(operation_id) or { return }
	if operation.kind == .new_session && operation.request_id != 0 && !c.operation_has_callers(operation.id) {
		// Arm cancellation after publishing the request; early SDK cancellation
		// is not latched. A later successful response is still closed below.
		c.rpc.cancel_request(operation.request_id)
	}
}

pub fn (mut c AcpConnection) take_session_thread(task_id u64) !u64 {
	mut task := c.session_task_record(task_id) or { return error('Unknown session task') }
	if task.status != .ready { return error('Session task is not ready') }
	if !task.holding_thread { return error('Session task thread_state was already taken') }
	thread_id := task.thread_id or { return error('Session task has no thread_state') }
	task.holding_thread = false
	c.session_tasks[task_id] = task
	// Ownership of this existing strong lease transfers to the caller, which
	// must pair it with release_thread. No extra retain is introduced here.
	return thread_id
}

fn (c &AcpConnection) operation_has_callers(operation_id u64) bool {
	for _, task in c.session_tasks {
		if task.operation_id == operation_id && task.status == .pending { return true }
	}
	return false
}

// Active callers share one thread_state. A request whose last caller abandoned it
// must settle and drain before a replacement can reuse its session ID.
pub fn (mut c AcpConnection) open_or_create_session(session_id string, project_id u64, work_dirs []string, title ?string, replays_history bool, kind SessionOperationKind) !SessionTask {
	if kind !in [.load, .resume] { return error('Expected a load or resume session operation') }
	if existing := c.session_snapshot(session_id.clone()) {
		if existing.subagent_root != none {
			return error('Subagent sessions are loaded with their parent')
		}
	}
	if pending := c.pending_session_snapshot(session_id.clone()) {
		if c.thread_alive(pending.thread_id) {
			task := c.allocate_session_task(pending.operation_id, pending.thread_id, false)!
			mut operation := c.session_operation(pending.operation_id) or { return error('Pending session operation is missing') }
			operation.caller_ids << task.id
			c.session_operations[operation.id] = operation
			return task
		}
		return c.wait_for_previous_session(pending.operation_id, session_id, project_id, work_dirs, title, replays_history, kind)
	}
	if previous := c.session_snapshot(session_id.clone()) {
		if c.thread_alive(previous.thread_id) {
			return c.allocate_session_task(0, previous.thread_id, true)
		}
		// Entity-release effects can still be pending when a view reopens.
		c.release_session(session_id, previous.thread_id)
		return c.open_or_create_session(session_id, project_id, work_dirs, title, replays_history, kind)
	}
	c.session_directories_from_work_dirs(work_dirs)!
	c.next_session_operation++
	id := c.next_session_operation
	thread_id := c.new_thread(session_id, project_id, work_dirs, title, none)
	replay := if replays_history { ?SessionReplay(SessionReplay{}) } else { ?SessionReplay(none) }
	c.register_session(session_id, thread_id, replay, none, none, none)
	task := c.allocate_session_task(id, thread_id, false)!
	c.session_operations[id] = SessionOperation{
		id:              id
		kind:            kind
		phase:           .prepare
		session_id:      session_id.clone()
		thread_id:       thread_id
		project_id:      project_id
		work_dirs:       work_dirs.clone()
		title:           title
		mcp_servers:     mcp_servers_for_project(project_id, &c)
		replays_history: replays_history
		caller_ids:      [task.id]
	}
	c.pending_sessions[session_id] = PendingAcpSession{ thread_id: thread_id, operation_id: id }
	return task
}

fn (mut c AcpConnection) wait_for_previous_session(previous_id u64, session_id string, project_id u64, work_dirs []string, title ?string, replays_history bool, kind SessionOperationKind) !SessionTask {
	c.next_session_operation++
	id := c.next_session_operation
	task := c.allocate_session_task(id, none, false)!
	c.session_operations[id] = SessionOperation{
		id:                 id
		kind:               kind
		phase:              .waiting_previous
		previous_operation: previous_id
		session_id:         session_id.clone()
		project_id:         project_id
		work_dirs:          work_dirs.clone()
		title:              title
		mcp_servers:        mcp_servers_for_project(project_id, &c)
		replays_history:    replays_history
		caller_ids:         [task.id]
	}
	return task
}

pub fn (mut c AcpConnection) new_session(project_id u64, work_dirs []string) !SessionTask {
	c.session_directories_from_work_dirs(work_dirs)!
	c.next_session_operation++
	id := c.next_session_operation
	task := c.allocate_session_task(id, none, false)!
	c.session_operations[id] = SessionOperation{
		id:                     id
		kind:                   .new_session
		phase:                  .prepare
		initial_config_options: c.agent_supports_initial_config_options()
		project_id:             project_id
		work_dirs:              work_dirs.clone()
		mcp_servers:            mcp_servers_for_project(project_id, &c)
		caller_ids:             [task.id]
	}
	return task
}

pub fn (c &AcpConnection) supports_load_session() bool { return c.capabilities.load_session }

pub fn (c &AcpConnection) announces_subagents() bool { return c.accepts_subagent_updates }

pub fn (c &AcpConnection) supports_resume_session() bool { return c.capabilities.session_resume }

pub fn (c &AcpConnection) supports_session_additional_directories() bool {
	return c.capabilities.session_additional_directories
}

pub fn (mut c AcpConnection) load_session(session_id string, project_id u64, work_dirs []string, title ?string) !SessionTask {
	if !c.supports_load_session() {
		return error('Loading sessions is not supported by this agent.')
	}
	return c.open_or_create_session(session_id, project_id, work_dirs, title, true, .load)
}

pub fn (mut c AcpConnection) resume_session(session_id string, project_id u64, work_dirs []string, title ?string) !SessionTask {
	if !c.supports_resume_session() {
		return error('Resuming sessions is not supported by this agent.')
	}
	return c.open_or_create_session(session_id, project_id, work_dirs, title, false, .resume)
}

pub fn (mut c AcpConnection) cancel(session_id string) ! {
	mut session := c.session_snapshot(session_id.clone()) or { return error('Session has been released') }
	if root := session.subagent_root {
		if root in c.pending_sessions { return error('Parent session is not active') }
	}
	c.rpc.send_notification('session/cancel', json2.Any({
		'sessionId': json2.Any(session_id.clone())
	}))!
	session.suppress_abort_err = true
	c.sessions[session_id] = session
}

pub fn (c &AcpConnection) request_elicitations() ?u64 { return c.elicitation_store_id }

pub fn (c &AcpConnection) session_modes(session_id string) ?AcpSessionModes {
	session := c.sessions[session_id] or { return none }
	mode_id := session.mode_id or { return none }
	return AcpSessionModes{ session_id: session_id.clone(), cell_id: mode_id }
}

pub fn (c &AcpConnection) session_config_options(session_id string) ?AcpSessionConfigOptions {
	session := c.sessions[session_id] or { return none }
	config_id := session.config_id or { return none }
	if !c.thread_alive(session.thread_id) { return none }
	thread_state := c.thread_snapshot(session.thread_id) or { return none }
	return AcpSessionConfigOptions{ session_id: session_id.clone(), cell_id: config_id, read_only: thread_state.parent_session_id != none }
}

pub fn (c &AcpConnection) session_list() ?AcpSessionList {
	if !c.session_list_available { return none }
	return AcpSessionList{}
}

// Rust's Any conversion moves an Rc without altering its identity. V needs no
// dynamic erasure here: moving this Owned value preserves every canonical cell.
pub fn (c AcpConnection) into_any() AcpConnection { return c }
