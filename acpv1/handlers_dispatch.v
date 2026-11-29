// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// Handler functions dispatched from background handler closures to the
// foreground thread via the ForegroundWork channel. A native integration drains
// HandlerRuntime requests and supplies completions on this same foreground owner.
pub fn (mut c AcpConnection) dispatch_client_message(incoming RpcIncoming) {
	if c.handlers.foreground_blocked {
		c.handlers.backlog << RpcIncoming{
			kind:      incoming.kind
			id:        incoming.id
			method:    incoming.method.clone()
			params:    clone_protocol(&incoming.params)
			cancelled: incoming.cancelled
		}
		return
	}
	if incoming.cancelled { c.rpc.cancel_incoming(incoming.id) }
	if incoming.kind == .notification {
		match incoming.method {
			'session/update' { c.handle_session_notification(incoming.params) }
			'elicitation/complete' { c.handle_complete_elicitation(incoming.params) }
			'auth/status_update' { c.handle_auth_status_update(incoming.params) }
			else { c.logs << 'Unknown ACP client notification: ${incoming.method}' }
		}
		return
	}
	match incoming.method {
		'session/request_permission' { c.handle_request_permission(incoming.params, incoming.id) }
		'fs/write_text_file' { c.handle_write_text_file(incoming.params, incoming.id) }
		'fs/read_text_file' { c.handle_read_text_file(incoming.params, incoming.id) }
		'terminal/create' { c.handle_create_terminal(incoming.params, incoming.id) }
		'terminal/kill' { c.handle_kill_terminal(incoming.params, incoming.id) }
		'terminal/release' { c.handle_release_terminal(incoming.params, incoming.id) }
		'terminal/output' { c.handle_terminal_output(incoming.params, incoming.id) }
		'terminal/wait_for_exit' { c.handle_wait_for_terminal_exit(incoming.params, incoming.id) }
		'elicitation/create' { c.handle_create_elicitation(incoming.params, incoming.id) }
		else {
			c.h_respond_error(incoming.id, RpcFailure{ code: -32601, message: 'Method not found' })
		}
	}
}

fn (mut c AcpConnection) h_respond(id u64, value json2.Any) {
	c.rpc.respond(id, value) or { c.logs << err.msg() }
}

fn (mut c AcpConnection) h_respond_error(id u64, failure RpcFailure) {
	c.rpc.respond_error(id, failure) or { c.logs << err.msg() }
}

fn (mut c AcpConnection) h_begin_thread(params &json2.Any, responder_id u64) ?u64 {
	session_id := h_text(params, 'sessionId') or {
		c.h_respond_error(responder_id, h_invalid('missing sessionId'))
		return none
	}
	session := c.session_snapshot(session_id.clone()) or {
		// The shared session_thread helper returns the SDK's structured
		// session-not-found error, preserving the requested session identity.
		c.h_respond_error(responder_id, RpcFailure{
			code:    -32002
			message: 'Resource not found'
			data:    json2.Any({
				'sessionId': json2.Any(session_id)
			})
		})
		return none
	}
	return session.thread_id
}

fn (mut c AcpConnection) h_require_thread(pending &PendingHandler) bool {
	if c.thread_alive(pending.thread_id) { return true }
	c.h_finish_error(pending.clone(), h_error('Session thread has been released'))
	return false
}

fn (mut c AcpConnection) h_start(mut pending PendingHandler, operation HandlerOperation, params json2.Any) {
	mut project_id := u64(0)
	if thread_state := c.thread_snapshot(pending.thread_id) { project_id = thread_state.project_id }
	id := c.handlers.request(operation, pending.thread_id, project_id, params) or {
		if pending.step == .permission_cancel {
			c.logs << err.msg()
			c.h_finish_error(pending, h_cancelled())
		} else if pending.step == .terminal_dispose {
			c.logs << err.msg()
			c.h_finish_error(pending, h_error('Session thread has been released'))
		} else if pending.step in [.notification_pre, .notification_forward, .notification_output,
			.notification_exit] {
			c.logs << err.msg()
			c.h_notification_continue(mut pending)
		} else {
			c.h_finish_error(pending, h_error(err.msg()))
		}
		return
	}
	pending.request_id = id
	if pending.blocks_foreground {
		c.handlers.foreground_blocked = true
		c.rpc.begin_foreground()
	}
	c.handlers.pending[id] = pending
}

fn (mut c AcpConnection) h_release(pending &PendingHandler) {
	if pending.owns_thread_lease && pending.thread_id != 0 { c.release_thread(pending.thread_id) }
	if extra := pending.extra_thread_lease { c.release_thread(extra) }
	if pending.blocks_foreground { c.handlers.foreground_blocked = false }
}

fn (mut c AcpConnection) h_finish_error(pending PendingHandler, failure RpcFailure) {
	if responder_id := pending.responder_id {
		c.h_respond_error(responder_id, failure)
	} else {
		c.logs << failure.message
	}
	c.h_release(&pending)
}

fn (mut c AcpConnection) h_finish(pending PendingHandler, value json2.Any) {
	if responder_id := pending.responder_id { c.h_respond(responder_id, value) }
	c.h_release(&pending)
}

fn (mut c AcpConnection) h_request_cancelled(pending &PendingHandler) bool {
	if id := pending.responder_id { return c.rpc.incoming_cancellation(id) }
	return false
}

// ClientRuntime/connection teardown drops the detached native awaitables and
// responders. Cancellation IDs instruct the adapter to release both its future
// captures and any native result already produced but not yet applied here.
// Temporary source-synchronous Entity upgrades have one explicit release.
pub fn (mut c AcpConnection) release_client_handlers() {
	for id in c.handlers.pending_ids() {
		pending := c.handlers.pending_snapshot(id) or { continue }
		c.handlers.pending.delete(id)
		c.handlers.cancel_request(id)
		if responder := pending.responder_id { c.rpc.abandon_incoming(responder) }
		c.h_release(&pending)
	}
	for incoming in c.handlers.backlog {
		if incoming.kind == .request { c.rpc.abandon_incoming(incoming.id) }
	}
	c.handlers.backlog.clear()
	c.handlers.foreground_blocked = false
	c.handlers.enabled = false
	c.rpc.finish_incoming()
}

// session_thread returns WeakEntity<AcpThread>. Async handlers keep that weak
// identity across suspension; an external task owns only its own native captures.
// Source-synchronous foreground calls temporarily upgrade and hold a lease and
// the FIFO gate across the equivalent adapter call.
pub fn (mut c AcpConnection) progress_client_handlers() {
	for id in c.handlers.pending_ids() {
		mut pending := c.handlers.pending_snapshot(id) or { continue }
		if c.handlers.foreground_blocked && !pending.blocks_foreground { continue }
		if pending.step in [.permission_wait, .read_file, .terminal_wait]
			&& c.h_request_cancelled(&pending) {
			c.handlers.pending.delete(id)
			c.handlers.cancel_request(id)
			if pending.step == .permission_wait {
				if !c.thread_alive(pending.thread_id) {
					c.logs << 'Cannot cancel permission request: session thread has been released'
					c.h_finish_error(pending, h_cancelled())
					continue
				}
				permission_id := pending.permission_request_id or { u64(0) }
				pending.step = .permission_cancel
				c.retain_thread(pending.thread_id) or {
					c.logs << err.msg()
					c.h_finish_error(pending, h_cancelled())
					continue
				}
				pending.owns_thread_lease = true
				pending.blocks_foreground = true
				c.h_start(mut pending, .cancel_permission, json2.Any({
					'requestId': json2.Any(permission_id)
				}))
			} else {
				c.h_finish_error(pending, h_cancelled())
			}
			continue
		}
		reply := c.handlers.take_reply(id) or { continue }
		c.handlers.pending.delete(id)
		if failure := reply.failure {
			if pending.step == .permission_wait && failure.code == -32800 {
				if !c.thread_alive(pending.thread_id) {
					c.logs << 'Cannot cancel permission request: session thread has been released'
					c.h_finish_error(pending, h_cancelled())
					continue
				}
				permission_id := pending.permission_request_id or { u64(0) }
				pending.step = .permission_cancel
				c.retain_thread(pending.thread_id) or {
					c.logs << err.msg()
					c.h_finish_error(pending, h_cancelled())
					continue
				}
				pending.owns_thread_lease = true
				pending.blocks_foreground = true
				c.h_start(mut pending, .cancel_permission, json2.Any({
					'requestId': json2.Any(permission_id)
				}))
			} else if pending.step == .permission_cancel {
				c.logs << failure.message
				c.h_finish_error(pending, h_cancelled())
			} else if pending.step == .terminal_dispose {
				c.logs << failure.message
				c.h_finish_error(pending, h_error('Session thread has been released'))
			} else if pending.step in [.notification_pre, .notification_forward, .notification_output,
				.notification_exit] {
				// The source logs a failed terminal event/update and continues the
				// other independent pre/forward/post effects of this notification.
				c.logs << failure.message
				c.h_notification_continue(mut pending)
			} else {
				c.h_finish_error(pending, failure)
			}
			continue
		}
		c.h_complete_step(mut pending, reply)
	}
	// Do not drain past a newly started synchronous notification operation.
	for !c.handlers.foreground_blocked && c.handlers.backlog.len > 0 {
		incoming := c.handlers.backlog[0].clone()
		c.handlers.backlog.delete(0)
		c.dispatch_client_message(incoming)
	}
}

fn (mut c AcpConnection) h_complete_step(mut pending PendingHandler, reply HandlerReply) {
	match pending.step {
		.permission_begin {
			value := h_field(&reply.value, 'requestId') or {
				c.h_finish_error(pending, h_error('Permission adapter omitted requestId'))
				return
			}
			request_id := h_u64(&value) or {
				c.h_finish_error(pending, h_error('Invalid permission requestId'))
				return
			}
			pending.permission_request_id = request_id
			pending.step = .permission_wait
			c.h_start(mut pending, .wait_permission, clone_protocol(&reply.value))
		}
		.permission_wait {
			outcome := permission_outcome_to_v1(reply.value) or {
				c.h_finish_error(pending, h_error(err.msg()))
				return
			}
			c.h_finish(pending, json2.Any({
				'outcome': outcome
			}))
		}
		.permission_cancel { c.h_finish_error(pending, h_cancelled()) }
		.write_file, .terminal_kill, .terminal_release { c.h_finish(pending, h_empty()) }
		.read_file {
			content := h_string(&reply.value) or {
				c.h_finish_error(pending, h_error('Read-text-file adapter did not return a string'))
				return
			}
			c.h_finish(pending, json2.Any({
				'content': json2.Any(content)
			}))
		}
		.elicitation_convert {
			pending.step = .elicitation_handle
			c.h_start(mut pending, .handle_elicitation, json2.Any({
				'request': clone_protocol(&reply.value)
				'isV2':    json2.Any(false)
			}))
		}
		.elicitation_handle {
			pending.step = .elicitation_response
			c.h_start(mut pending, .convert_elicitation_response, clone_protocol(&reply.value))
		}
		.elicitation_response { c.h_finish(pending, clone_protocol(&reply.value)) }
		.elicitation_complete { c.h_finish(pending, h_empty()) }
		.subagent_convert, .subagent_apply, .subagent_state {
			c.h_complete_subagent(mut pending, reply)
		}
		.notification_pre, .notification_forward, .notification_output, .notification_exit {
			c.h_notification_continue(mut pending)
		}
		.terminal_create, .terminal_register, .terminal_dispose, .terminal_output, .terminal_wait {
			c.h_complete_terminal(mut pending, reply)
		}
	}
}
