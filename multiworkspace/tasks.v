// SPDX-License-Identifier: GPL-3.0-or-later
// Explicit cooperative continuations preserve each source await and capture.
module multiworkspace

import sync.arc

pub enum TaskKind {
	ready
	native
	serialize
	write_state
	close_window
	remove
	open_group
	find_local
	find_remote
	open_enabled
	open_disabled
}

pub struct Query implements Owned, IClone, Drop {
pub mut:
	native Native
	reply  []PollReply
}

pub struct FindRequest implements Owned, IClone, Drop {
pub mut:
	paths            PathList
	host             []RemoteOptions
	provisional      []ProjectGroupKey
	connect_remote   []Native
	init             []Native
	open_mode        OpenMode
	source_workspace []WeakNative
}

pub struct Task implements Owned, IClone, Drop {
pub mut:
	kind             TaskKind
	host             arc.Arc[Backend]
	owner            []WeakMultiWorkspace
	window_id        u64
	phase            int
	index            int
	completed        bool
	error_message    string
	result_flag      bool
	result_workspace []Native
	queries          []Query
	children         []Task
	workspaces       []Native
	original         []Native
	objects          []Native
	app_state        []Native
	fs               []Native
	project          []Native
	paths            []Path
	effective        PathList
	request          FindRequest
	original_key     []ProjectGroupKey
	neighbors        []ProjectGroupKey
	adjacent         []ProjectGroupKey
	reopen           []ProjectGroupKey
	serialization    []SerializedState
	intent           RemovalIntent
	open_mode        OpenMode
	window_valid     bool
	reuse            bool
	join_count       int
}

fn task_for(value &MultiWorkspace, kind TaskKind) Task {
	return Task{ kind: kind, host: value.session().host.clone(), owner: [value.downgrade()], window_id: value.session().window_id }
}

fn ready_task(flag bool, workspace &[]Native) Task {
	return Task{ host: backend(Backend{}), kind: .ready, completed: true, result_flag: flag, result_workspace: workspace.clone() }
}

fn native_task(host &arc.Arc[Backend], query &Native) Task {
	return Task{ kind: .native, host: host.clone(), queries: [Query{ native: query.clone() }] }
}

fn (task &Task) session_owner() !MultiWorkspace {
	if task.owner.len == 0 { return error('multi-workspace task has no owner') }
	return task.owner[0].upgrade() or { return error('MultiWorkspace was released') }
}

fn (mut task Task) add_query(query Native) {
	mut incoming := query
	defer { incoming.drop() }
	task.queries << Query{ native: incoming.clone() }
}

fn (mut task Task) query(index int) !PollReply {
	if index < 0 || index >= task.queries.len { return error('missing asynchronous query') }
	if task.queries[index].reply.len > 0 { return task.queries[index].reply[0].clone() }
	mut result := task.host.get().poll(task.host.get().resource.resource(), &task.queries[index].native)!
	defer { result.drop() }
	if result.status != .pending { task.queries[index].reply = [result.clone()] }
	return result.clone()
}

fn (mut task Task) join_queries(count int, propagate_errors bool) !bool {
	mut ready := true
	for i in 0 .. count {
		mut reply := task.query(i)!
		defer { reply.drop() }
		if reply.status == .pending { ready = false }
	}
	if !ready { return false }
	if propagate_errors {
		for i in 0 .. count {
			if task.queries[i].reply[0].status == .failed {
				return error(task.queries[i].reply[0].error_message.clone())
			}
		}
	}
	return true
}

fn require_query(reply &PollReply) ! {
	if reply.status == .failed { return error(reply.error_message.clone()) }
}

fn one_result(reply &PollReply) !Native {
	if reply.native.len == 0 {
		return error('asynchronous adapter returned no workspace or native resource')
	}
	return reply.native[0].clone()
}

pub fn (mut task Task) poll() !bool {
	if task.completed {
		if task.error_message.len > 0 { return error(task.error_message.clone()) }
		return true
	}
	ready := task.advance() or {
		message := err.msg().clone()
		task.error_message = message.clone()
		task.completed = true
		task.clear_inputs()
		return error(message)
	}
	if ready {
		task.completed = true
		task.clear_inputs()
	}
	return ready
}

pub fn (task &Task) workspace_result() !NativeList {
	if !task.completed { return error('task is not ready') }
	if task.error_message.len > 0 { return error(task.error_message.clone()) }
	return NativeList{ values: task.result_workspace.clone() }
}

pub fn (task &Task) bool_result() !bool {
	if !task.completed { return error('task is not ready') }
	if task.error_message.len > 0 { return error(task.error_message.clone()) }
	return task.result_flag
}

fn (mut task Task) advance() !bool {
	return match task.kind {
		.ready { true }
		.native { task.poll_native()! }
		.serialize { task.poll_serialize()! }
		.write_state { task.poll_write_state()! }
		.close_window { task.poll_close_window()! }
		.remove { task.poll_remove()! }
		.open_group { task.poll_open_group()! }
		.find_local { task.poll_find_local()! }
		.find_remote { task.poll_find_remote()! }
		.open_enabled { task.poll_open_enabled()! }
		.open_disabled { task.poll_open_disabled()! }
	}
}

fn (mut task Task) poll_native() !bool {
	mut reply := task.query(0)!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	require_query(&reply)!
	task.result_flag = reply.flag
	task.result_workspace = reply.native.clone()
	return true
}

fn (mut task Task) poll_serialize() !bool {
	if task.phase == 0 {
		if task.owner.len == 0 { return true }
		mut owner := task.owner[0].upgrade() or { return true }
		defer { owner.drop() }
		task.children = [owner.serialize_now()!]
		task.phase = 1
	}
	return task.children[0].poll()!
}

fn (mut task Task) poll_write_state() !bool {
	if task.phase == 0 {
		task.add_query(task.host.get().one_native(Call{ kind: .write_multi_workspace_state, objects: task.objects.clone(), serialization: task.serialization.clone(), window_id: task.window_id })!)
		task.phase = 1
	}
	mut reply := task.query(0)!
	defer { reply.drop() }
	if reply.status == .pending { return false }
	require_query(&reply)!
	return true
}

pub fn (value &MultiWorkspace) close_window() ! {
	if !value.host().flag(Call{ kind: .window_is_multi_workspace, window_id: value.session().window_id })! {
		value.host().perform(Call{ kind: .log_error, text: 'cannot close a window whose root is not a MultiWorkspace' })!
		return
	}
	value.host().detached(task_for(value, .close_window), true)!
}

fn (mut task Task) poll_close_window() !bool {
	if task.phase == 0 {
		mut preparation := task.host.get().one_native(Call{ kind: .prepare_window_close, close_intent: .close_window, window_id: task.window_id }) or { return error('preparing the window to close: ${err.msg()}') }
		defer { preparation.drop() }
		task.add_query(preparation.clone())
		task.phase = 1
	}
	if task.phase == 1 {
		mut prepared := task.query(0)!
		defer { prepared.drop() }
		if prepared.status == .pending { return false }
		if prepared.status == .failed {
			return error('preparing the window to close: ${prepared.error_message}')
		}
		if !prepared.flag { return true }
		task.add_query(task.host.get().one_native(Call{ kind: .flush_windows_serialization, window_id: task.window_id })!)
		task.phase = 2
	}
	mut flushed := task.query(1)!
	defer { flushed.drop() }
	if flushed.status == .pending { return false }
	require_query(&flushed)!
	task.host.get().perform(Call{ kind: .window_remove, window_id: task.window_id }) or { return error('removing the closed window: ${err.msg()}') }
	return true
}
