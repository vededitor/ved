// SPDX-License-Identifier: GPL-3.0-or-later
module terminaltool

import sync.arc

pub fn new_native(id u64, kind NativeKind, release fn (u64)) Native {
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

pub fn validate_host(host &Host) ! {
	if !host.static_context && host.owners.len == 0 {
		return error('Host requires owned callback context or explicit static_context')
	}
}

pub fn new_terminal_tool(project Native, environment Native, host Host) !Tool {
	return new_tool(project, environment, host, false)
}

pub fn new_sandboxed_terminal_tool(project Native, environment Native, host Host) !Tool {
	return new_tool(project, environment, host, true)
}

fn new_tool(project Native, environment Native, host Host, sandboxed bool) !Tool {
	validate_host(&host)!
	if project.kind != .project || environment.kind != .environment {
		return error('invalid terminal-tool native constructor handles')
	}
	return Tool{ sandboxed: sandboxed, context: arc.new(Context{ project: [retain_native(&project, &host)], environment: [retain_native(&environment, &host)], host: host.clone() }) }
}

@[markused]
fn (mut value Context) drop() { drop_context(mut value) }

fn drop_context(mut value Context) {
	value.project.clear()
	value.environment.clear()
	value.host.owners.clear()
}

pub fn tool_count(tool &Tool) u64 { return tool.context.strong_count() }

@[markused]
pub fn (mut task Task) drop() { drop_task(mut task) }

fn release_task_native(mut task Task) {
	// Release native future/terminal children before the services they call.
	task.receivers.clear()
	task.pending_calls.clear()
	task.wait_handle.clear()
	task.terminal.clear()
	task.permissions.clear()
	task.input_stream.clear()
	task.event_stream.clear()
	task.tools.clear()
}

fn missing_request(_ u64, request &Call) !Reply {
	return error('missing terminal-tool native/sibling adapter: ${request.op}')
}

fn missing_poll(_ u64, _ &Native) !Reply {
	return error('missing terminal-tool future poll adapter')
}

fn missing_parse_host(_ u64, _ &string) !HostPattern {
	return error('missing http_proxy::HostPattern::parse adapter')
}

fn missing_is_dir(_ u64, _ &string) !bool {
	return error('missing std::path::Path::is_dir adapter')
}

fn missing_canonicalize(_ u64, _ &string) !string {
	return error('missing sandbox::resolve_canonical adapter')
}

fn missing_warn(_ u64, _ &string) { panic('missing log::warn adapter') }

fn missing_debug_string(_ u64, _ &string) string { panic('missing Rust string Debug adapter') }

fn retained_reply(reply &Reply, host &Host) Reply {
	mut handles := []Native{}
	for handle in reply.handles { handles << retain_native(&handle, host) }
	return Reply{
		error_payload:          reply.error_payload.clone()
		state:                  reply.state
		error:                  reply.error.clone()
		pretty_error:           reply.pretty_error.clone()
		docs_section:           reply.docs_section.clone()
		input:                  reply.input.clone()
		sandboxed_input:        reply.sandboxed_input.clone()
		project:                reply.project.clone()
		handles:                handles.clone()
		request:                reply.request.clone()
		unsandboxed_for_thread: reply.unsandboxed_for_thread
		fallback_for_thread:    reply.fallback_for_thread
		writable_paths:         reply.writable_paths.clone()
		protected_paths:        reply.protected_paths.clone()
		decision:               reply.decision
		winner:                 reply.winner
		text:                   reply.text.clone()
		flag:                   reply.flag
		output:                 reply.output.clone()
	}
}

pub fn consume_native(value Native) { _ = value.id }

pub fn consume_tool(value Tool) { _ = value.sandboxed }

pub fn consume_task(value Task) { _ = value.phase }

fn clear_task_data(mut task Task) {
	task.input = TerminalRequest{}
	task.project = ProjectSnapshot{}
	task.cwd = Text{}
	task.request = SandboxRequest{}
	task.effective = SandboxRequest{}
	task.wrap = SandboxWrap{}
	task.note = SandboxNote{}
	task.probe_error = ''
	task.docs_section = ''
	task.terminal_id = ''
	task.probe_error_payload = ''
}

fn drop_task(mut task Task) {
	release_task_native(mut task)
	clear_task_data(mut task)
	task.result = ''
}
