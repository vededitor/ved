// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub enum PathStyle {
	posix
	windows
}

pub fn (style PathStyle) is_absolute(path string) bool {
	if style == .posix { return path.starts_with('/') }
	return path.starts_with('\\\\') || path.starts_with('//') || (path.len >= 3 && path[1] == `:` && (path[2] == `\\` || path[2] == `/`) && ((path[0] >= `a` && path[0] <= `z`) || (path[0] >= `A` && path[0] <= `Z`)))
}

pub fn (context &SessionContext) work_dirs() []string {
	mut paths := [context.cwd.clone()]
	for path in context.additional_directories { if path !in paths { paths << path.clone() } }
	return paths
}

fn (context &SessionContext) same(other &SessionContext) bool {
	if context.cwd != other.cwd || context.additional_directories != other.additional_directories || context.mcp_servers.len != other.mcp_servers.len {
		return false
	}
	for i, server in context.mcp_servers {
		if !equal_json(&server, other.mcp_servers[i]) { return false }
	}
	return true
}

pub fn (c &AcpV2Connection) session_context(configurations &[]acpv1.McpConfiguration, work_dirs &[]string, style PathStyle) !SessionContext {
	session := c.session_capabilities() or { return error('This agent does not advertise session support') }
	if work_dirs.len == 0 { return error('Working directory cannot be empty') }
	cwd := work_dirs[0].clone()
	if !style.is_absolute(cwd.clone()) { return error('Working directory must be absolute') }
	mut additional := []string{}
	if has(&session, 'additionalDirectories') {
		for path in work_dirs[1..] {
			if !style.is_absolute(path.clone()) {
				return error('Additional directories must be absolute')
			}
			additional << path.clone()
		}
	}
	mcp := field(&session, 'mcp') or { json2.Any(map[string]json2.Any{}) }
	mut servers := []json2.Any{}
	for configuration in configurations {
		if configuration.kind in [.custom, .extension] && has(&mcp, 'stdio') {
			if !style.is_absolute(configuration.path) {
				return error('MCP stdio command must be absolute')
			}
			mut environment := []json2.Any{}
			for name, value in configuration.env {
				environment << json2.Any({
					'name':  json2.Any(name.clone())
					'value': json2.Any(value.clone())
				})
			}
			servers << json2.Any({
				'type':    json2.Any('stdio')
				'name':    json2.Any(configuration.name.clone())
				'command': json2.Any(configuration.path.clone())
				'args':    strings(configuration.args)
				'env':     json2.Any(environment)
			})
		} else if configuration.kind == .http && has(&mcp, 'http') {
			mut headers := []json2.Any{}
			for name, value in configuration.headers {
				headers << json2.Any({
					'name':  json2.Any(name.clone())
					'value': json2.Any(value.clone())
				})
			}
			servers << json2.Any({
				'type':    json2.Any('http')
				'name':    json2.Any(configuration.name.clone())
				'url':     json2.Any(configuration.url.clone())
				'headers': json2.Any(headers)
			})
		}
	}
	return SessionContext{ cwd: cwd, additional_directories: additional, mcp_servers: servers }
}

pub fn (owner &SessionOwner) ensure_ready(c &AcpV2Connection, thread_id u64, session_id string) ! {
	session := c.sessions[session_id] or { return error('Session has been released or replaced') }
	if owner.thread_id != thread_id || !c.thread_alive(owner.thread_id) || session.thread_id != thread_id {
		return error('Session has been released or replaced')
	}
	if owner.initialization != none { return error('Session is still initializing') }
	if owner.closing != none { return error('Session is closing') }
}

pub fn (c &AcpV2Connection) is_subagent_session(session_id string) bool {
	session := c.sessions[session_id] or { return false }
	return session.subagent_root != none && c.thread_alive(session.thread_id)
}

pub fn (c &AcpV2Connection) ensure_session_active(session_id string) ! {
	if is_connection_closed(c) { return error('Agent connection is closed') }
	session := c.sessions[session_id] or { return error('Session has been released') }
	if !c.thread_alive(session.thread_id) { return error('Session has been released') }
	root_id := session.subagent_root or { session_id }
	owner := c.session_owners[root_id] or { return error('Session has been released') }
	owner.ensure_ready(c, owner.thread_id, root_id)!
}

pub fn (mut c AcpV2Connection) remove_session(session_id string, thread_id u64) {
	if session := c.sessions[session_id] {
		if session.thread_id == thread_id {
			ids := c.sessions.keys()
			for id in ids {
				entry := c.sessions[id] or { continue }
				if id == session_id || (entry.subagent_root or { '' }) == session_id {
					c.sessions.delete(id)
				}
			}
		}
	}
	if owner := c.session_owners[session_id] {
		if owner.thread_id == thread_id { c.session_owners.delete(session_id) }
	}
	if pending := c.pending_open[session_id] {
		if operation := c.operations[pending] {
			if thread_id != 0 && operation.thread_id == thread_id {
				c.remove_pending_open(session_id.clone(), pending)
			}
		}
	}
}

fn (mut c AcpV2Connection) remove_pending_open(session_id string, operation_id u64) {
	pending := c.pending_open[session_id] or { return }
	if pending == operation_id { c.pending_open.delete(session_id) }
}

pub fn (mut c AcpV2Connection) create_session_thread(session_id string, project_id u64, context &SessionContext, title ?string) !u64 {
	if session_id in c.sessions {
		return error('Agent returned a session ID that is already registered')
	}
	capabilities := c.session_capabilities() or { return error('This agent does not advertise session support') }
	prompt := field(&capabilities, 'prompt') or { json2.Any(map[string]json2.Any{}) }
	project := c.projects[project_id] or { return error('Native project strong lease is unavailable') }
	if project.strong_refs <= 0 || project.native_lease == 0 {
		return error('Native project strong lease is unavailable')
	}
	return c.native.enqueue(&NativeRequest{ kind: .create_thread, session_id: session_id, project_id: project_id, project_native_lease: project.native_lease, context: context.clone(), title: clone_string(title), payload: prompt })
}

fn (mut c AcpV2Connection) install_thread(mut op Operation, capture &ThreadCapture) ! {
	if op.session_id in c.sessions {
		return error('Agent returned a session ID that is already registered')
	}
	c.next_config_cell++
	cell_id := c.next_config_cell
	c.config_cells[cell_id] = ConfigOptions{ id: cell_id }
	c.threads[capture.thread_id] = ThreadState{ capture: capture.clone(), session_id: op.session_id.clone(), project_id: op.project_id, work_dirs: op.context.work_dirs(), title: clone_string(op.title), strong_refs: 1 }
	c.sessions[op.session_id] = AcpSession{
		thread_id:            capture.thread_id
		config_cell_id:       cell_id
		release_subscription: capture.release_subscription
		replay:               if op.kind == .open_session && op.replay_history {
			?SessionReplay(SessionReplay{})
		} else {
			none
		}
	}
	c.session_owners[op.session_id] = SessionOwner{
		thread_id:         capture.thread_id
		project_entity_id: op.project_id
		context:           op.context.clone()
		history_loaded:    op.kind != .open_session || op.replay_history
		initialization:    if op.kind == .open_session {
			?SessionInitialization(SessionInitialization{ operation_id: op.id })
		} else {
			none
		}
	}
	if op.holds_project {
		op.holds_project = false
		c.release_project(op.project_id)
	}
	op.thread_id = capture.thread_id
	op.config_cell_id = cell_id
	if op.kind == .new_session {
		op.holds_thread = true
	} else {
		for id in op.callers {
			mut task := c.tasks[id] or { continue }
			if task.abandoned { continue }
			task.thread_id = op.thread_id
			task.holds_thread = c.retain_thread(op.thread_id)
			c.tasks[id] = task
		}
		c.release_thread(op.thread_id)
	}
}

pub fn (mut c AcpV2Connection) apply_initial_state(thread_id u64, config_options &[]json2.Any, commands &[]json2.Any) !u64 {
	thread_state := c.threads[thread_id] or { return error('Session was released before initialization completed') }
	session := c.sessions[thread_state.session_id] or { return error('Session was released before initialization completed') }
	if session.thread_id != thread_id {
		return error('Session was released before initialization completed')
	}
	mut options := c.config_cells[session.config_cell_id] or { return error('Session was released before initialization completed') }
	options.options = clone_values(config_options)
	options.revision++
	if !options.watcher_open { c.logs << 'Config watcher has closed' }
	c.config_cells[options.id] = options
	return c.native.enqueue(&NativeRequest{
		kind:         .apply_initial_state
		thread_id:    thread_id
		native_lease: thread_state.capture.native_lease
		payload:      json2.Any({
			'availableCommands': json2.Any(clone_values(commands))
			'configOptions':     json2.Any(clone_values(config_options))
		})
	})
}

fn context_request(context &SessionContext) map[string]json2.Any {
	return {
		'cwd':                   json2.Any(context.cwd.clone())
		'additionalDirectories': strings(context.additional_directories)
		'mcpServers':            json2.Any(clone_values(context.mcp_servers))
	}
}

pub fn (mut c AcpV2Connection) new_session(project_id u64, work_dirs &[]string, configurations &[]acpv1.McpConfiguration, style PathStyle) Task {
	c.update_project_configuration(project_id, style, configurations)
	context := c.session_context(configurations, work_dirs, style) or { return c.failed_task(err.msg()) }
	if !c.retain_project(project_id) {
		return c.failed_task('Native project strong lease is unavailable')
	}
	mut params := context_request(&context)
	if c.supports_initial_config_options() {
		// The later defaults pass gives ignored and dependent initial offers a chance.
		params['configOptions'] = json2.Any(c.initial_config_options())
	}
	return c.ordered_prepared_response(&Operation{ kind: .new_session, holds_project: true, method: 'session/new', params: json2.Any(params), context: context, project_id: project_id })
}

pub fn (mut c AcpV2Connection) load_session(session_id string, project_id u64, work_dirs &[]string, configurations &[]acpv1.McpConfiguration, style PathStyle, title ?string) Task {
	return c.open_session(session_id, project_id, work_dirs, configurations, style, title, true)
}

pub fn (mut c AcpV2Connection) resume_session(session_id string, project_id u64, work_dirs &[]string, configurations &[]acpv1.McpConfiguration, style PathStyle, title ?string) Task {
	return c.open_session(session_id, project_id, work_dirs, configurations, style, title, false)
}

pub fn (mut c AcpV2Connection) open_session(session_id string, project_id u64, work_dirs &[]string, configurations &[]acpv1.McpConfiguration, style PathStyle, title ?string, replay_history bool) Task {
	if is_connection_closed(c) { return c.failed_task('Agent connection is closed') }
	if c.is_subagent_session(session_id.clone()) {
		return c.failed_task('ACP subagent sessions are loaded with their parent')
	}
	c.update_project_configuration(project_id, style, configurations)
	context := c.session_context(configurations, work_dirs, style) or { return c.failed_task(err.msg()) }
	if owner := c.session_owners[session_id] {
		if owner.closing != none { return c.failed_task('Session is closing') }
		if c.thread_alive(owner.thread_id) {
			if !owner.context.same(&context) || owner.project_entity_id != project_id {
				return c.failed_task('Session is already open with a different context')
			}
			if replay_history && !owner.history_loaded {
				return c.failed_task('Cannot replay history into an already resumed session')
			}
			if initialization := owner.initialization {
				return c.initialized_thread(owner.thread_id, &initialization)
			}
			task := c.add_operation(&Operation{ kind: .open_session, phase: .done, thread_id: owner.thread_id })
			mut record := c.tasks[task.id] or { return task }
			record.done = true
			record.thread_id = owner.thread_id
			record.holds_thread = c.retain_thread(owner.thread_id)
			c.tasks[task.id] = record
			return task
		}
		if initialization := owner.initialization {
			if !c.retain_project(project_id) {
				return c.failed_task('Native project strong lease is unavailable')
			}
			return c.add_operation(&Operation{ kind: .open_session, holds_project: true, requested_work_dirs: work_dirs.clone(), phase: .waiting_previous, session_id: session_id, project_id: project_id, context: context, title: clone_string(title), replay_history: replay_history, previous: initialization.operation_id })
		}
		c.remove_session(session_id, owner.thread_id)
	}
	if pending := c.pending_open[session_id] {
		op := c.operations[pending] or { return c.failed_task('Session initialization is unavailable') }
		if !op.context.same(&context) || op.project_id != project_id {
			return c.failed_task('Session is already open with a different context')
		}
		if replay_history && !op.replay_history {
			return c.failed_task('Cannot replay history into an already resumed session')
		}
		return c.initialized_thread(op.thread_id, &SessionInitialization{ operation_id: pending, request_id: op.request_id })
	}
	if !c.retain_project(project_id) {
		return c.failed_task('Native project strong lease is unavailable')
	}
	task := c.add_operation(&Operation{ kind: .open_session, holds_project: true, requested_work_dirs: work_dirs.clone(), session_id: session_id.clone(), project_id: project_id, context: context, title: clone_string(title), replay_history: replay_history })
	record := c.tasks[task.id] or { return task }
	c.pending_open[session_id] = record.operation_id
	return task
}

fn (mut c AcpV2Connection) start_open_operation(mut op Operation) bool {
	// Retrying an abandoned initialization rechecks connection and current owner.
	if op.refresh_context {
		op.refresh_context = false
		project := c.projects[op.project_id] or {
			c.fail_operation(mut op, ordinary('Native project strong lease is unavailable'))
			return true
		}
		op.context = c.session_context(&project.configurations, &op.requested_work_dirs, project.path_style) or {
			c.fail_operation(mut op, ordinary(err.msg()))
			return true
		}
	}
	if is_connection_closed(c) {
		c.fail_operation(mut op, ordinary('Agent connection is closed'))
		return true
	}
	if existing := c.session_owners[op.session_id] {
		if existing.closing != none {
			c.fail_operation(mut op, ordinary('Session is closing'))
			return true
		}
		if c.thread_alive(existing.thread_id) {
			if !existing.context.same(&op.context) || existing.project_entity_id != op.project_id {
				c.fail_operation(mut op, ordinary('Session is already open with a different context'))
				return true
			}
			if op.replay_history && !existing.history_loaded {
				c.fail_operation(mut op, ordinary('Cannot replay history into an already resumed session'))
				return true
			}
			if initialization := existing.initialization {
				c.transfer_session_callers(mut op, initialization.operation_id)
				return true
			}
			op.thread_id = existing.thread_id
			c.bind_open_callers(mut op)
			c.finish_operation(mut op)
			return true
		}
		if initialization := existing.initialization {
			if initialization.operation_id != op.id {
				op.previous = initialization.operation_id
				op.phase = .waiting_previous
				return true
			}
		}
		c.remove_session(op.session_id, existing.thread_id)
	}
	if pending := c.pending_open[op.session_id] {
		if pending != op.id {
			previous := c.operations[pending] or {
				c.fail_operation(mut op, ordinary('Session initialization is unavailable'))
				return true
			}
			if !previous.context.same(&op.context) || previous.project_id != op.project_id {
				c.fail_operation(mut op, ordinary('Session is already open with a different context'))
				return true
			}
			if op.replay_history && !previous.replay_history {
				c.fail_operation(mut op, ordinary('Cannot replay history into an already resumed session'))
				return true
			}
			c.transfer_session_callers(mut op, pending)
			return true
		}
	}
	c.pending_open[op.session_id] = op.id
	mut params := context_request(&op.context)
	params['sessionId'] = json2.Any(op.session_id.clone())
	if op.replay_history {
		params['replayFrom'] = json2.Any({
			'type': json2.Any('start')
		})
	}
	op.method = 'session/resume'
	op.params = json2.Any(params)
	op.native_id = c.create_session_thread(op.session_id.clone(), op.project_id, &op.context, op.title) or {
		c.fail_operation(mut op, ordinary(err.msg()))
		return true
	}
	op.phase = .creating_thread
	return true
}

fn (mut c AcpV2Connection) progress_created_thread(mut op Operation) bool {
	reply := c.native.take_reply(op.native_id) or { return false }
	if failure := reply.failure {
		c.fail_operation(mut op, failure)
		return true
	}
	capture := reply.capture or {
		c.fail_operation(mut op, ordinary('Native thread creation did not provide an Entity lease'))
		return true
	}
	if op.abandoned {
		c.queue_cleanup(NativeRequest{ kind: .release_entity_lease, thread_id: capture.thread_id, native_lease: capture.native_lease })
		c.abandon_ordered_response(mut op)
		return true
	}
	c.install_thread(mut op, &capture) or {
		c.queue_cleanup(NativeRequest{ kind: .release_entity_lease, thread_id: capture.thread_id, native_lease: capture.native_lease })
		c.fail_operation(mut op, ordinary(err.msg()))
		return true
	}
	c.remove_pending_open(op.session_id.clone(), op.id)
	if op.kind == .open_session {
		if !c.thread_alive(op.thread_id) {
			c.remove_session(op.session_id, op.thread_id)
			c.finish_operation(mut op)
			return true
		}
		op.native_id = c.native.enqueue(&NativeRequest{ kind: .mark_activity_unconfirmed, thread_id: op.thread_id, native_lease: capture.native_lease }) or {
			c.fail_operation(mut op, ordinary(err.msg()))
			return true
		}
		op.phase = .marking_unconfirmed
	} else {
		op.phase = .applying_notifications
		op.native_id = 0
	}
	return true
}

fn (mut c AcpV2Connection) progress_pending_notifications(mut op Operation) bool {
	reply := c.native.take_reply(op.native_id) or { return false }
	if failure := reply.failure {
		op.close_on_error = true
		c.fail_operation(mut op, failure)
		return true
	}
	if op.abandoned {
		c.abandon_ordered_response(mut op)
		return true
	}
	op.notifications.clear()
	for notification in reply.notifications { op.notifications << notification.clone() }
	op.native_id = c.create_session_thread(op.session_id.clone(), op.project_id, &op.context, none) or {
		c.fail_operation(mut op, ordinary(err.msg()))
		return true
	}
	op.phase = .creating_thread
	return true
}

fn (mut c AcpV2Connection) progress_notifications(mut op Operation) bool {
	if op.native_id != 0 {
		reply := c.native.take_reply(op.native_id) or { return false }
		if failure := reply.failure {
			c.fail_operation(mut op, failure)
			return true
		}
		c.apply_native_changes(&reply) or {
			c.fail_operation(mut op, ordinary(err.msg()))
			return true
		}
		op.native_id = 0
	}
	if op.notification_index < op.notifications.len {
		notification := op.notifications[op.notification_index].clone()
		// Subagent traffic targets threads registered by preceding announcements.
		session := c.sessions[notification.session_id] or {
			c.fail_operation(mut op, ordinary('Session update for unannounced session ${notification.session_id}'))
			return true
		}
		op.native_id = c.native.enqueue(&NativeRequest{ kind: .apply_session_notification, thread_id: session.thread_id, session_id: notification.session_id.clone(), payload: acpv1.clone_protocol(&notification.update) }) or {
			c.fail_operation(mut op, ordinary(err.msg()))
			return true
		}
		op.notification_index++
		return true
	}
	options := array_field(&op.response, 'configOptions')
	commands := array_field(&op.response, 'availableCommands')
	op.native_id = c.apply_initial_state(op.thread_id, &options, &commands) or {
		c.fail_operation(mut op, ordinary(err.msg()))
		return true
	}
	op.phase = .applying_initial
	return true
}

fn (mut c AcpV2Connection) complete_open_response(mut op Operation) ! {
	if c.released { return error('Connection was released') }
	if !c.retain_thread(op.thread_id) { return error('Session was released') }
	op.temporary_thread = true
	mut session := c.sessions[op.session_id] or { return error('Session was released') }
	if mut replay := session.replay {
		// Older agents may omit a replay marker. The response certifies replay;
		// preserve child state received after a marker and before this response.
		replay.finished = true
		replay.completed.clear()
		session.replay = replay
		c.sessions[op.session_id] = session
	}
	thread_state := c.threads[op.thread_id] or { return error('Session was released') }
	if !thread_state.has_received_session_state {
		c.logs << 'Agent resumed the session without reporting its current foreground state; activity remains unconfirmed'
	}
	options := array_field(&op.response, 'configOptions')
	commands := array_field(&op.response, 'availableCommands')
	op.native_id = c.apply_initial_state(op.thread_id, &options, &commands)!
	op.phase = .applying_initial
}

pub fn (mut c AcpV2Connection) close_session(session_id string) Task {
	if !c.supports_close_session() { return c.failed_task('Closing sessions is not supported') }
	if c.is_subagent_session(session_id.clone()) {
		// The agent releases a subagent when its parent closes.
		return c.failed_task('ACP subagent sessions are closed with their parent')
	}
	mut owner := c.session_owners[session_id] or { return c.failed_task('Session has been released') }
	if closing := owner.closing { return c.observe_close(closing, owner.thread_id) }
	if is_connection_closed(c) { return c.failed_task('Agent connection is closed') }
	if owner.initialization != none { return c.failed_task('Session is still initializing') }
	if !c.thread_alive(owner.thread_id) { return c.failed_task('Session has been released') }
	task := c.add_operation(&Operation{
		kind:       .close_session
		method:     'session/close'
		params:     json2.Any({
			'sessionId': json2.Any(session_id.clone())
		})
		session_id: session_id.clone()
		thread_id:  owner.thread_id
	})
	mut record := c.tasks[task.id] or { return task }
	record.thread_id = owner.thread_id
	record.holds_thread = c.retain_thread(owner.thread_id)
	c.tasks[task.id] = record.clone()
	owner.closing = record.operation_id
	c.session_owners[session_id] = owner.clone()
	thread_state := c.threads[owner.thread_id] or { return task }
	// Native prepare_session_close is synchronous before the response task polls.
	mut op := c.operations[record.operation_id] or { return task }
	op.native_id = c.native.enqueue(&NativeRequest{ kind: .prepare_session_close, thread_id: owner.thread_id, native_lease: thread_state.capture.native_lease }) or {
		c.fail_operation(mut op, ordinary(err.msg()))
		return task
	}
	c.operations[op.id] = op
	return task
}

fn (mut c AcpV2Connection) progress_failed_session(mut op Operation) bool {
	if op.kind == .open_session {
		// Cancellation preserves the response and its preceding replay while keeping
		// only the weak owner reserved, without retaining an abandoned view.
		if c.thread_alive(op.thread_id) {
			thread_state := c.threads[op.thread_id] or {
				c.remove_session(op.session_id, op.thread_id)
				c.finish_operation(mut op)
				return true
			}
			op.native_id = c.native.enqueue(&NativeRequest{ kind: .invalidate_replayed_subagent_state, thread_id: op.thread_id, native_lease: thread_state.capture.native_lease }) or { 0 }
			op.phase = .cleanup
		} else {
			c.remove_session(op.session_id, op.thread_id)
			c.finish_operation(mut op)
		}
	} else if op.kind == .close_session {
		if failure := clone_failure(op.failure) {
			if failure.kind == .resource_not_found { op.failure = none }
		}
		if op.failure == none {
			// Stop cannot wake before final updates pass the response foreground barrier.
			if c.thread_alive(op.thread_id) {
				thread_state := c.threads[op.thread_id] or {
					c.finish_operation(mut op)
					return true
				}
				op.native_id = c.native.enqueue(&NativeRequest{ kind: .handle_session_closed, thread_id: op.thread_id, native_lease: thread_state.capture.native_lease }) or { 0 }
				op.phase = .closing_native
			} else {
				c.remove_session(op.session_id, op.thread_id)
				c.finish_operation(mut op)
			}
		} else {
			if mut owner := c.session_owners[op.session_id] {
				if owner.thread_id == op.thread_id {
					owner.closing = none
					c.session_owners[op.session_id] = owner
				}
			}
			if !c.thread_alive(op.thread_id) { c.remove_session(op.session_id, op.thread_id) }
			c.finish_operation(mut op)
		}
	} else {
		c.finish_operation(mut op)
	}
	return true
}

fn (mut c AcpV2Connection) bind_open_callers(mut op Operation) {
	for id in op.callers {
		mut task := c.tasks[id] or { continue }
		if task.abandoned || task.holds_thread { continue }
		task.thread_id = op.thread_id
		task.holds_thread = c.retain_thread(op.thread_id)
		c.tasks[id] = task
	}
}

fn (mut c AcpV2Connection) transfer_session_callers(mut op Operation, target_id u64) {
	mut target := c.operations[target_id] or {
		c.fail_operation(mut op, ordinary('Session initialization is unavailable'))
		return
	}
	for id in op.callers {
		mut task := c.tasks[id] or { continue }
		if task.abandoned { continue }
		task.operation_id = target_id
		if target.thread_id != 0 && !task.holds_thread {
			task.thread_id = target.thread_id
			task.holds_thread = c.retain_thread(target.thread_id)
		}
		c.tasks[id] = task
		target.callers << id
	}
	op.callers.clear()
	c.operations[target_id] = target.clone()
	if target.phase == .done { c.finish_operation(mut target) }
	c.finish_operation(mut op)
}
