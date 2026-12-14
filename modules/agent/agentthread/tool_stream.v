// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn new_tool_call_event_stream(mut runtime PermissionRuntime, config PermissionStreamConfig) !ToolCallEventStream {
	runtime.grant_snapshot(config.grants_id)!
	weak_generation := runtime.generation_for_weak_stream(&config)
	runtime.streams << PermissionStreamState{ config: config, weak_generation: weak_generation }
	return ToolCallEventStream{ id: u64(runtime.streams.len) }
}

// Borrow the option while resolving its weak generation. Destructuring the
// owned constructor argument would consume its thread ID before it is stored.
fn (runtime &PermissionRuntime) generation_for_weak_stream(config &PermissionStreamConfig) u64 {
	if id := config.weak_thread_id {
		for weak_owner in runtime.weak_threads {
			if weak_owner.id == id && weak_owner.alive {
				return weak_owner.generation
			}
		}
	}
	return 0
}

// Weak lookup determines wording without retaining the thread across a wait.
pub fn (stream ToolCallEventStream) is_subagent(runtime &PermissionRuntime) bool {
	state := runtime.permission_stream(stream) or { return false }
	if id := state.config.weak_thread_id {
		for weak_owner in runtime.weak_threads {
			if weak_owner.id == id {
				return weak_owner.alive && weak_owner.generation == state.weak_generation && weak_owner.is_subagent
			}
		}
	}
	return false
}

// Agent observation schedules the save; a no-op notify on a live weak thread
// is sufficient, and a dead weak entity must not be resurrected.
pub fn (stream ToolCallEventStream) persist_thread_grants(mut runtime PermissionRuntime) ! {
	state := runtime.permission_stream(stream)!
	if id := state.config.weak_thread_id {
		if runtime.weak_thread_alive(id.clone(), state.weak_generation) {
			runtime.effects << PermissionEffect{ kind: .notify_thread, weak_thread_id: id.clone(), weak_generation: state.weak_generation }
		}
	}
}

pub fn (stream ToolCallEventStream) cancelled_by_user(runtime &PermissionRuntime) !PermissionCancellation {
	runtime.permission_stream(stream)!
	return PermissionCancellation{ stream_id: stream.id }
}

pub fn (cancellation PermissionCancellation) ready(runtime &PermissionRuntime) bool {
	state := runtime.permission_stream(ToolCallEventStream{ id: cancellation.stream_id }) or { return false }
	// Sender dropped: it will never become cancelled, so the future stays pending.
	return state.cancelled
}

pub fn (stream ToolCallEventStream) was_cancelled_by_user(runtime &PermissionRuntime) bool {
	state := runtime.permission_stream(stream) or { return false }
	return state.cancelled
}

pub fn (stream ToolCallEventStream) tool_use_id(runtime &PermissionRuntime) !string {
	state := runtime.permission_stream(stream)!
	return state.config.tool_use_id.clone()
}

// Scoped ACP identity remains distinct from the raw provider tool-use identity.
pub fn (stream ToolCallEventStream) tool_call_id(runtime &PermissionRuntime) !string {
	state := runtime.permission_stream(stream)!
	return state.config.tool_call_id.clone()
}

pub fn (stream ToolCallEventStream) update_fields(mut runtime PermissionRuntime, update fn (PermissionToolCallUpdate) PermissionToolCallUpdate) ! {
	state := runtime.permission_stream(stream)!
	fields := update(PermissionToolCallUpdate{ id: state.config.tool_call_id.clone() })
	runtime.enqueue_permission_event(stream, PermissionEvent{ kind: .update_fields, event_stream_id: state.config.event_stream_id, tool_call_id: state.config.tool_call_id.clone(), update: fields }) or {}
}

pub fn (stream ToolCallEventStream) resolve_authorization(mut runtime PermissionRuntime, outcome SelectedPermissionOutcome) ! {
	state := runtime.permission_stream(stream)!
	runtime.enqueue_permission_event(stream, PermissionEvent{ kind: .resolve_authorization, event_stream_id: state.config.event_stream_id, tool_call_id: state.config.tool_call_id.clone(), outcome: outcome }) or {}
}

pub fn (stream ToolCallEventStream) update_diff(mut runtime PermissionRuntime, diff_entity_id u64) ! {
	state := runtime.permission_stream(stream)!
	// The embedding entity registry transfers a retained Diff reference through
	// this event. Its consumer releases the reference after the update is applied.
	runtime.enqueue_permission_event(stream, PermissionEvent{ kind: .update_diff, event_stream_id: state.config.event_stream_id, tool_call_id: state.config.tool_call_id.clone(), diff_entity_id: diff_entity_id }) or {}
}
