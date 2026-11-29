// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

pub fn (mut cx ThreadRuntime) allocate_id() u64 {
	id := cx.next_id
	cx.next_id++
	return id
}

pub fn (mut cx ThreadRuntime) effect(effect HostEffect) u64 {
	mut request := effect.clone()
	request.id = cx.allocate_id()
	id := request.id
	cx.effects << request
	return id
}

pub fn (mut cx ThreadRuntime) take_effects() []HostEffect {
	effects := cx.effects.clone()
	cx.effects.clear()
	return effects
}

pub fn (cx &ThreadRuntime) thread_alive(id string, generation u64) bool {
	return cx.alive_threads[id] == generation
}

pub fn (mut cx ThreadRuntime) retain_thread(id string) ! {
	if id !in cx.alive_threads { return error('thread was released') }
	cx.strong_leases[id] = cx.strong_leases[id] + 1
}

pub fn (mut cx ThreadRuntime) release_thread(id string) {
	if id !in cx.alive_threads { return }
	count := cx.strong_leases[id] - 1
	if count > 0 {
		cx.strong_leases[id] = count
		return
	}
	generation := cx.alive_threads[id]
	cx.cancel_title_tasks_for_generation(generation)
	cx.strong_leases.delete(id)
	cx.alive_threads.delete(id)
	cx.permissions.drop_weak_thread(id)
}

pub fn new_thread_event_stream(mut cx ThreadRuntime) ThreadEventStream {
	id := cx.allocate_id()
	cx.event_queues[id] = EventQueue{}
	return ThreadEventStream{ id: id }
}

fn (cx &ThreadRuntime) queue_snapshot(id u64) ?EventQueue {
	if queue := cx.event_queues[id] { return queue.clone() }
	return none
}

fn (stream ThreadEventStream) send(event ThreadEvent, mut cx ThreadRuntime) {
	mut queue := cx.queue_snapshot(stream.id) or { return }
	if queue.closed { return }
	queue.events << event
	cx.event_queues[stream.id] = queue
}

pub fn (stream ThreadEventStream) take_events(mut cx ThreadRuntime) []ThreadEvent {
	mut queue := cx.queue_snapshot(stream.id) or { return []ThreadEvent{} }
	events := queue.events.clone()
	queue.events.clear()
	cx.event_queues[stream.id] = queue
	return events
}

pub fn (stream ThreadEventStream) close(mut cx ThreadRuntime) {
	mut queue := cx.queue_snapshot(stream.id) or { return }
	queue.closed = true
	cx.event_queues[stream.id] = queue
}

pub fn (stream ThreadEventStream) send_user_message(message &UserMessage, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .user_message, user_message: message.clone() }, mut cx)
}

pub fn (stream ThreadEventStream) send_text(text string, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .agent_text, text: text }, mut cx)
}

pub fn (stream ThreadEventStream) send_thinking(text string, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .agent_thinking, text: text }, mut cx)
}

pub fn initial_tool_call(id string, tool_name string, title string, kind string, input string) ToolCallUpdate {
	return ToolCallUpdate{ tool_call_id: id, title: title, name: tool_name, kind: kind, status: .pending, raw_input: input }
}

pub fn (stream ThreadEventStream) send_tool_call(id string, tool_name string, title string, kind string, input string, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .tool_call_update, tool_update: initial_tool_call(id, tool_name, title, kind, input) }, mut cx)
}

pub fn (stream ThreadEventStream) update_tool_call_fields(tool_call_id string, update ToolCallUpdate, mut cx ThreadRuntime) {
	mut fields := update.clone()
	fields.tool_call_id = tool_call_id
	stream.send(ThreadEvent{ kind: .tool_call_update, tool_update: fields }, mut cx)
}

pub fn (stream ThreadEventStream) resolve_tool_call_authorization(tool_call_id string, outcome SelectedPermissionOutcome, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .authorization_resolved, tool_call_id: tool_call_id, outcome: outcome }, mut cx)
}

pub fn (stream ThreadEventStream) send_retry(status RetryStatus, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .retry, retry: status }, mut cx)
}

pub fn (stream ThreadEventStream) send_context_compaction(id string, status CompactionStatus, mut cx ThreadRuntime) {
	if status == .in_progress {
		mut queue := cx.queue_snapshot(stream.id) or { return }
		queue.active_compaction = id.clone()
		cx.event_queues[stream.id] = queue
	}
	stream.send(ThreadEvent{ kind: .context_compaction, compaction_id: id, compaction_status: status }, mut cx)
}

pub fn (stream ThreadEventStream) send_context_compaction_update(id string, summary_delta string, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .context_compaction_update, compaction_id: id, text: summary_delta }, mut cx)
}

pub fn (stream ThreadEventStream) update_context_compaction_status(id string, status CompactionStatus, mut cx ThreadRuntime) {
	if status != .in_progress {
		mut queue := cx.queue_snapshot(stream.id) or { return }
		if active := queue.active_compaction {
			if active == id { queue.active_compaction = none }
		}
		cx.event_queues[stream.id] = queue
	}
	stream.send(ThreadEvent{ kind: .context_compaction_update, compaction_id: id, compaction_status: status }, mut cx)
}

pub fn (stream ThreadEventStream) send_stop(reason StopReason, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .stop, stop_reason: reason }, mut cx)
}

pub fn (stream ThreadEventStream) send_canceled(mut cx ThreadRuntime) {
	mut queue := cx.queue_snapshot(stream.id) or { return }
	compaction_id := queue.active_compaction
	queue.active_compaction = none
	cx.event_queues[stream.id] = queue
	if id := compaction_id { stream.update_context_compaction_status(id, .canceled, mut cx) }
	stream.send_stop(.cancelled, mut cx)
}

pub fn (stream ThreadEventStream) send_error(failure string, mut cx ThreadRuntime) {
	stream.send(ThreadEvent{ kind: .error, text: failure }, mut cx)
}

pub fn scoped_tool_call_id(message_ix int, tool_use_id string) string {
	return '${message_ix}:${tool_use_id}'
}

pub fn (mut cx ThreadRuntime) bridge_permission_events() {
	for event in cx.permissions.take_events() {
		ThreadEventStream{ id: event.event_stream_id }.send(ThreadEvent{ kind: .permission, permission: event.clone() }, mut cx)
	}
	for effect in cx.permissions.take_effects() {
		match effect.kind {
			.log_error { cx.errors << effect.message.clone() }
			.notify_thread {
				if effect.weak_thread_id in cx.alive_threads {
					cx.effect(HostEffect{ kind: .persist_thread, thread_id: effect.weak_thread_id.clone() })
				}
			}
			.settings_update {
				cx.effect(HostEffect{ kind: .write_settings, permission_settings: effect.settings.clone() })
			}
		}
	}
}
