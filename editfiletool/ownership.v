// SPDX-License-Identifier: GPL-3.0-or-later
module editfiletool

import sync.arc

pub fn new_native(id u64, kind NativeKind, release fn (u64)) Native {
	$if !ownership ? {
		$compile_error('editfiletool requires V -ownership')
	}
	return Native{ id: id, kind: kind, owner: arc.new(NativeResource{ id: id, release: release }) }
}

@[markused]
fn (mut value NativeResource) drop() { release_native(mut value) }

fn release_native(mut value NativeResource) { value.release(value.id) }

@[markused]
pub fn (mut value Native) drop() { drop_native(mut value) }

fn drop_native(mut value Native) {
	value.owner.drop()
	value.parents.clear()
}

@[markused]
pub fn (mut value WeakNative) drop() { drop_weak(mut value) }

fn drop_weak(mut value WeakNative) {
	value.owner.drop()
	value.parents.clear()
}

pub fn native_count(value &Native) u64 { return value.owner.strong_count() }

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, owner: value.owner.downgrade(), parents: value.parents.clone() }
}

pub fn upgrade_native(value &WeakNative) Natives {
	if owner := value.owner.upgrade() {
		return Natives{ values: [Native{ id: value.id, kind: value.kind, owner: owner, parents: value.parents.clone() }] }
	}
	return Natives{}
}

pub fn retain_native(value &Native, host &Host) Native {
	mut parents := value.parents.clone()
	parents << host.owners.clone()
	return Native{ id: value.id, kind: value.kind, owner: value.owner.clone(), parents: parents.clone() }
}

pub fn retain_weak(value &WeakNative, host &Host) WeakNative {
	mut parents := value.parents.clone()
	parents << host.owners.clone()
	return WeakNative{ id: value.id, kind: value.kind, owner: value.owner.clone(), parents: parents.clone() }
}

pub fn validate_host(host &Host) ! {
	if !host.static_context && host.owners.len == 0 {
		return error('Host requires an owned callback context or explicit static_context')
	}
}

pub fn new_tool(project Native, thread_target WeakNative, action_log Native, language_registry Native, host Host) !Tool {
	validate_host(&host)!
	if project.kind != .project || thread_target.kind != .thread || action_log.kind != .action_log || language_registry.kind != .language_registry {
		return error('invalid native kind in EditSessionContext constructor')
	}
	return Tool{ context: arc.new(Context{ project: [retain_native(&project, &host)], thread: [retain_weak(&thread_target, &host)], action_log: [retain_native(&action_log, &host)], language_registry: [retain_native(&language_registry, &host)], host: host.clone() }) }
}

@[markused]
fn (mut value Context) drop() { drop_context(mut value) }

fn drop_context(mut value Context) {
	value.project.clear()
	value.thread.clear()
	value.action_log.clear()
	value.language_registry.clear()
	value.host.owners.clear()
}

pub fn context_snapshot(tool &Tool) ContextSnapshot {
	context := tool.context.get()
	return ContextSnapshot{ project: context.project.clone(), thread: context.thread.clone(), action_log: context.action_log.clone(), language_registry: context.language_registry.clone() }
}

pub fn tool_count(tool &Tool) u64 { return tool.context.strong_count() }

pub fn new_shared_text(text string) SharedText {
	return SharedText{ owner: arc.new(TextStorage{ value: text.clone() }) }
}

pub fn shared_text(value &SharedText) string { return value.owner.get().value.clone() }

pub fn shared_text_count(value &SharedText) u64 { return value.owner.strong_count() }

@[markused]
pub fn (mut task Task) drop() { drop_task(mut task) }

fn drop_task(mut task Task) {
	// Receivers and sessions release while every callback context is still owned.
	task.receivers.clear()
	task.requests.clear()
	task.sessions.clear()
	task.input_streams.clear()
	task.event_streams.clear()
	task.last_path = Text{}
	task.partial = PartialInput{}
	task.full = Input{}
	task.error = ''
	task.tools.clear()
}

fn missing_request(_ u64, request &Request) !Reply {
	return error('missing edit-file native/sibling adapter: ${request.op}')
}

fn missing_poll(_ u64, _ &Native) !Reply {
	return error('missing edit-file native receiver poll adapter')
}

fn retain_reply(reply &Reply, host &Host) Reply {
	mut handles := []Native{}
	for handle in reply.handles { handles << retain_native(&handle, host) }
	return Reply{ state: reply.state, payload: reply.payload, text: reply.text.clone(), input: reply.input.clone(), handles: handles.clone(), output: reply.output.clone(), output_ok: reply.output_ok }
}

fn call(host &Host, request &Request) !Reply {
	reply := host.request(host.context_id, request)!
	return retain_reply(&reply, host)
}

pub fn consume_native(value Native) { _ = value.id }

pub fn consume_tool(value Tool) { _ = value.context.strong_count() }

pub fn consume_task(value Task) { _ = value.phase }

pub fn consume_input(value Input) { _ = value.edits.len }

pub fn snapshot(task &Task) TaskSnapshot {
	return TaskSnapshot{ phase: task.phase.str(), has_session: task.sessions.len > 0, last_path: task.last_path.clone(), completed: task.completed, error: task.error.clone(), pending: task.receivers.len > 0 }
}
