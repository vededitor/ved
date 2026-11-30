// SPDX-License-Identifier: GPL-3.0-or-later
module terminalpanel

import sync.arc

pub fn new_native(id u64, kind NativeKind, release fn (NativeKind, u64)) Native {
	return new_static_native(id, kind, release)
}

// The release function for an independent native resource must not borrow a service context.
pub fn new_static_native(id u64, kind NativeKind, release fn (NativeKind, u64)) Native {
	$if !ownership ? {
		$compile_error('terminalpanel requires V -ownership')
	}
	return Native{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release }) }
}

pub fn new_hosted_native(id u64, kind NativeKind, release fn (NativeKind, u64), service &Native) Native {
	$if !ownership ? {
		$compile_error('terminalpanel requires V -ownership')
	}
	return Native{ id: id, kind: kind, resource: arc.new(NativeResource{ id: id, kind: kind, release: release, parents: [clone_native(service)] }) }
}

pub fn clone_native(value &Native) Native {
	return Native{ id: value.id, kind: value.kind, resource: value.resource.clone() }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

@[markused]
pub fn (mut value Native) drop() { value.resource.drop() }

@[markused]
fn (mut value NativeResource) drop() { release_native_resource(mut value) }

fn release_native_resource(mut value NativeResource) {
	value.release(value.kind, value.id)
	value.parents.clear()
}

pub fn native_strong_count(value &Native) u64 { return value.resource.strong_count() }

pub fn downgrade_native(value &Native) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, resource: value.resource.downgrade() }
}

pub fn clone_weak_native(value &WeakNative) WeakNative {
	return WeakNative{ id: value.id, kind: value.kind, resource: value.resource.clone() }
}

pub fn (value &WeakNative) clone() WeakNative { return clone_weak_native(value) }

@[markused]
pub fn (mut value WeakNative) drop() { value.resource.drop() }

pub fn upgrade_native(value &WeakNative) Natives {
	if resource := value.resource.upgrade() {
		return Natives{ values: [Native{ id: value.id, kind: value.kind, resource: resource }] }
	}
	return Natives{}
}

pub fn clone_panel(value &TerminalPanel) TerminalPanel {
	return TerminalPanel{ core: value.core.clone() }
}

pub fn (value &TerminalPanel) clone() TerminalPanel { return clone_panel(value) }

pub fn downgrade_panel(value &TerminalPanel) WeakPanel {
	return WeakPanel{ core: value.core.downgrade() }
}

pub fn clone_weak_panel(value &WeakPanel) WeakPanel { return WeakPanel{ core: value.core.clone() } }

pub fn (value &WeakPanel) clone() WeakPanel { return clone_weak_panel(value) }

@[markused]
pub fn (mut value TerminalPanel) drop() { value.core.drop() }

@[markused]
pub fn (mut value WeakPanel) drop() { value.core.drop() }

pub fn upgrade_panel(value &WeakPanel) Panels {
	if core := value.core.upgrade() { return Panels{ values: [TerminalPanel{ core: core }] } }
	return Panels{}
}

@[markused]
fn (mut value PanelCore) drop() {
	lock value.storage {
		value.storage.states.clear()
	}
	value.host.owners.clear()
}

pub fn panel_snapshot(panel &TerminalPanel) PanelState {
	mut core := panel.core.get()
	rlock core.storage {
		return core.storage.states[0].clone()
	}
}

fn panel_host(panel &TerminalPanel) Host { return panel.core.get().host.clone() }

pub fn clone_task(value &Task) Task { return Task{ core: value.core.clone() } }

pub fn (value &Task) clone() Task { return clone_task(value) }

@[markused]
pub fn (mut value Task) drop() { value.core.drop() }

pub fn downgrade_task(value &Task) WeakTask { return WeakTask{ core: value.core.downgrade() } }

pub fn clone_weak_task(value &WeakTask) WeakTask { return WeakTask{ core: value.core.clone() } }

pub fn (value &WeakTask) clone() WeakTask { return clone_weak_task(value) }

@[markused]
pub fn (mut value WeakTask) drop() { value.core.drop() }

pub fn upgrade_task(value &WeakTask) Tasks {
	if core := value.core.upgrade() { return Tasks{ values: [Task{ core: core }] } }
	return Tasks{}
}

@[markused]
fn (mut value TaskCore) drop() { release_task_core(mut value) }

fn release_task_core(mut value TaskCore) {
	lock value.storage {
		for mut state in value.storage.states {
			if state.counted && state.target.len == 1 {
				queue_cancellation(&state.scheduler[0], &state.target[0], &state.host)
			}
			state.counted = false
			// Release native receivers/captures before releasing the callback context.
			state.pending.receivers.clear()
			state.pending.ready.clear()
			state.children.clear()
			state.waits.clear()
			state.provider_panel.clear()
			state.captures.clear()
			state.matches.clear()
			state.senders.clear()
			state.deliveries.clear()
			state.project.clear()
			state.factory.captures.clear()
			state.outcome.panes.clear()
			state.host.owners.clear()
		}
		value.storage.states.clear()
	}
}

pub fn task_outcome(task &Task) Outcome {
	mut core := task.core.get()
	rlock core.storage {
		return core.storage.states[0].outcome.clone()
	}
}

fn task_snapshot(task &Task) TaskState {
	mut core := task.core.get()
	rlock core.storage {
		return core.storage.states[0].clone()
	}
}

fn save_task(task &Task, state &TaskState) {
	mut core := task.core.get()
	lock core.storage {
		core.storage.states[0] = state.clone()
	}
}

fn new_task(state TaskState, mut runtime Runtime) Task {
	if runtime.schedulers.len == 0 { runtime.schedulers << new_scheduler() }
	mut owned := state.clone()
	owned.scheduler = [clone_scheduler(&runtime.schedulers[0])]
	task := Task{ core: arc.new(TaskCore{ storage: TaskStorage{ states: [owned] } }) }
	runtime.queue << downgrade_task(&task)
	return task
}

pub fn ready_task(outcome Outcome, mut runtime Runtime) Task {
	return new_task(TaskState{ kind: .ready, outcome: outcome }, mut runtime)
}

pub fn detach(task Task, mut runtime Runtime) { runtime.detached << task }

fn pending_from_reply(reply &Reply) !Pending {
	if reply.state == .pending {
		if reply.handles.len != 1 || reply.handles[0].kind != .receiver {
			return error('pending adapter reply requires one owning receiver')
		}
		return Pending{ receivers: [clone_native(&reply.handles[0])] }
	}
	return Pending{ ready: [reply.clone()] }
}

fn poll_pending(mut pending Pending, host &Host) !Reply {
	if pending.ready.len > 0 { return pending.ready.pop() }
	if pending.receivers.len != 1 { return error('missing pending task receiver') }
	return host.poll(host.context_id, &pending.receivers[0])
}

fn call(host &Host, request Request) !Reply { return host.call(host.context_id, &request) }

fn effect(host &Host, request Request) ! {
	reply := host.call(host.context_id, &request)!
	if reply.state == .failed { return error(reply.error_text) }
	if reply.state == .pending { return error('synchronous adapter returned a pending reply') }
}

fn one_native(host &Host, request Request) !Native {
	reply := host.call(host.context_id, &request)!
	if reply.state == .failed { return error(reply.error_text) }
	if reply.handles.len != 1 { return error('adapter must return one retained native owner') }
	return clone_native(&reply.handles[0])
}

fn workspace_snapshot(host &Host, workspace &WeakNative) !WorkspaceSnapshot {
	owners := upgrade_native(workspace)
	if owners.values.len != 1 { return error('failed to read workspace') }
	reply := call(host, Request{ op: .workspace_snapshot, handles: owners.values.clone() })!
	return reply.workspace.clone()
}

fn project_snapshot(host &Host, project &Native) !ProjectSnapshot {
	reply := call(host, Request{ op: .project_snapshot, handles: [clone_native(project)] })!
	return reply.project.clone()
}

fn pane_snapshot(host &Host, pane &Native) !PaneSnapshot {
	reply := call(host, Request{ op: .pane_snapshot, handles: [clone_native(pane)] })!
	return reply.pane.clone()
}

fn require_host(host &Host) ! {
	if host.owners.len == 0 {
		return error('terminal panel host requires an owning callback context')
	}
}

fn missing_release(_ NativeKind, _ u64) { panic('missing terminal panel native release adapter') }

fn missing_call(_ u64, _ &Request) !Reply {
	return error('missing terminal panel native/sibling adapter')
}

fn missing_poll(_ u64, _ &Native) !Reply {
	return error('missing terminal panel executor poll adapter')
}

fn missing_factory(_ &Host, _ &Native, _ &Factory) !Reply {
	return error('missing custom terminal factory adapter')
}

fn missing_shell_build(_ u64, _ &SpawnTask, _ &Shell, _ bool) !ShellBuild {
	return error('missing task::ShellBuilder adapter')
}

fn default_log(value string) { eprintln(value) }
