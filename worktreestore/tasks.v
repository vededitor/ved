// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

pub struct Output implements Owned, IClone {
pub:
	id            u64
	worktrees     []Worktree
	entries       []Entry
	relative_path string
	excluded_path []string
	protocol      []ProtocolReply
}

struct TaskState implements Owned {
mut:
	ready    bool
	output   Output
	failures []SharedError
}

pub struct Task implements Owned, IClone, Drop {
	cell SharedCell[TaskState]
}

pub struct TaskPoll implements Owned {
pub:
	pending bool
pub mut:
	output Output
}

fn pending_task() Task { return Task{ cell: shared_cell(TaskState{}) } }

fn ready_task(value Output) Task {
	return Task{ cell: shared_cell(TaskState{ ready: true, output: value }) }
}

fn failed_task(failure IError) Task {
	return Task{ cell: shared_cell(TaskState{ ready: true, failures: [shared_error(failure)] }) }
}

pub fn (value &Task) clone() Task { return Task{ cell: value.cell.clone() } }

@[markused]
pub fn (mut value Task) drop() { value.cell.drop() }

pub fn (value &Task) poll() !TaskPoll {
	mut guard := read_recover(&value.cell)
	if !guard.get().ready {
		guard.drop()
		return TaskPoll{ pending: true }
	}
	if guard.get().failures.len > 0 {
		failure := guard.get().failures[0].clone()
		guard.drop()
		return failure
	}
	mut outputs := [guard.get().output.clone()]
	guard.drop()
	output := outputs.pop()
	outputs = []Output{}
	return TaskPoll{ output: output }
}

fn (value &Task) complete(output Output) {
	mut guard := write_recover(&value.cell)
	mut state := unsafe { guard.get() }
	if !state.ready {
		state.ready = true
		state.output = output
	} else {
		drop_owned(output)
	}
	guard.drop()
}

fn (value &Task) fail(failure IError) {
	mut guard := write_recover(&value.cell)
	mut state := unsafe { guard.get() }
	if !state.ready {
		state.ready = true
		state.failures = [shared_error(failure)]
	} else {
		drop_owned(failure)
	}
	guard.drop()
}

pub enum JobKind {
	allocate
	create_local
	create_remote
	copy
	rename
	scan
	send_updates
	protocol
}

pub struct JobRequest implements Owned {
	kind            JobKind
	path            string
	key             string
	old_path        string
	new_path        string
	old_entry       Entry
	destination     ProjectPath
	id              u64
	project_id      u64
	scan_id         u64
	style           PathStyle
	visible         bool
	scanning        bool
	allocate_remote bool
	root_entry      bool
	case_sensitive  bool = true
	collab          bool
	remote          bool
	metadata        []WorktreeMetadata
	protocol        []ProtocolRequest
	tree_call       TreeCallKind
}

pub struct Job implements Owned, Drop {
	kind JobKind
mut:
	api             Api
	completion      []Task
	stores          []WeakStore
	resources       []Resource
	counters        []WorktreeIdCounter
	trees           []Worktree
	retained_stores []WorktreeStore
	dependencies    []Task
	request         JobRequest
	finished        bool
}

@[markused]
pub fn (mut job Job) drop() {
	if !job.finished {
		job.finished = true
		if job.completion.len > 0 { job.completion[0].fail(error('task canceled')) }
		if job.kind in [.create_local, .create_remote] { job.finish_loading(false, &[]Worktree{}) }
	}
	for job.completion.len > 0 {
		mut value := job.completion.pop()
		value.drop()
	}
	job.completion = []Task{}
	for job.stores.len > 0 {
		mut value := job.stores.pop()
		value.drop()
	}
	job.stores = []WeakStore{}
	for job.resources.len > 0 {
		mut value := job.resources.pop()
		value.drop()
	}
	job.resources = []Resource{}
	for job.counters.len > 0 {
		mut value := job.counters.pop()
		value.drop()
	}
	job.counters = []WorktreeIdCounter{}
	for job.trees.len > 0 {
		mut value := job.trees.pop()
		value.drop()
	}
	job.trees = []Worktree{}
	for job.retained_stores.len > 0 {
		mut value := job.retained_stores.pop()
		value.drop()
	}
	job.retained_stores = []WorktreeStore{}
	for job.dependencies.len > 0 {
		mut value := job.dependencies.pop()
		value.drop()
	}
	job.dependencies = []Task{}
	job.request = JobRequest{}
	job.api.drop()
}

pub fn (mut job Job) run() bool {
	if job.finished { return true }
	for i in 0 .. job.dependencies.len {
		poll := job.dependencies[i].poll() or {
			drop_owned(err)
			continue
		}
		pending := poll.pending
		drop_owned(poll)
		if pending { return false }
	}
	mut errors := []IError{}
	result := job.execute() or {
		errors << err
		Output{}
	}
	job.finished = true
	if job.kind in [.create_local, .create_remote] {
		job.finish_loading(errors.len == 0, &result.worktrees)
	}
	if job.completion.len > 0 {
		if errors.len > 0 {
			job.completion[0].fail(errors.pop())
			drop_owned(result)
		} else {
			job.completion[0].complete(result)
		}
	} else {
		if errors.len > 0 { log_error(&job.api, errors.pop()) }
		drop_owned(result)
	}
	return true
}

fn (job &Job) finish_loading(success bool, trees &[]Worktree) {
	if job.stores.len == 0 { return }
	mut store := job.stores[0].upgrade() or { return }
	mut guard := write_recover(store.state())
	mut state := unsafe { guard.get() }
	state.loading.delete(job.request.key)
	scanning := state.scanning_enabled
	guard.drop()
	if !job.request.visible || !scanning || !success { store.update_initial_scan_state() }
	if success && !job.request.collab && trees.len > 0 {
		mut snapshot := (*trees)[0].snapshot()
		id := snapshot.borrow().id
		snapshot.drop()
		effect(&job.api, Call{ kind: .can_trust, id: id, stores: [store.clone()] })
		if scanning && job.request.visible { store.observe_worktree_scan_completion(&(*trees)[0]) }
	}
	store.drop()
}

fn (job &Job) execute() !Output {
	match job.kind {
		.allocate {
			reply := invoke(&job.api, Call{ kind: .allocate_worktree_id, project_id: remote_server_project_id, resources: [job.resources[0].clone()] })!
			return Output{ id: reply.id }
		}
		.create_local { return job.execute_create_local() }
		.create_remote { return job.execute_create_remote() }
		.copy { return job.execute_copy() }
		.rename { return job.execute_rename() }
		.scan {
			reply := tree_invoke(&job.trees[0], TreeCall{ kind: .wait_snapshot, scan_id: 1 }) or {
				drop_owned(err)
				TreeReply{}
			}
			drop_owned(reply)
			if mut store := job.stores[0].upgrade() {
				store.update_initial_scan_state()
				store.drop()
			}
			return Output{}
		}
		.send_updates {
			if job.request.collab {
				reply := invoke(&job.api, Call{ kind: .request_project_update, project_id: job.request.project_id, resources: [job.resources[0].clone()], metadata: job.request.metadata.clone() })!
				drop_owned(reply)
			}
			mut store := job.stores[0].upgrade() or { return error('Dropped worktree store') }
			mut trees := store.worktrees()
			trees.reverse_in_place()
			for trees.len > 0 {
				mut tree := trees.pop()
				tree.borrow().observe_updates(UpdateSink{ api: job.api.clone(), client: job.resources[0].clone(), project_id: job.request.project_id })
				store.api().borrow().emit(StoreEvent{ kind: .update_sent, worktrees: [tree.clone()] })
				tree.drop()
			}
			store.drop()
			return Output{}
		}
		.protocol { return job.execute_protocol() }
	}
}

fn (job &Job) execute_create_local() !Output {
	mut id := job.request.id
	if job.request.allocate_remote {
		reply := invoke(&job.api, Call{ kind: .allocate_worktree_id, project_id: remote_server_project_id, resources: [job.resources[1].clone()] })!
		id = reply.id
	}
	mut store := job.stores[0].upgrade() or { return error('Dropped worktree store') }
	// Resolve imported trust/casing work before the imported constructor can scan.
	effect(&job.api, Call{ kind: .resolve_trusted_path_casing, text: job.request.path.clone(), resources: [job.resources[0].clone()], stores: [store.clone()] })
	store.drop()
	mut reply := invoke(&job.api, Call{ kind: .new_local_worktree, text: job.request.path.clone(), id: id, visible: job.request.visible, scanning: job.request.scanning, resources: [job.resources[0].clone()], counters: [job.counters[0].clone()] })!
	if reply.worktrees.len == 0 { return error('native local constructor returned no worktree') }
	mut tree := reply.worktrees.pop()
	mut owner := job.stores[0].upgrade() or {
		tree.drop()
		return error('Dropped worktree store')
	}
	owner.add(&tree)
	owner.drop()
	if job.request.visible {
		effect(&job.api, Call{ kind: .add_recent_document, text: job.request.path.clone() })
	}
	return Output{ worktrees: [tree] }
}

fn (job &Job) execute_create_remote() !Output {
	if job.request.collab { return error('cannot create worktrees via collab') }
	mut owner := job.stores[0].upgrade() or { return error('Dropped worktree store') }
	defer { owner.drop() }
	mut path := job.request.path.clone()
	if path.starts_with('/~') { path = path[1..] }
	if path.len == 0 { path = '~/' }
	mut reply := invoke(&job.api, Call{ kind: .rpc_add, project_id: remote_server_project_id, text: path, style: job.request.style, visible: job.request.visible, resources: [job.resources[0].clone()] })!
	if reply.metadata.len == 0 {
		owner.drop()
		return error('native add-worktree response missing metadata')
	}
	remote_meta := reply.metadata.pop()
	if existing := owner.worktree_for_id(remote_meta.id) {
		owner.drop()
		return Output{ worktrees: [existing] }
	}
	name := path_call(&job.api, Call{ kind: .file_name, text: remote_meta.abs_path.clone(), style: job.request.style }) or { remote_meta.abs_path.clone() }
	effect(&job.api, Call{ kind: .clear_local_settings, id: remote_meta.id })
	metadata := WorktreeMetadata{ id: remote_meta.id, root_name: name, visible: job.request.visible, abs_path: remote_meta.abs_path.clone(), root_repo_common_dir: remote_meta.root_repo_common_dir.clone(), root_repo_is_linked_worktree: remote_meta.root_repo_is_linked_worktree }
	mut created := invoke(&job.api, Call{ kind: .new_remote_worktree, project_id: remote_server_project_id, remote_server_replica: true, style: job.request.style, metadata: [metadata], resources: [job.resources[0].clone()] })!
	if created.worktrees.len == 0 {
		owner.drop()
		return error('native remote constructor returned no worktree')
	}
	tree := created.worktrees.pop()
	owner.add(&tree)
	owner.drop()
	return Output{ worktrees: [tree] }
}
