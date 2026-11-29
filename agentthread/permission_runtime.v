// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn (mut runtime PermissionRuntime) register_grants(snapshot SandboxGrantSnapshot) u64 {
	runtime.grants << snapshot
	return u64(runtime.grants.len)
}

pub fn (runtime &PermissionRuntime) grant_snapshot(id u64) !SandboxGrantSnapshot {
	if id == 0 || id > u64(runtime.grants.len) { return error('unknown sandbox grant cell') }
	return runtime.grants[int(id - 1)].clone()
}

pub fn (mut runtime PermissionRuntime) register_weak_thread(id string, is_subagent bool) {
	for mut weak_owner in runtime.weak_threads {
		if weak_owner.id == id {
			if !weak_owner.alive { weak_owner.generation++ }
			weak_owner.alive = true
			weak_owner.is_subagent = is_subagent
			return
		}
	}
	runtime.weak_threads << PermissionWeakThread{ id: id, is_subagent: is_subagent }
}

pub fn (mut runtime PermissionRuntime) drop_weak_thread(id string) {
	for mut weak_owner in runtime.weak_threads {
		if weak_owner.id == id {
			weak_owner.alive = false
			return
		}
	}
}

fn (runtime &PermissionRuntime) weak_thread_alive(id string, generation u64) bool {
	for weak_owner in runtime.weak_threads {
		if weak_owner.id == id { return weak_owner.alive && weak_owner.generation == generation }
	}
	return false
}

fn (runtime &PermissionRuntime) permission_stream(stream ToolCallEventStream) !PermissionStreamState {
	if stream.id == 0 || stream.id > u64(runtime.streams.len) {
		return error('unknown tool-call event stream')
	}
	return runtime.streams[int(stream.id - 1)].clone()
}

fn (runtime &PermissionRuntime) permission_operation(task PermissionTask) !PermissionOperation {
	if task.id == 0 || task.id > u64(runtime.operations.len) {
		return error('unknown permission task')
	}
	return runtime.operations[int(task.id - 1)].clone()
}

fn (mut runtime PermissionRuntime) add_permission_operation(operation PermissionOperation) PermissionTask {
	runtime.operations << operation
	return PermissionTask{ id: u64(runtime.operations.len) }
}

fn (mut runtime PermissionRuntime) ready_permission(result PermissionTaskResult) PermissionTask {
	return runtime.add_permission_operation(PermissionOperation{ response_open: false, result: result })
}

fn (mut runtime PermissionRuntime) finish_permission(task PermissionTask, result PermissionTaskResult) {
	ix := int(task.id - 1)
	// Completion drops the oneshot receiver, settings subscription and captures.
	runtime.operations[ix] = PermissionOperation{ response_open: false, result: result }
}

pub fn (runtime &PermissionRuntime) poll(task PermissionTask) !PermissionTaskResult {
	operation := runtime.permission_operation(task)!
	return operation.result.clone()
}

pub fn (runtime &PermissionRuntime) has_settings_subscription(task PermissionTask) bool {
	operation := runtime.permission_operation(task) or { return false }
	return operation.settings_subscription
}

pub fn (mut runtime PermissionRuntime) abandon(task PermissionTask) ! {
	runtime.permission_operation(task)!
	runtime.finish_permission(task, PermissionTaskResult{ done: true, abandoned: true })
}

pub fn (mut runtime PermissionRuntime) respond(task PermissionTask, outcome SelectedPermissionOutcome) ! {
	operation := runtime.permission_operation(task)!
	if !operation.response_open || operation.channel_closed || operation.response != none || operation.kind == .elicitation {
		return error('authorization receiver closed')
	}
	runtime.operations[int(task.id - 1)].response = outcome
}

pub fn (mut runtime PermissionRuntime) respond_elicitation(task PermissionTask, response_json string) ! {
	operation := runtime.permission_operation(task)!
	if !operation.response_open || operation.channel_closed || operation.elicitation_response != none || operation.kind != .elicitation {
		return error('elicitation receiver closed')
	}
	runtime.operations[int(task.id - 1)].elicitation_response = response_json
}

pub fn (mut runtime PermissionRuntime) close_response_channel(task PermissionTask) ! {
	runtime.permission_operation(task)!
	runtime.operations[int(task.id - 1)].channel_closed = true
}

pub fn (mut runtime PermissionRuntime) notify_settings_changed() {
	for mut operation in runtime.operations {
		if operation.settings_subscription && !operation.result.done {
			operation.settings_changed = true
		}
	}
}

pub fn (mut runtime PermissionRuntime) take_events() []PermissionEvent {
	mut result := []PermissionEvent{}
	for event in runtime.events { result << event.clone() }
	runtime.events.clear()
	return result
}

pub fn (mut runtime PermissionRuntime) take_effects() []PermissionEffect {
	mut result := []PermissionEffect{}
	for effect in runtime.effects {
		if effect.kind == .notify_thread && !runtime.weak_thread_alive(effect.weak_thread_id.clone(), effect.weak_generation) {
			continue
		}
		result << effect.clone()
	}
	runtime.effects.clear()
	return result
}

pub fn (mut runtime PermissionRuntime) set_cancelled(stream ToolCallEventStream, cancelled bool) ! {
	runtime.permission_stream(stream)!
	if !runtime.streams[int(stream.id - 1)].cancellation_sender_alive {
		return error('cancellation sender dropped')
	}
	runtime.streams[int(stream.id - 1)].cancelled = cancelled
}

pub fn (mut runtime PermissionRuntime) drop_cancellation_sender(stream ToolCallEventStream) ! {
	runtime.permission_stream(stream)!
	runtime.streams[int(stream.id - 1)].cancellation_sender_alive = false
}

pub fn (mut runtime PermissionRuntime) close_event_sender(stream ToolCallEventStream) ! {
	runtime.permission_stream(stream)!
	runtime.streams[int(stream.id - 1)].event_sender_alive = false
}

fn (mut runtime PermissionRuntime) permission_log(message string) {
	runtime.effects << PermissionEffect{ kind: .log_error, message: message }
}

fn (mut runtime PermissionRuntime) enqueue_permission_event(stream ToolCallEventStream, event PermissionEvent) ! {
	state := runtime.permission_stream(stream)!
	if !state.event_sender_alive { return error('event channel closed') }
	runtime.events << event
}

// Explicit polling corresponds to the Rust task's select_biased!: a ready user
// response wins over a settings notification from the same foreground batch.
// Dropped watch senders remain pending, whereas a dropped oneshot is an error.
pub fn (mut runtime PermissionRuntime) advance(task PermissionTask, dependencies &PermissionDependencies) ! {
	operation := runtime.permission_operation(task)!
	if operation.result.done { return }
	stream := ToolCallEventStream{ id: operation.stream_id }
	if response := operation.elicitation_response {
		runtime.finish_permission(task, PermissionTaskResult{ done: true, elicitation_json: response.clone() })
		return
	}
	if outcome := operation.response {
		ensure_tool_call_authorization_not_interrupted(&outcome) or {
			runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: err.msg() })
			return
		}
		match operation.kind {
			.tool {
				stream.persist_permission_outcome(mut runtime, outcome) or {
					runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: err.msg() })
					return
				}
				runtime.finish_permission(task, PermissionTaskResult{ done: true })
			}
			.sandbox {
				stream.handle_sandbox_permission_outcome(mut runtime, outcome, operation.sandbox_request, dependencies) or {
					runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: err.msg() })
					return
				}
				runtime.finish_permission(task, PermissionTaskResult{ done: true })
			}
			.sandbox_fallback {
				decision := stream.handle_sandbox_fallback_outcome(mut runtime, outcome) or {
					runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: err.msg() })
					return
				}
				runtime.finish_permission(task, PermissionTaskResult{ done: true, fallback_decision: decision })
			}
			.decision {
				runtime.finish_permission(task, PermissionTaskResult{ done: true, option_id: outcome.option_id.clone() })
			}
			.elicitation { return error('invalid authorization response for elicitation') }
		}
		return
	}
	if operation.channel_closed {
		message := if operation.kind == .elicitation {
			'elicitation channel closed'
		} else {
			'authorization channel closed'
		}
		runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: message })
		return
	}
	if !operation.settings_changed || !operation.settings_subscription { return }
	runtime.operations[int(task.id - 1)].settings_changed = false
	if operation.kind == .sandbox {
		if stream.sandbox_request_covered_by_grants(runtime, operation.sandbox_request, dependencies)! {
			outcome := operation.auto_allow or { return error('missing auto-resolution outcome') }
			// Drop the receiver before the synthetic UI response is dispatched.
			runtime.finish_permission(task, PermissionTaskResult{ done: true })
			stream.resolve_authorization(mut runtime, outcome)!
		}
		return
	}
	if check := operation.check {
		decision := dependencies.decide_permission(check)!
		if decision.mode == .confirm { return }
		outcome := if decision.mode == .allow {
			operation.auto_allow or { return error('missing auto-resolution outcome') }
		} else {
			operation.auto_deny or { return error('missing auto-resolution outcome') }
		}
		if decision.mode == .allow {
			runtime.finish_permission(task, PermissionTaskResult{ done: true })
		} else {
			runtime.finish_permission(task, PermissionTaskResult{ done: true, failure: decision.reason.clone() })
		}
		stream.resolve_authorization(mut runtime, outcome)!
	}
}
