// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

fn (mut c AcpV2Connection) add_operation(operation &Operation) Task {
	c.next_operation++
	mut op := operation.clone()
	op.id = c.next_operation
	c.next_task++
	task_id := c.next_task
	op.callers << task_id
	c.tasks[task_id] = TaskRecord{ id: task_id, operation_id: op.id }
	c.operations[op.id] = op
	return Task{ id: task_id }
}

fn (mut c AcpV2Connection) failed_task(message string) Task {
	task := c.add_operation(&Operation{ phase: .done, failure: ordinary(message) })
	mut record := c.tasks[task.id] or { return task }
	record.done = true
	record.failure = ordinary(message)
	c.tasks[task.id] = record
	return task
}

pub fn (c &AcpV2Connection) task_result(task_id u64) ?TaskResult {
	task := c.tasks[task_id] or { return none }
	return TaskResult{
		done:          task.done
		abandoned:     task.abandoned
		thread_id:     if task.thread_id != 0 {
			?u64(task.thread_id)
		} else {
			none
		}
		failure:       clone_failure(task.failure)
		list_response: clone_list_response(task.list_response)
		value:         acpv1.clone_protocol(&task.value)
	}
}

pub fn (mut c AcpV2Connection) initialized_thread(thread_id u64, initialization &SessionInitialization) Task {
	c.next_task++
	id := c.next_task
	mut op := c.operations[initialization.operation_id] or { return c.failed_task('Session initialization is unavailable') }
	holding := c.retain_thread(thread_id)
	c.tasks[id] = TaskRecord{ id: id, operation_id: op.id, thread_id: thread_id, holds_thread: holding }
	op.callers << id
	c.operations[op.id] = op.clone()
	if op.phase == .done { c.finish_operation(mut op) }
	return Task{ id: id }
}

pub fn (mut c AcpV2Connection) observe_close(operation_id u64, thread_id u64) Task {
	c.next_task++
	id := c.next_task
	mut op := c.operations[operation_id] or { return c.failed_task('Session close is unavailable') }
	holding := c.retain_thread(thread_id)
	c.tasks[id] = TaskRecord{ id: id, operation_id: op.id, thread_id: thread_id, holds_thread: holding }
	op.callers << id
	c.operations[op.id] = op.clone()
	if op.phase == .done { c.finish_operation(mut op) }
	return Task{ id: id }
}

fn (mut c AcpV2Connection) finish_operation(mut op Operation) {
	op.phase = .done
	if op.holds_project {
		op.holds_project = false
		c.release_project(op.project_id)
	}
	if op.temporary_thread {
		op.temporary_thread = false
		c.release_thread(op.thread_id)
	}
	if op.failure == none && op.method == 'session/list' {
		op.list_response = session_list_response(&op.response) or {
			op.failure = ordinary(err.msg())
			none
		}
	}
	if op.discard_result { op.response = json2.null }
	for id in op.callers {
		mut task := c.tasks[id] or { continue }
		if task.abandoned || task.done { continue }
		task.done = true
		task.failure = clone_failure(op.failure)
		task.list_response = clone_list_response(op.list_response)
		task.value = acpv1.clone_protocol(&op.response)
		if op.kind == .new_session && op.failure == none && !task.holds_thread {
			task.thread_id = op.thread_id
			task.holds_thread = c.retain_thread(op.thread_id)
		}
		if (op.kind == .close_session || op.failure != none) && task.holds_thread {
			task.holds_thread = false
			c.release_thread(task.thread_id)
		}
		c.tasks[id] = task
	}
	if op.holds_thread {
		op.holds_thread = false
		c.release_thread(op.thread_id)
	}
	c.operations[op.id] = op.clone()
}

pub fn (mut c AcpV2Connection) abandon_task(task_id u64) {
	mut task := c.tasks[task_id] or { return }
	if task.abandoned { return }
	task.abandoned = true
	if task.holds_thread {
		task.holds_thread = false
		c.release_thread(task.thread_id)
	}
	c.tasks[task_id] = task.clone()
	mut op := c.operations[task.operation_id] or { return }
	mut has_caller := false
	for id in op.callers {
		if record := c.task_record(id) {
			if !record.abandoned { has_caller = true }
		}
	}
	if has_caller || op.phase == .done { return }
	if op.kind in [.open_session, .close_session] {
		// Shared close and initialization futures outlive individual observers.
		// Weak thread release cancels initialization while reserving its identity.
		return
	}
	op.abandoned = true
	if op.request_id != 0 {
		if op.phase == .waiting_reply { c.rpc.cancel_request(op.request_id) }
		c.cancel_request_elicitations(op.request_id)
	}
	if op.kind == .new_session && op.pending_creation {
		c.finish_session_creation(op.request_id)
		op.pending_creation = false
	}
	if op.holds_thread && op.phase in [.defaults, .waiting_default, .warning_notice] {
		c.cleanup_new_session(mut op)
	}
	if op.phase == .unpolled { c.finish_operation(mut op) }
	if op.request_id != 0 && c.rpc.request_ready(op.request_id) && (op.phase == .waiting_reply || (op.kind == .receipt && op.native_id == 0)) {
		c.abandon_ordered_response(mut op)
	}
	c.operations[op.id] = op
}

pub fn (mut c AcpV2Connection) scoped_request(method string, params &json2.Any) Task {
	// Publish only when polled: an eager child can otherwise outrun caller drop.
	return c.add_operation(&Operation{ kind: .scoped, method: method, params: acpv1.clone_protocol(params) })
}

pub fn (mut c AcpV2Connection) ordered_response(method string, params &json2.Any) Task {
	return c.ordered_prepared_response(&Operation{ kind: .ordered, method: method, params: acpv1.clone_protocol(params) })
}

fn (mut c AcpV2Connection) ordered_prepared_response(op &Operation) Task {
	return c.add_operation(op)
}

pub fn (mut c AcpV2Connection) ordered_request(method string, params &json2.Any) Task {
	return c.ordered_response(method, params)
}

fn (c &AcpV2Connection) preflight(op &Operation) ! {
	if c.released { return error('Connection was released') }
	if op.kind != .auth_query && !c.native.enabled {
		return error('ACP v2 native adapter is unavailable')
	}
	if op.kind == .set_config {
		facade := V2SessionConfigOptions{ session_id: op.session_id.clone(), thread_id: op.thread_id, cell_id: op.config_cell_id }
		facade.validate(c, op.config_id, &op.config_value)!
	} else if op.kind == .receipt {
		owner := c.session_owners[op.session_id] or { return error('Session has been released or replaced') }
		owner.ensure_ready(c, op.thread_id, op.session_id)!
	} else if op.kind == .close_session {
		owner := c.session_owners[op.session_id] or { return error('Session close was superseded') }
		session := c.sessions[op.session_id] or { return error('Session close was superseded') }
		if owner.thread_id != op.thread_id || owner.closing == none || session.thread_id != op.thread_id {
			return error('Session close was superseded')
		}
	}
}

fn (mut c AcpV2Connection) publish_operation(mut op Operation) ! {
	c.preflight(op)!
	ordered := op.kind !in [.scoped, .auth_query]
	op.request_id = if ordered {
		c.rpc.send_ordered_request(op.method.clone(), acpv1.clone_protocol(&op.params))!
	} else {
		c.rpc.send_request(op.method.clone(), acpv1.clone_protocol(&op.params))!
	}
	// Publication precedes caller-drop cancellation; early SDK cancellation is inert.
	if op.kind != .auth_query { c.register_request(op.request_id) }
	if op.kind == .new_session {
		op.pending_creation = true
		op.native_id = c.begin_session_creation(op.request_id)!
	}
	if op.kind == .open_session {
		mut owner := c.session_owners[op.session_id] or { return error('Session was released before initialization') }
		owner.initialization = SessionInitialization{ operation_id: op.id, request_id: op.request_id }
		c.session_owners[op.session_id] = owner
	}
	op.phase = .waiting_reply
}

pub fn (mut c AcpV2Connection) receive_reply(request_id u64, reply acpv1.RpcReply) ! {
	c.rpc.receive_reply(request_id, reply)!
}

// Supply typed SDK classifications where external error-chain downcasts are needed.
pub fn (mut c AcpV2Connection) receive_failure(request_id u64, failure &Failure) ! {
	ids := c.operations.keys()
	for id in ids {
		mut op := c.operations[id] or { continue }
		if op.request_id == request_id {
			op.failure = failure.clone()
			c.operations[id] = op
		}
	}
	rpc_failure := failure.protocol or { acpv1.RpcFailure{ code: -32603, message: failure.message.clone() } }
	c.rpc.receive_reply(request_id, acpv1.RpcReply{ failure: rpc_failure })!
}

pub fn (mut c AcpV2Connection) response_callback_dropped(request_id u64) {
	c.receive_failure(request_id, &Failure{ kind: .response_callback_dropped, message: 'ACP ordered response callback ended' }) or { c.logs << err.msg() }
}

pub fn (mut c AcpV2Connection) application_callback_dropped(operation_id u64) {
	mut op := c.operations[operation_id] or { return }
	op.callback_live = false
	c.operations[operation_id] = op
}

fn (mut c AcpV2Connection) queue_close_undelivered(session_id string) {
	if session_id == '' { return }
	c.queue_cleanup(NativeRequest{ kind: .close_undelivered_session, session_id: session_id })
}

fn (mut c AcpV2Connection) abandon_ordered_response(mut op Operation) {
	op.abandoned = true
	if op.native_id != 0 && op.native_id in c.native.outstanding {
		c.cleanup_requests << op.native_id
	}
	c.active_request_scopes.delete(op.request_id)
	op.native_id = c.native.enqueue(&NativeRequest{ kind: .cancel_request_elicitations, request_id: op.request_id }) or {
		c.logs << err.msg()
		c.rpc.release_response(op.request_id)
		c.finish_operation(mut op)
		return
	}
	op.abandon_step = 0
	op.phase = .abandoning
}

fn (mut c AcpV2Connection) apply_ordered_response(mut op Operation) ! {
	if op.temporary_thread {
		op.temporary_thread = false
		c.release_thread(op.thread_id)
	}
	if op.abandoned {
		c.abandon_ordered_response(mut op)
		return
	}
	op.application_success = op.failure == none
	if op.application_success {
		op.drain_id = c.rpc.drain_foreground()!
		op.phase = .draining
	} else {
		c.acknowledge_operation(mut op)!
	}
}

fn (mut c AcpV2Connection) acknowledge_operation(mut op Operation) ! {
	if !op.callback_live && op.failure == none {
		op.failure = ordinary('ACP response ordering callback ended before application')
	}
	op.application_acknowledged = true
	if op.application_success && op.callback_live {
		op.native_id = c.finish_request(op.request_id)!
	} else {
		c.active_request_scopes.delete(op.request_id)
		op.native_id = c.native.enqueue(&NativeRequest{ kind: .cancel_request_elicitations, request_id: op.request_id })!
	}
	op.phase = .acknowledging
}

pub fn (mut c AcpV2Connection) progress() {
	// Each pass performs bounded, nonblocking continuation work. Native operations
	// and transport replies require explicit real completions from their adapters.
	for _ in 0 .. 10000 {
		mut advanced := c.progress_startup()
		if c.progress_ingress() { advanced = true }
		ids := c.operations.keys()
		for id in ids {
			mut op := c.operations[id] or { continue }
			if op.phase == .done { continue }
			if c.progress_operation(mut op) { advanced = true }
			c.operations[id] = op
		}
		mut pending_cleanup := []u64{}
		for id in c.cleanup_requests {
			if reply := c.native.take_reply(id) {
				if failure := reply.failure { c.logs << failure.message.clone() }
				advanced = true
			} else {
				pending_cleanup << id
			}
		}
		c.cleanup_requests = pending_cleanup
		if !advanced { break }
	}
}

fn (mut c AcpV2Connection) fail_operation(mut op Operation, failure Failure) {
	op.failure = failure
	if op.kind == .new_session && (op.close_on_error || op.thread_id != 0) {
		c.cleanup_new_session(mut op)
	}
	if op.kind == .open_session { c.remove_pending_open(op.session_id.clone(), op.id) }
	if op.request_id != 0 && c.rpc.request_ready(op.request_id) {
		c.apply_ordered_response(mut op) or {
			op.failure = ordinary(err.msg())
			c.rpc.release_response(op.request_id)
			c.finish_operation(mut op)
		}
	} else {
		if op.kind == .close_session {
			op.drain_id = c.rpc.drain_foreground() or { 0 }
			op.phase = .failure_drain
			return
		}
		if op.kind == .open_session { c.remove_session(op.session_id, op.thread_id) }
		c.finish_operation(mut op)
	}
}

fn (mut c AcpV2Connection) progress_operation(mut op Operation) bool {
	match op.phase {
		.unpolled {
			if op.abandoned {
				c.finish_operation(mut op)
				return true
			}
			if op.kind == .terminal_auth { return c.progress_terminal_auth(mut op) }
			if op.kind == .open_session { return c.start_open_operation(mut op) }
			if op.kind == .close_session && op.native_id != 0 {
				reply := c.native.take_reply(op.native_id) or { return false }
				op.native_id = 0
				if failure := reply.failure {
					c.fail_operation(mut op, failure)
					return true
				}
			}
			c.publish_operation(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
			return true
		}
		.waiting_previous {
			previous := c.operations[op.previous] or {
				c.fail_operation(mut op, ordinary('Previous session initialization is unavailable'))
				return true
			}
			if previous.phase != .done { return false }
			if failure := previous.failure {
				c.logs << 'Abandoned session initialization ended: ${failure.message}'
			}
			op.refresh_context = true
			op.phase = .unpolled
			return true
		}
		.creating_thread { return c.progress_created_thread(mut op) }
		.marking_unconfirmed {
			reply := c.native.take_reply(op.native_id) or { return false }
			if failure := reply.failure {
				c.fail_operation(mut op, failure)
				return true
			}
			if !c.thread_alive(op.thread_id) {
				c.remove_session(op.session_id, op.thread_id)
				c.finish_operation(mut op)
				return true
			}
			c.publish_operation(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
			return true
		}
		.waiting_reply { return c.progress_reply(mut op) }
		.taking_pending { return c.progress_pending_notifications(mut op) }
		.applying_notifications { return c.progress_notifications(mut op) }
		.applying_initial, .waiting_native {
			reply := c.native.take_reply(op.native_id) or { return false }
			if failure := reply.failure {
				c.fail_operation(mut op, failure)
				return true
			}
			c.apply_native_changes(&reply) or {
				c.fail_operation(mut op, ordinary(err.msg()))
				return true
			}
			c.apply_ordered_response(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
			return true
		}
		.draining {
			if !c.rpc.drain_complete(op.drain_id) { return false }
			c.acknowledge_operation(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
			return true
		}
		.acknowledging {
			reply := c.native.take_reply(op.native_id) or { return false }
			if failure := reply.failure { c.logs << failure.message.clone() }
			op.drain_id = c.rpc.drain_foreground() or { 0 }
			op.phase = .callback_drain
			return true
		}
		.callback_drain {
			if !c.rpc.drain_complete(op.drain_id) { return false }
			c.rpc.release_response(op.request_id)
			if op.pending_creation {
				c.finish_session_creation(op.request_id)
				op.pending_creation = false
			}
			c.after_acknowledgement(mut op)
			return true
		}
		.abandoning { return c.progress_abandoned_response(mut op) }
		.defaults, .waiting_default, .warning_notice { return c.progress_defaults(mut op) }
		.failure_drain {
			if !c.rpc.drain_complete(op.drain_id) { return false }
			return c.progress_failed_session(mut op)
		}
		.closing_native, .cleanup {
			if op.native_id != 0 {
				reply := c.native.take_reply(op.native_id) or { return false }
				if failure := reply.failure { c.logs << failure.message.clone() }
			}
			c.remove_session(op.session_id, op.thread_id)
			c.finish_operation(mut op)
			return true
		}
		.done { return false }
	}
}

fn (mut c AcpV2Connection) progress_reply(mut op Operation) bool {
	if op.kind == .new_session && op.native_id != 0 {
		reply := c.native.take_reply(op.native_id) or { return false }
		op.native_id = 0
		if failure := reply.failure { op.failure = failure }
	}
	reply := c.rpc.poll_request(op.request_id) or { return false }
	op.response = acpv1.clone_protocol(&reply.value)
	if failure := reply.failure {
		if op.failure == none {
			op.failure = protocol_failure(&failure, false, failure.code == -32002)
		}
	}
	if op.kind == .auth_query {
		if op.auth_generation == c.auth_generation {
			c.auth_status_value = if op.failure == none {
				?json2.Any(acpv1.clone_protocol(&op.response))
			} else {
				none
			}
			c.auth_revision++
		}
		c.rpc.release_response(op.request_id)
		c.finish_operation(mut op)
		return true
	}
	if op.abandoned {
		c.abandon_ordered_response(mut op)
		return true
	}
	if op.kind == .receipt {
		if failure := clone_failure(op.failure) {
			if failure.kind in [.response_callback_dropped, .disconnect] || is_connection_closed(c) {
				op.failure = Failure{ kind: .submission_disconnected, message: failure.message.clone(), protocol: failure.protocol }
			}
		}
		// ReceiptSubmission owns the application sender; the thread acknowledges it.
		for id in op.callers {
			mut task := c.tasks[id] or { continue }
			task.done = true
			task.failure = clone_failure(op.failure)
			task.list_response = clone_list_response(op.list_response)
			task.value = acpv1.clone_protocol(&op.response)
			c.tasks[id] = task
		}
		op.phase = .waiting_native
		op.native_id = 0
		return true
	}
	if op.kind == .scoped {
		if failure := clone_failure(op.failure) {
			if op.method == 'session/delete' && failure.kind == .resource_not_found {
				op.failure = none
				c.rpc.cancel_request(op.request_id)
				c.cancel_request_elicitations(op.request_id)
				c.finish_operation(mut op)
				return true
			}
			c.rpc.cancel_request(op.request_id)
			c.cancel_request_elicitations(op.request_id)
			c.finish_operation(mut op)
		} else {
			op.application_success = true
			op.native_id = c.finish_request(op.request_id) or {
				c.fail_operation(mut op, ordinary(err.msg()))
				return true
			}
			op.phase = .acknowledging
		}
		return true
	}
	if op.failure != none {
		c.apply_ordered_response(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
		return true
	}
	match op.kind {
		.new_session {
			op.session_id = required_string(&op.response, 'sessionId') or {
				c.fail_operation(mut op, ordinary(err.msg()))
				return true
			}
			op.native_id = c.native.enqueue(&NativeRequest{ kind: .take_pending_updates, request_id: op.request_id, session_id: op.session_id.clone() }) or {
				c.fail_operation(mut op, ordinary(err.msg()))
				return true
			}
			op.phase = .taking_pending
		}
		.open_session {
			c.complete_open_response(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
		}
		.set_config {
			c.complete_config_response(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
		}
		else {
			c.apply_ordered_response(mut op) or { c.fail_operation(mut op, ordinary(err.msg())) }
		}
	}
	return true
}

fn (mut c AcpV2Connection) after_acknowledgement(mut op Operation) {
	if op.kind == .new_session {
		if op.failure != none {
			if op.close_on_error || op.thread_id != 0 { c.cleanup_new_session(mut op) }
			c.finish_operation(mut op)
		} else {
			// Follow-up defaults start only after the creation acknowledgement releases
			// the response gate; they never await later SDK traffic inside that callback.
			op.phase = .defaults
		}
	} else if op.kind == .open_session {
		if op.failure != none {
			op.drain_id = c.rpc.drain_foreground() or { 0 }
			op.phase = .failure_drain
		} else {
			if c.thread_alive(op.thread_id) {
				mut owner := c.session_owners[op.session_id] or {
					c.finish_operation(mut op)
					return
				}
				if owner.thread_id == op.thread_id {
					owner.initialization = none
					c.session_owners[op.session_id] = owner
				}
			} else {
				c.remove_session(op.session_id, op.thread_id)
			}
			c.finish_operation(mut op)
		}
	} else if op.kind == .close_session {
		op.drain_id = c.rpc.drain_foreground() or { 0 }
		op.phase = .failure_drain
	} else if op.kind == .scoped {
		// Scoped completion is visible after foreground finish_request has drained.
		op.drain_id = c.rpc.drain_foreground() or { 0 }
		op.phase = .failure_drain
	} else {
		c.finish_operation(mut op)
	}
}

fn (mut c AcpV2Connection) cleanup_new_session(mut op Operation) {
	if op.session_cleanup_queued { return }
	if op.session_id == '' { op.session_id = string_field(&op.response, 'sessionId') or { '' } }
	if op.thread_id != 0 { c.remove_session(op.session_id, op.thread_id) }
	if op.session_id != '' {
		c.queue_close_undelivered(op.session_id.clone())
		op.session_cleanup_queued = true
	}
	if op.holds_thread {
		op.holds_thread = false
		c.release_thread(op.thread_id)
	}
}

fn (mut c AcpV2Connection) progress_abandoned_response(mut op Operation) bool {
	if op.abandon_step < 2 {
		reply := c.native.take_reply(op.native_id) or { return false }
		if failure := reply.failure { c.logs << failure.message.clone() }
		if op.abandon_step == 0 && op.kind == .new_session && op.failure == none && !op.session_cleanup_queued {
			if op.session_id == '' {
				op.session_id = string_field(&op.response, 'sessionId') or { '' }
			}
			if op.thread_id != 0 { c.remove_session(op.session_id, op.thread_id) }
			if op.session_id != '' {
				op.session_cleanup_queued = true
				// Completion means the sibling registered its detached close;
				// do not wait for the eventual close RPC while holding this gate.
				op.native_id = c.native.enqueue(&NativeRequest{ kind: .close_undelivered_session, session_id: op.session_id.clone() }) or {
					c.logs << err.msg()
					0
				}
				if op.native_id != 0 {
					op.abandon_step = 1
					return true
				}
			}
		}
		op.abandon_step = 2
	}
	if op.abandon_step == 2 {
		op.drain_id = c.rpc.drain_foreground() or { 0 }
		op.abandon_step = 3
	}
	if !c.rpc.drain_complete(op.drain_id) { return false }
	c.rpc.release_response(op.request_id)
	if op.pending_creation {
		c.finish_session_creation(op.request_id)
		op.pending_creation = false
	}
	c.finish_operation(mut op)
	return true
}
