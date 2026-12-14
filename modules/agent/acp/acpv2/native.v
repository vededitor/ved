// SPDX-License-Identifier: GPL-3.0-or-later
module acpv2

import modules.agent.acp.acpv1
import json2

pub fn (mut adapter NativeAdapter) enqueue(request &NativeRequest) !u64 {
	if !adapter.enabled { return error('ACP v2 native adapter is unavailable') }
	adapter.next_id++
	id := adapter.next_id
	adapter.requests << NativeRequest{ id: id, kind: request.kind, thread_id: request.thread_id, native_lease: request.native_lease, project_id: request.project_id, project_native_lease: request.project_native_lease, session_id: request.session_id.clone(), request_id: request.request_id, agent_id: request.agent_id.clone(), agent_server_store_id: request.agent_server_store_id, title: clone_string(request.title), context: request.context.clone(), payload: acpv1.clone_protocol(&request.payload) }
	adapter.outstanding[id] = request.kind
	return id
}

pub fn (mut adapter NativeAdapter) take_requests() []NativeRequest {
	mut result := []NativeRequest{}
	for request in adapter.requests { result << request.clone() }
	adapter.requests.clear()
	return result
}

pub fn (mut adapter NativeAdapter) complete(id u64, reply &NativeReply) ! {
	if id !in adapter.outstanding || id in adapter.replies {
		return error('Unknown or completed ACP v2 native request')
	}
	if capture := reply.capture {
		kind := adapter.outstanding[id] or { return error('Unknown native operation') }
		if kind != .create_thread {
			return error('Only thread creation can return a root thread capture')
		}
		if capture.thread_id == 0 || capture.native_lease == 0 {
			return error('A native Entity capture requires thread and strong lease identities')
		}
	}
	adapter.replies[id] = reply.clone()
}

fn (mut adapter NativeAdapter) take_reply(id u64) ?NativeReply {
	reply := adapter.replies[id] or { return none }
	result := reply.clone()
	adapter.replies.delete(id)
	adapter.outstanding.delete(id)
	return result
}

pub fn (c &AcpV2Connection) thread_alive(thread_id u64) bool {
	thread_state := c.threads[thread_id] or { return false }
	return thread_state.alive && thread_state.strong_refs > 0 && thread_state.capture.native_lease != 0
}

fn (mut c AcpV2Connection) retain_thread(thread_id u64) bool {
	if !c.thread_alive(thread_id) { return false }
	mut thread_state := c.threads[thread_id] or { return false }
	thread_state.strong_refs++
	c.threads[thread_id] = thread_state
	return true
}

pub fn (mut c AcpV2Connection) release_thread(thread_id u64) {
	mut thread_state := c.threads[thread_id] or { return }
	if thread_state.strong_refs == 0 { return }
	thread_state.strong_refs--
	if thread_state.strong_refs > 0 {
		c.threads[thread_id] = thread_state
		return
	}
	thread_state.alive = false
	children := c.threads.keys()
	for child_id in children {
		child := c.threads[child_id] or { continue }
		if child.parent_thread_id == thread_id { c.release_thread(child_id) }
	}
	c.threads[thread_id] = thread_state.clone()
	c.queue_cleanup(NativeRequest{ kind: .release_entity_lease, thread_id: thread_id, native_lease: thread_state.capture.native_lease })
	if c.released { return }
	owner := c.session_owners[thread_state.session_id] or { return }
	if owner.thread_id != thread_id { return }
	if initialization := owner.initialization {
		if initialization.request_id != 0 { c.rpc.cancel_request(initialization.request_id) }
		c.cancel_request_elicitations(initialization.request_id)
	} else if owner.closing == none {
		c.remove_session(thread_state.session_id, thread_id)
	}
}

pub fn (mut c AcpV2Connection) release_lease(lease ThreadLease) {
	c.release_thread(lease.thread_id)
}

fn (mut c AcpV2Connection) queue_cleanup(request NativeRequest) {
	id := c.native.enqueue(&request) or {
		c.logs << err.msg()
		return
	}
	c.cleanup_requests << id
}

pub fn (mut c AcpV2Connection) register_request(request_id u64) {
	// SDK request IDs never contain null in outgoing or accepted v2 requests.
	c.active_request_scopes[request_id] = true
}

pub fn (mut c AcpV2Connection) cancel_request_elicitations(request_id u64) {
	c.active_request_scopes.delete(request_id)
	c.queue_cleanup(NativeRequest{ kind: .cancel_request_elicitations, request_id: request_id })
}

pub fn (mut c AcpV2Connection) finish_request(request_id u64) !u64 {
	c.active_request_scopes.delete(request_id)
	return c.native.enqueue(&NativeRequest{ kind: .finish_request, request_id: request_id })
}

pub fn (mut c AcpV2Connection) begin_session_creation(request_id u64) !u64 {
	c.pending_creation_scopes[request_id] = true
	return c.native.enqueue(&NativeRequest{ kind: .begin_session_creation, request_id: request_id })
}

pub fn (mut c AcpV2Connection) finish_session_creation(request_id u64) {
	c.pending_creation_scopes.delete(request_id)
	c.queue_cleanup(NativeRequest{ kind: .finish_session_creation, request_id: request_id })
}

fn (mut c AcpV2Connection) apply_native_changes(reply &NativeReply) ! {
	for registration in reply.registrations {
		if registration.session_id in c.sessions {
			return error('Agent returned a session ID that is already registered')
		}
		root := c.sessions[registration.root_session_id] or { return error('Subagent parent session is not registered') }
		parent_thread := c.threads[root.thread_id] or { return error('Subagent parent thread is unavailable') }
		c.next_config_cell++
		cell_id := c.next_config_cell
		c.config_cells[cell_id] = ConfigOptions{ id: cell_id, options: clone_values(registration.config_options) }
		c.threads[registration.capture.thread_id] = ThreadState{ capture: registration.capture.clone(), session_id: registration.session_id.clone(), project_id: parent_thread.project_id, parent_thread_id: root.thread_id, strong_refs: 1 }
		c.sessions[registration.session_id] = AcpSession{ thread_id: registration.capture.thread_id, subagent_root: registration.root_session_id.clone(), config_cell_id: cell_id, release_subscription: registration.capture.release_subscription }
	}
	for mutation in reply.session_mutations {
		mut session := c.sessions[mutation.session_id] or { continue }
		if session.thread_id != mutation.expected_thread_id { continue }
		if mutation.remove_registration {
			c.sessions.delete(mutation.session_id)
			continue
		}
		if values := mutation.config_options {
			if mut options := c.config_cells[session.config_cell_id] {
				options.options = clone_values(values)
				options.revision++
				c.config_cells[options.id] = options
			}
		}
		if mut replay := session.replay {
			if finished := mutation.replay_finished { replay.finished = finished }
			if completed := mutation.replay_completed { replay.completed = completed.clone() }
			session.replay = replay
		}
		c.sessions[mutation.session_id] = session
	}
	if status := reply.auth_status_update { c.receive_auth_status(&status) }
	for thread_id in reply.state_received_threads {
		mut thread_state := c.threads[thread_id] or { continue }
		thread_state.has_received_session_state = true
		c.threads[thread_id] = thread_state
	}
}

pub fn (mut c AcpV2Connection) receive_incoming(incoming acpv1.RpcIncoming) ! {
	c.rpc.receive_incoming(incoming)!
}

fn (mut c AcpV2Connection) progress_ingress() bool {
	if c.native_ingress != 0 {
		reply := c.native.take_reply(c.native_ingress) or { return false }
		if failure := reply.failure { c.logs << failure.message.clone() }
		c.apply_native_changes(&reply) or { c.logs << err.msg() }
		c.native_ingress = 0
		c.native_ingress_id = 0
		c.rpc.finish_incoming()
		return true
	}
	incoming := c.rpc.take_incoming() or { return false }
	c.native_ingress_id = incoming.id
	c.native_ingress = c.native.enqueue(&NativeRequest{
		kind:       .dispatch_ingress
		request_id: incoming.id
		payload:    json2.Any({
			'method':    json2.Any(incoming.method.clone())
			'params':    acpv1.clone_protocol(&incoming.params)
			'cancelled': json2.Any(incoming.cancelled)
			'request':   json2.Any(incoming.kind == .request)
		})
	}) or {
		if incoming.kind == .request {
			c.rpc.respond_error(incoming.id, acpv1.RpcFailure{ code: -32603, message: err.msg() }) or {}
		}
		c.rpc.finish_incoming()
		return true
	}
	return true
}

pub fn (mut c AcpV2Connection) complete_ingress_response(id u64, reply acpv1.RpcReply) ! {
	if failure := reply.failure {
		c.rpc.respond_error(id, failure)!
	} else {
		c.rpc.respond(id, acpv1.clone_protocol(&reply.value))!
	}
}

pub fn (mut c AcpV2Connection) take_task_thread(task_id u64) !ThreadLease {
	mut task := c.tasks[task_id] or { return error('Unknown ACP v2 task') }
	if !task.done || task.abandoned || task.failure != none || !task.holds_thread {
		return error('Task has no available thread lease')
	}
	thread_state := c.threads[task.thread_id] or { return error('Session has been released') }
	task.holds_thread = false
	c.tasks[task_id] = task.clone()
	return ThreadLease{ thread_id: task.thread_id, native_lease: thread_state.capture.native_lease }
}

fn (c &AcpV2Connection) task_record(id u64) ?TaskRecord {
	if task := c.tasks[id] { return task.clone() }
	return none
}
