// SPDX-License-Identifier: GPL-3.0-or-later
module acpv1

import json2

// Each call performs ready foreground work only. Wire IO and queue barriers
// remain pending until the host supplies a response or dispatches the barrier.
// No successful response is synthesized for an unavailable external service.
pub fn (mut c AcpConnection) progress_session_operations() {
	ids := (&c).session_operations.keys()
	for id in ids {
		mut operation := c.session_operation(id) or { continue }
		match operation.phase {
			.waiting_previous { c.resume_waiting_session(mut operation) }
			.prepare { c.publish_session_operation(mut operation) }
			.waiting_reply { c.receive_session_reply(mut operation) }
			.waiting_failure_drain {
				if c.rpc.drain_complete(operation.drain_id) {
					c.remove_session(operation.session_id, operation.thread_id)
					c.remove_pending_session(operation.session_id, operation.thread_id)
					c.rpc.release_response(operation.request_id)
					c.finish_session_operation(mut operation)
				}
			}
			.waiting_close_reply {
				if reply := c.rpc.poll_request(operation.close_request_id) {
					if failure := reply.failure {
						c.logs << 'ACP abandoned-session close failed with code ${failure.code}: ${failure.message}'
					}
					c.begin_session_close_drain(mut operation)
				}
			}
			.waiting_close_drain {
				if c.rpc.drain_complete(operation.drain_id) {
					c.remove_session(operation.session_id, operation.thread_id)
					c.remove_pending_session(operation.session_id, operation.thread_id)
					c.finish_session_operation(mut operation)
				}
			}
			.done {}
		}
		c.session_operations[id] = operation
	}
}

fn (mut c AcpConnection) resume_waiting_session(mut operation SessionOperation) {
	previous := c.session_operation(operation.previous_operation) or {
		operation.failure = 'Pending previous operation disappeared'
		c.finish_session_operation(mut operation)
		return
	}
	if previous.phase != .done { return }
	if failure := previous.failure { c.logs << failure }
	if !c.operation_has_callers(operation.id) {
		operation.phase = .done
		return
	}
	for caller_id in operation.caller_ids {
		original := c.session_task_record(caller_id) or { continue }
		if original.status != .pending { continue }
		replacement := c.open_or_create_session(operation.session_id, operation.project_id,
			operation.work_dirs, operation.title, operation.replays_history, operation.kind) or {
			operation.failure = err.msg()
			c.finish_session_operation(mut operation)
			return
		}
		mut replacement_record := c.session_task_record(replacement.id) or { continue }
		new_operation_id := replacement_record.operation_id
		replacement_record.id = caller_id
		c.session_tasks[caller_id] = replacement_record
		c.session_tasks.delete(replacement.id)
		if mut new_operation := c.session_operation(new_operation_id) {
			for index, task_id in new_operation.caller_ids {
				if task_id == replacement.id { new_operation.caller_ids[index] = caller_id }
			}
			// MCP configuration was captured before the original wait, like the
			// source FnOnce closure, not recalculated after an abandoned close.
			if new_operation.caller_ids.len == 1 && new_operation.phase == .prepare {
				new_operation.mcp_servers = operation.mcp_servers.clone()
			}
			c.session_operations[new_operation_id] = new_operation
		}
	}
	operation.phase = .done
}

fn (mut c AcpConnection) publish_session_operation(mut operation SessionOperation) {
	if operation.kind == .close {
		c.begin_session_close(mut operation)
		return
	}
	if !c.operation_has_callers(operation.id) {
		// A load abandoned before it starts must not publish a wire request.
		if operation.kind != .new_session {
			c.remove_session(operation.session_id, operation.thread_id)
			c.remove_pending_session(operation.session_id, operation.thread_id)
		}
		operation.phase = .done
		return
	}
	directories := c.session_directories_from_work_dirs(operation.work_dirs) or {
		operation.failure = err.msg()
		c.remove_session(operation.session_id, operation.thread_id)
		c.remove_pending_session(operation.session_id, operation.thread_id)
		c.finish_session_operation(mut operation)
		return
	}
	mut request := json2.Any(json2.null)
	mut method := ''
	match operation.kind {
		.new_session {
			request = directories.into_new_session_request(operation.mcp_servers.clone())
			if operation.initial_config_options {
				// The later default pass still retries ignored/dependent defaults.
				if request is map[string]json2.Any {
					mut fields := request.clone()
					fields['configOptions'] = json2.Any(c.defaults.initial_config_options())
					request = json2.Any(fields)
				}
			}
			method = 'session/new'
		}
		.load {
			request = directories.into_load_session_request(operation.session_id, operation.mcp_servers.clone())
			method = 'session/load'
		}
		.resume {
			request = directories.into_resume_session_request(operation.session_id, operation.mcp_servers.clone())
			method = 'session/resume'
		}
		.close {}
	}
	operation.request_id = ordered_response(mut c.rpc, method, request) or {
		operation.failure = err.msg()
		c.remove_session(operation.session_id, operation.thread_id)
		c.remove_pending_session(operation.session_id, operation.thread_id)
		c.finish_session_operation(mut operation)
		return
	}
	operation.phase = .waiting_reply
}

fn (mut c AcpConnection) receive_session_reply(mut operation SessionOperation) {
	reply := c.rpc.poll_request(operation.request_id) or { return }
	if failure := reply.failure {
		operation.failure = failure.message.clone()
		operation.rpc_failure = failure.clone()
		if operation.kind == .new_session {
			c.rpc.release_response(operation.request_id)
			c.finish_session_operation(mut operation)
			return
		}
		// Failed replay must drain before a replacement receives notifications
		// under the same ID. The response gate remains held during the drain.
		operation.drain_id = c.rpc.drain_foreground() or {
			c.logs << err.msg()
			c.remove_session(operation.session_id, operation.thread_id)
			c.remove_pending_session(operation.session_id, operation.thread_id)
			c.rpc.release_response(operation.request_id)
			c.finish_session_operation(mut operation)
			return
		}
		operation.phase = .waiting_failure_drain
		return
	}
	if operation.kind == .new_session {
		c.apply_new_session_response(mut operation, reply.value)
	} else {
		c.apply_loaded_session_response(mut operation, reply.value)
	}
}

fn (mut c AcpConnection) apply_loaded_session_response(mut operation SessionOperation, value json2.Any) {
	state := c.config_state(session_optional_json(value, 'modes'), session_optional_json(value, 'configOptions')) or {
		operation.failure = err.msg()
		c.remove_session(operation.session_id, operation.thread_id)
		c.remove_pending_session(operation.session_id, operation.thread_id)
		c.rpc.release_response(operation.request_id)
		c.finish_session_operation(mut operation)
		return
	}
	if c.thread_alive(operation.thread_id) {
		mut session := c.session_snapshot(operation.session_id) or {
			operation.failure = 'session was closed or replaced before load completed'
			c.remove_pending_session(operation.session_id, operation.thread_id)
			c.rpc.release_response(operation.request_id)
			c.finish_session_operation(mut operation)
			return
		}
		if session.thread_id != operation.thread_id {
			operation.failure = 'session was closed or replaced before load completed'
			c.remove_pending_session(operation.session_id, operation.thread_id)
			c.rpc.release_response(operation.request_id)
			c.finish_session_operation(mut operation)
			return
		}
		session.mode_id = state.mode_id
		session.config_id = state.config_id
		if mut replay := session.replay {
			replay.finished = true
			session.replay = replay
		}
		c.sessions[operation.session_id] = session
		operation.config_applied = true
		c.remove_pending_session(operation.session_id, operation.thread_id)
		// Replay's response boundary is released only after every live cell and
		// the finished flag is committed to the canonical session.
		c.rpc.release_response(operation.request_id)
		c.finish_session_operation(mut operation)
		return
	}
	// Closing needs another response, so later agent messages must flow first.
	c.rpc.release_response(operation.request_id)
	c.begin_session_close(mut operation)
}

fn (mut c AcpConnection) apply_new_session_response(mut operation SessionOperation, value json2.Any) {
	id_value := session_optional_json(value, 'sessionId') or {
		operation.failure = 'ACP new-session response omitted sessionId'
		c.rpc.release_response(operation.request_id)
		c.finish_session_operation(mut operation)
		return
	}
	if id_value is string {
		operation.session_id = id_value.clone()
	} else {
		operation.failure = 'ACP new-session response sessionId is not a string'
		c.rpc.release_response(operation.request_id)
		c.finish_session_operation(mut operation)
		return
	}
	if !c.operation_has_callers(operation.id) {
		c.rpc.release_response(operation.request_id)
		c.begin_session_close(mut operation)
		return
	}
	state := c.config_state(session_optional_json(value, 'modes'), session_optional_json(value, 'configOptions')) or {
		operation.failure = err.msg()
		// The caller observes conversion failure immediately. The SDK callback
		// closes the unregistered remote session independently of that caller.
		c.finish_session_callers(mut operation)
		c.rpc.release_response(operation.request_id)
		c.begin_session_close(mut operation)
		return
	}
	if mode_id := state.mode_id {
		if default_mode := c.defaults.mode() {
			modes := c.mode_state(mode_id) or { SessionModeState{} }
			mut has_mode := false
			mut available := []string{}
			for mode in modes.available_modes {
				id := cfg_field_string(mode, 'id') or { '' }
				name := cfg_field_string(mode, 'name') or { '' }
				available << '- `${id}`: ${name}'
				if id == default_mode { has_mode = true }
			}
			if has_mode {
				facade := AcpSessionModes{ session_id: operation.session_id.clone(), cell_id: mode_id }
				facade.set_mode(default_mode, mut c) or { c.logs << err.msg() }
			} else {
				c.logs << '`${default_mode}` is not valid ${c.id} mode. Available options:\n${available.join('\n')}'
			}
		}
	}
	mut default_task := ?u64(none)
	if config_id := state.config_id {
		if task_id := c.apply_default_config_options(operation.session_id, config_id) {
			default_task = task_id
		} else {
			c.logs << err.msg()
		}
	}
	thread_id := c.new_thread(operation.session_id, operation.project_id, operation.work_dirs, none, none)
	operation.thread_id = thread_id
	c.register_session(operation.session_id, thread_id, none, state.mode_id, state.config_id, default_task)
	operation.config_applied = true
	// Registration is the new-session callback's ordering acknowledgement.
	c.finish_session_operation(mut operation)
	c.rpc.release_response(operation.request_id)
	// Rust's scope guard still cancels a completed prepared request; cancellation
	// is harmless once the response has settled, and never deletes its reply.
	c.rpc.cancel_request(operation.request_id)
}

fn (mut c AcpConnection) begin_session_close(mut operation SessionOperation) {
	if c.agent_supports_session_close() && operation.session_id != '' {
		operation.close_request_id = c.rpc.send_request('session/close', json2.Any({
			'sessionId': json2.Any(operation.session_id.clone())
		})) or {
			c.logs << err.msg()
			c.begin_session_close_drain(mut operation)
			return
		}
		operation.phase = .waiting_close_reply
	} else {
		c.begin_session_close_drain(mut operation)
	}
}

fn (mut c AcpConnection) begin_session_close_drain(mut operation SessionOperation) {
	operation.drain_id = c.rpc.drain_foreground() or {
		if operation.failure == none { operation.failure = err.msg() }
		c.remove_session(operation.session_id, operation.thread_id)
		c.remove_pending_session(operation.session_id, operation.thread_id)
		c.finish_session_operation(mut operation)
		return
	}
	operation.phase = .waiting_close_drain
}

fn (mut c AcpConnection) finish_session_operation(mut operation SessionOperation) {
	operation.phase = .done
	c.finish_session_callers(mut operation)
}

fn (mut c AcpConnection) finish_session_callers(mut operation SessionOperation) {
	for caller_id in operation.caller_ids {
		mut task := c.session_task_record(caller_id) or { continue }
		if task.status != .pending { continue }
		if failure := operation.failure {
			held := task.holding_thread
			thread_id := task.thread_id
			task.holding_thread = false
			task.failure = failure.clone()
			task.rpc_failure = cfg_optional_failure(operation.rpc_failure)
			task.status = .failed
			c.session_tasks[caller_id] = task
			if held {
				if thread_state := thread_id { c.release_thread(thread_state) }
			}
			continue
		}
		if !task.holding_thread && operation.thread_id != 0 {
			c.retain_thread(operation.thread_id) or {
				task.status = .failed
				task.failure = err.msg()
				c.session_tasks[caller_id] = task
				continue
			}
			task.holding_thread = true
			task.thread_id = operation.thread_id
		}
		task.status = .ready
		c.session_tasks[caller_id] = task
	}
}
