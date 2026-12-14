// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

import sync.arc

pub enum RequestKind {
	none
	edit_ref
	load_commit_template
	load_blob_content
	load_commit
	set_index_text
	remote_urls
	diff_tree
	revparse_batch
	load_revisions
	show
	reset
	checkout_files
	merge_message
	status
	stash_entries
	branches
	worktrees
	worktree_created_at
	create_worktree
	remove_worktree
	rename_worktree
	checkout_branch_in_worktree
	change_branch
	create_branch
	rename_branch
	delete_branch
	blame
	blame_at_revision
	stage_paths
	unstage_paths
	commit
	run_hook
	fetch
	get_all_remotes
	check_for_pushed_commit
	diff
	diff_stat
	create_archive_checkpoint
	restore_archive_checkpoint
	default_branch
	create_remote
	remove_remote
	initial_graph_data
	search_commits
	file_history_changed_files
	repair_worktrees
}

pub struct WorkingFile implements IClone {
pub:
	content []u8
	ignored bool
}

pub struct Request implements IClone {
pub mut:
	kind           RequestKind
	write          bool
	name           string
	text           string
	paths          []string
	optional_text  Text
	content        Bytes
	oid            Oid
	force          bool
	flag           bool
	ref_edit       RefEdit
	reset_mode     ResetMode
	diff_tree      DiffTreeType
	diff_stat      DiffStatType
	target         CreateWorktreeTarget
	commit_options CommitOptions
	fetch_options  FetchOptions
	search         SearchCommitArgs
	working        map[string]WorkingFile
}

// A single concrete future output keeps the trait's heterogeneous operations
// typed without erasing owned values into pointers. Each method documents its
// corresponding field through its operation name.
pub struct Reply implements IClone {
pub mut:
	text            Text
	bytes           Bytes
	texts           []Text
	byte_values     []Bytes
	strings         map[string]string
	commit_template []GitCommitTemplate
	commit_details  CommitDetails
	commit_diff     CommitDiff
	tree_diff       map[string]TreeDiffStatus
	status          []StatusEntry
	stash           GitStash
	branches        BranchesScanResult
	worktrees       []Worktree
	time            OptionalTime
	blame           Blame
	remote_output   RemoteCommandOutput
	remotes         []Remote
	diff_stats      []DiffStatEntry
	checkpoint      Checkpoint
	file_history    []FileHistoryChangedFileSets
	graph           []arc.Arc[InitialGraphCommitData]
	matching_shas   []Oid
}

pub struct TaskPoll {
pub:
	pending bool
pub mut:
	value Reply
}

pub struct Task implements Owned, Drop {
mut:
	repos        []FakeGitRepository
	request      Request
	needs_delay  bool
	started      bool
	prepared     bool
	delays       []arc.Arc[NativeLease]
	waiters      []WaiterGuard
	senders      []arc.Arc[NativeLease]
	buffer       []Reply
	ready_errors []IError
	stream_index int
	complete     bool
}

pub fn (repo &FakeGitRepository) with_state_async(write bool, request Request) Task {
	mut owned := request
	owned.write = write
	return Task{ repos: [repo.clone()], request: owned, needs_delay: true }
}

fn (repo &FakeGitRepository) task(request Request, delay bool) Task {
	return Task{ repos: [repo.clone()], request: request, needs_delay: delay }
}

fn (mut task Task) finish(value Reply) TaskPoll {
	task.drop()
	return TaskPoll{ value: value }
}

@[markused]
pub fn (mut task Task) drop() {
	task.complete = true
	for task.waiters.len > 0 {
		mut waiter := task.waiters.pop()
		waiter.drop()
	}
	task.waiters = []WaiterGuard{}
	for task.delays.len > 0 {
		mut lease := task.delays.pop()
		lease.drop()
	}
	task.delays = []arc.Arc[NativeLease]{}
	for task.senders.len > 0 {
		mut lease := task.senders.pop()
		lease.drop()
	}
	task.senders = []arc.Arc[NativeLease]{}
	for task.repos.len > 0 {
		mut repo := task.repos.pop()
		repo.drop()
	}
	task.repos = []FakeGitRepository{}
	task.request = Request{}
	task.buffer = []Reply{}
	for task.ready_errors.len > 0 {
		stored_error := task.ready_errors.pop()
		drop_owned(stored_error)
	}
	task.ready_errors = []IError{}
}

pub fn (mut task Task) poll() !TaskPoll {
	if task.complete { return error('future was already completed or canceled') }
	if task.ready_errors.len > 0 {
		stored_error := task.ready_errors.pop()
		task.drop()
		return stored_error
	}
	if task.request.kind == .status && task.buffer.len == 1 {
		value := task.buffer.pop()
		return task.finish(value)
	}
	if !task.prepared {
		task.prepared = true
		if task.request.kind == .stage_paths {
			task.request.working = task.repos[0].stage_files(&task.request.paths)
		}
		if task.request.kind == .restore_archive_checkpoint {
			_ := parse_oid(&task.request.text) or {
				drop_owned(err)
				task.drop()
				return error('failed to parse unstaged SHA as Oid')
			}
		}
	}
	if task.needs_delay {
		if !task.started {
			id := task.repos[0].host().begin_delay() or {
				task.drop()
				return err
			}
			task.delays << own_native(&task.repos[0].fs.runtime, .delay, id)
			task.started = true
		}
		ready := task.repos[0].host().poll_delay(task.delays[0].get().id) or {
			task.drop()
			return err
		}
		if !ready { return TaskPoll{ pending: true } }
		mut lease := task.delays.pop()
		lease.drop()
		task.delays = []arc.Arc[NativeLease]{}
		task.needs_delay = false
	}
	if task.request.kind == .load_blob_content {
		if task.buffer.len == 0 {
			task.prepare_blob() or {
				task.drop()
				return err
			}
		}
		if task.waiters.len > 0 && !task.waiters[0].ready() { return TaskPoll{ pending: true } }
		mut result := task.buffer.pop()
		if !result.bytes.present {
			task.drop()
			return error('oid does not exist')
		}
		return task.finish(result)
	}
	if task.request.kind in [.initial_graph_data, .search_commits] {
		return task.poll_stream()
	}
	mut value := task.repos[0].execute(&task.request) or {
		if task.request.kind == .remote_urls {
			drop_owned(err)
			return task.finish(Reply{})
		}
		task.drop()
		return err
	}
	return task.finish(value)
}

fn (mut task Task) prepare_blob() ! {
	task.repos[0].host().git_state_access(&task.repos[0].paths.dot_git_path, false)!
	mut guard := task.repos[0].fs.states.lock()
	defer { guard.drop() }
	if task.repos[0].paths.dot_git_path !in guard.get().states {
		return error('no git state at ${task.repos[0].paths.dot_git_path}')
	}
	state := unsafe { &guard.get().states[task.repos[0].paths.dot_git_path] }
	key := task.request.oid.str()
	bytes := if key in state.oids { some_bytes(state.oids[key].clone()) } else { Bytes{} }
	if state.blob_read_gate.len > 0 {
		task.waiters << state.blob_read_gate[0].wait(task.request.oid)
	}
	task.buffer << Reply{ bytes: bytes }
}

fn (mut task Task) poll_stream() !TaskPoll {
	if task.buffer.len == 0 {
		value := task.repos[0].execute_state(&task.request) or {
			task.drop()
			return err
		}
		task.buffer << value
	}
	if task.senders.len != 1 {
		task.drop()
		return error('missing typed stream sender')
	}
	if task.request.kind == .initial_graph_data {
		if task.stream_index >= task.buffer[0].graph.len { return task.finish(Reply{}) }
		last := if task.stream_index + 1000 < task.buffer[0].graph.len {
			task.stream_index + 1000
		} else {
			task.buffer[0].graph.len
		}
		chunk := task.buffer[0].graph[task.stream_index..last].clone()
		defer { drop_owned(chunk) }
		result := task.senders[0].get().host().poll_graph_send(task.senders[0].get().id, task.stream_index / 1000, &chunk) or {
			// Rust ignores a send failure and continues with the next chunk.
			drop_owned(err)
			task.stream_index = last
			return TaskPoll{ pending: true }
		}
		if !result.pending { task.stream_index = last }
		return TaskPoll{ pending: true }
	}
	if task.stream_index >= task.buffer[0].matching_shas.len { return task.finish(Reply{}) }
	oid := task.buffer[0].matching_shas[task.stream_index].copy()
	result := task.senders[0].get().host().poll_oid_send(task.senders[0].get().id, task.stream_index, oid) or {
		drop_owned(err)
		return task.finish(Reply{})
	}
	if result.pending { return TaskPoll{ pending: true } }
	if !result.accepted { return task.finish(Reply{}) }
	task.stream_index++
	return TaskPoll{ pending: true }
}

fn (repo &FakeGitRepository) execute(request &Request) !Reply {
	return match request.kind {
		.worktrees { repo.worktrees_ready()! }
		.worktree_created_at { repo.worktree_created_at_ready(&request.name)! }
		.create_worktree { repo.create_worktree_ready(&request.target, &request.name)! }
		.remove_worktree { repo.remove_worktree_ready(&request.name, request.force)! }
		.rename_worktree { repo.rename_worktree_ready(&request.name, &request.text)! }
		.checkout_files { repo.checkout_files_ready(request)! }
		.stage_paths { repo.execute_state(request)! }
		.create_archive_checkpoint { repo.create_archive_checkpoint_ready()! }
		.restore_archive_checkpoint { repo.restore_archive_checkpoint_ready(&request.text)! }
		.load_commit { Reply{ commit_diff: CommitDiff{} } }
		.merge_message, .checkout_branch_in_worktree, .run_hook, .check_for_pushed_commit,
		.repair_worktrees {
			Reply{}
		}
		.diff { Reply{ text: some_text('') } }
		.file_history_changed_files {
			Reply{ file_history: []FileHistoryChangedFileSets{len: request.paths.len} }
		}
		else { repo.execute_state(request)! }
	}
}
