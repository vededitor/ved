// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn repository_test_ready(id u64, store_id u64, mut cx GitContext) Repository {
	state := RepositoryState{ kind: .local, ready: true, local: LocalRepositoryState{ trusted: true, backend_id: 100 + id, fs_id: 5, git_binary_path: '/usr/bin/git' } }
	snapshot := RepositorySnapshot.empty(id, '/work', none, none, none, .posix)
	repo := Repository{ snapshot_data: snapshot.clone(), state: state.clone(), git_store_id: store_id, buffer_store_id: 20, worker_generation: 1, options: RepositoryOptions{ snapshot: snapshot, store_id: store_id, fs_id: 5, is_trusted: true } }
	cx.repository_states[repo.state_key()] = state
	if store_id !in cx.object_read_limits { cx.object_read_limits[store_id] = 16 }
	return repo
}

fn repository_test_last(cx &GitContext, kind string) HostRequest {
	for i := cx.requests.len - 1; i >= 0; i-- {
		if cx.requests[i].kind == kind { return cx.requests[i].clone() }
	}
	panic('missing native request ' + kind)
}

fn repository_test_reply(id u64, value RepositoryResult, mut cx GitContext) {
	cx.complete(id, HostReply{
		payload: json2.encode(value,
			escape_unicode: true
			time_as_unix:   true
		)
	})
}

fn test_repository_keyed_coalescing_skips_only_queued_matching_jobs() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	first := repo.spawn_job_with_tracking('barrier', RepositoryRequest{ paths: ['a'] }, .staged, GitJobKey{ kind: .write_index, paths: ['a'] }, none, mut cx)
	middle := repo.send_job('barrier', none, 'barrier', RepositoryRequest{}, mut cx)
	last := repo.spawn_job_with_tracking('barrier', RepositoryRequest{ paths: ['a'] }, .unstaged, GitJobKey{ kind: .write_index, paths: ['a'] }, none, mut cx)
	repo.advance(mut cx)
	assert (repo.finish_operation(first.request_id, mut cx) or { panic(err) }).value != none
	assert (repo.finish_operation(middle.request_id, mut cx) or { panic(err) }).value != none
	assert (repo.finish_operation(last.request_id, mut cx) or { panic(err) }).value != none
	pending := repo.pending_ops_for_path('a') or { panic('pending path') }
	assert pending.ops[0].job_status == .skipped
	assert pending.ops[1].job_status == .finished
	assert repo.debug_jobs[0].status == .skipped
	assert repo.debug_jobs[1].status == .finished

	active := repo.send_keyed_job('show', GitJobKey{ kind: .write_index, paths: ['a'] }, none, 'show', RepositoryRequest{ revision: 'first' }, mut cx)
	repo.advance(mut cx)
	later := repo.send_keyed_job('barrier', GitJobKey{ kind: .write_index, paths: ['a'] }, none, 'barrier', RepositoryRequest{}, mut cx)
	repo.advance(mut cx)
	assert !repo.operations[active.request_id].complete
	assert !repo.operations[later.request_id].complete
	repository_test_reply(repository_test_last(&cx, 'git.show').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	assert repo.operations[active.request_id].complete
	assert repo.operations[later.request_id].complete
}

fn test_repository_saves_are_awaited_in_order_before_serial_stage_job() {
	mut cx := GitContext{}
	cx.worktrees[3] = WorktreeSnapshot{ id: 3, abs_path: '/work' }
	cx.buffers[10] = BufferSnapshot{ id: 10, dirty: true, file: BufferFile{ worktree_id: 3, path: 'a' } }
	cx.buffers[11] = BufferSnapshot{ id: 11, dirty: true, file: BufferFile{ worktree_id: 3, path: 'b' } }
	mut repo := repository_test_ready(1, 9, mut cx)
	pending := repo.stage_entries(RepositoryRequest{ paths: ['a', 'b'] }, mut cx) or { panic(err) }
	saves := cx.requests.filter(it.kind == 'buffer_store.save_buffer')
	assert saves.len == 2
	assert repo.jobs.len == 0
	cx.complete(saves[1].id, HostReply{ failure: 'second save failed' })
	repo.advance(mut cx)
	assert !repo.operations[pending.request_id].complete
	repository_test_reply(saves[0].id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	assert repo.operations[pending.request_id].complete
	assert repo.operations[pending.request_id].failure == ?string('second save failed')
	assert cx.requests.filter(it.kind == 'git.stage_paths').len == 0
	assert (repo.pending_ops_for_path('a') or { panic('missing a') }).ops[0].job_status == .error
}

fn test_repository_stage_holds_job_through_source_local_diff_continuations() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	pending := repo.stage_entries(RepositoryRequest{ paths: ['a'] }, mut cx) or { panic(err) }
	repo.advance(mut cx)
	assert repo.store_continuations.len == 1
	prepare := repo.store_continuations[0].clone()
	assert prepare.kind == 'prepare_whole_file_index'
	repository_test_reply(prepare.id, RepositoryResult{
		payload: json2.encode({
			u64(10): u64(7)
		})
	}, mut cx)
	repo.advance(mut cx)
	native := repository_test_last(&cx, 'git.stage_paths')
	assert repo.active_job != none
	cx.complete(native.id, HostReply{ failure: 'index locked' })
	repo.advance(mut cx)
	finish := repo.store_continuations.last().clone()
	assert finish.kind == 'finish_whole_file_index'
	assert !finish.success
	assert !repo.operations[pending.request_id].complete
	repository_test_reply(finish.id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	assert repo.operations[pending.request_id].failure == ?string('index locked')
	assert repo.active_job == none
}

fn test_repository_object_read_limit_is_shared_across_repositories() {
	mut cx := GitContext{}
	cx.object_read_limits[9] = 2
	mut one := repository_test_ready(1, 9, mut cx)
	mut two := repository_test_ready(2, 9, mut cx)
	one.show_commit(RepositoryRequest{ revision: 'a' }, mut cx) or { panic(err) }
	one.show_commit(RepositoryRequest{ revision: 'b' }, mut cx) or { panic(err) }
	waiting := two.show_commit(RepositoryRequest{ revision: 'c' }, mut cx) or { panic(err) }
	one.advance(mut cx)
	two.advance(mut cx)
	assert cx.object_reads_running[9] == 2
	assert cx.requests.filter(it.kind == 'git.show').len == 2
	assert two.operations[waiting.request_id].phase == 'permit'
	repository_test_reply(repository_test_last(&cx, 'git.show').id, RepositoryResult{}, mut cx)
	one.advance(mut cx)
	two.advance(mut cx)
	assert cx.object_reads_running[9] == 2
	assert cx.requests.filter(it.kind == 'git.show').len == 3
	assert two.operations[waiting.request_id].phase == 'native'
}

fn test_repository_shared_initialization_survives_worker_replacement() {
	mut cx := GitContext{}
	options := RepositoryOptions{ snapshot: RepositorySnapshot.empty(4, '/old', none, none, none, .posix), store_id: 9, fs_id: 5, is_trusted: true }
	mut repo := Repository.local(options.clone(), mut cx)
	old_key := repo.state_key()
	first_environment := repo.worker_initialization or { panic('no environment lookup') }
	old_read := repo.show_commit(RepositoryRequest{ revision: 'head' }, mut cx) or { panic(err) }
	mut replacement := options.clone()
	replacement.snapshot.work_directory_abs_path = '/new'
	repo.respawn_local_worker(replacement, mut cx)
	assert repo.state_key() != old_key
	repository_test_reply(first_environment, RepositoryResult{
		flag:        true
		environment: {
			'PATH': '/custom'
		}
	}, mut cx)
	advance_repository_initialization(old_key.clone(), mut cx) or { panic(err) }
	path_lookup := repository_test_last(&cx, 'process.which_path')
	cx.complete(path_lookup.id, HostReply{ failure: 'not found' })
	advance_repository_initialization(old_key.clone(), mut cx) or { panic(err) }
	repository_test_reply(repository_test_last(&cx, 'process.which_global').id, RepositoryResult{ text: '/bin/git' }, mut cx)
	advance_repository_initialization(old_key.clone(), mut cx) or { panic(err) }
	repository_test_reply(repository_test_last(&cx, 'fs.open_repo').id, RepositoryResult{ id: 77 }, mut cx)
	resolved := advance_repository_initialization(old_key.clone(), mut cx) or { panic(err) }
	assert (resolved.value or { panic('old state still pending') }).local.backend_id == 77
	assert !repo.state.ready
	for _ in 0 .. 3 {
		assert ((advance_repository_initialization(old_key.clone(), mut cx) or { panic(err) }).value or { panic('lost shared state') }).local.backend_id == 77
	}
	repo.advance(mut cx)
	request := repository_test_last(&cx, 'git.show')
	args := json2.decode[RepositoryRequest](request.payload) or { panic(err) }
	assert args.data['repository_state_key'] == old_key
	assert args.data['backend_id'] == '77'
	assert repo.operations[old_read.request_id].phase == 'native'
}

fn test_repository_respawn_cancels_queued_diff_base_receivers() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	first := repo.load_staged_text(RepositoryRequest{ buffer_id: 10, path: 'a' }, mut cx) or { panic(err) }
	second := repo.load_committed_text(RepositoryRequest{ buffer_id: 11, path: 'b' }, mut cx) or { panic(err) }
	assert repo.jobs.len == 1
	options := repo.options.clone()
	repo.respawn_local_worker(options, mut cx)
	repo.advance(mut cx)
	assert repo.operations[first.request_id].complete
	assert repo.operations[second.request_id].complete
	assert repo.operations[first.request_id].failure != none
}

fn test_repository_snapshot_updates_fast_metadata_before_file_state() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	repo.snapshot_data.scan_id = 5
	repo.schedule_scan(true, mut cx)
	repo.advance(mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.branches').id, RepositoryResult{ branch_scan: BranchesScanResult{ branches: [Branch{ is_head: true, ref_name: 'refs/heads/main' }], remote_default_branch: 'origin/main' } }, mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.show').id, RepositoryResult{ commit_details: CommitDetails{ sha: 'abc' } }, mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.worktrees').id, RepositoryResult{
		worktrees: [
			GitWorktree{ path: '/work' },
			GitWorktree{ path: '/linked' },
		]
	}, mut cx)
	repo.advance(mut cx)
	assert repo.snapshot_data.scan_id == 5
	repository_test_reply(repository_test_last(&cx, 'git.remote_urls').id, RepositoryResult{
		remote_urls: {
			'origin': 'url'
		}
	}, mut cx)
	repo.advance(mut cx)
	assert repo.snapshot_data.scan_id == 6
	assert repo.snapshot_data.statuses_by_path.len == 0
	assert repo.snapshot_data.linked_worktrees.len == 1
	assert repo.snapshot_data.remote_origin_url == ?string('url')
	assert repo.events.map(it.kind) == [RepositoryEventKind.head_changed, .branch_list_changed,
		.git_worktree_list_changed]
	repository_test_reply(repository_test_last(&cx, 'git.status').id, RepositoryResult{ statuses: [StatusEntry{ repo_path: 'a', status: FileStatus{ kind: .unmerged } }] }, mut cx)
	for request in cx.requests.filter(it.kind == 'git.diff_stat') {
		args := json2.decode[RepositoryRequest](request.payload) or { panic(err) }
		n := if args.diff_kind == 'head_to_worktree' {
			u32(3)
		} else if args.diff_kind == 'head_to_index' {
			u32(2)
		} else {
			u32(1)
		}
		repository_test_reply(request.id, RepositoryResult{
			diff_stats: {
				'a': DiffStat{ added: n }
			}
		}, mut cx)
	}
	repository_test_reply(repository_test_last(&cx, 'git.stash_entries').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.merge_message').id, RepositoryResult{ text: 'merge' }, mut cx)
	repo.advance(mut cx)
	merge_request := repository_test_last(&cx, 'git.revparse_batch')
	merge_args := json2.decode[RepositoryRequest](merge_request.payload) or { panic(err) }
	assert merge_args.paths == ['MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REBASE_HEAD', 'REVERT_HEAD',
		'APPLY_HEAD']
	repository_test_reply(repository_test_last(&cx, 'git.revparse_batch').id, RepositoryResult{ optional_strings: [OptionalString{ value: 'a' }] }, mut cx)
	repo.advance(mut cx)
	assert repo.snapshot_data.scan_id == 7
	status := repo.snapshot_data.statuses_by_path[0].clone()
	assert status.diff_stat == ?DiffStat(DiffStat{ added: 3 })
	assert status.staged_diff_stat == ?DiffStat(DiffStat{ added: 2 })
	assert status.unstaged_diff_stat == ?DiffStat(DiffStat{ added: 1 })
	assert 'a' in repo.snapshot_data.merge.merge_heads_by_conflicted_path
	assert cx.effects.filter(it.kind == 'store.downstream_snapshot').len == 1
}

fn test_repository_partial_remote_update_keeps_branch_list_until_last_chunk() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	repo.snapshot_data.scan_id = 4
	repo.snapshot_data.branch_list = [Branch{ ref_name: 'old' }]
	repo.snapshot_data.statuses_by_path = [StatusEntry{ repo_path: 'a' }]
	repo.new_pending_ops_for_paths(['a'], .staged)
	mut pending := repo.pending_operations['a'].clone()
	pending.ops[0].job_status = .finished
	repo.pending_operations['a'] = pending
	repo.apply_remote_update(UpdateRepository{ is_last_update: false, scan_id: 9, branch_list: [ProtoBranch{ ref_name: 'new' }], current_merge_conflicts: ['x'], removed_statuses: ['a'] }, mut cx) or { panic(err) }
	assert repo.snapshot_data.branch_list[0].ref_name == 'old'
	assert repo.snapshot_data.scan_id == 4
	assert repo.snapshot_data.statuses_by_path.len == 0
	assert 'x' in repo.snapshot_data.merge.merge_heads_by_conflicted_path
	assert repo.pending_operations.len == 0
	assert repo.events.last().kind == .pending_ops_changed
	assert repo.events.last().pending_ops.len == 1
	repo.apply_remote_update(UpdateRepository{ is_last_update: true, scan_id: 9, branch_list: [ProtoBranch{ ref_name: 'new' }] }, mut cx) or { panic(err) }
	assert repo.snapshot_data.branch_list[0].ref_name == 'new'
	assert repo.snapshot_data.scan_id == 9
}

fn test_repository_ignore_append_deduplicates_trimmed_lines_and_preserves_newline() {
	mut cx := GitContext{}
	mut duplicate := append_pattern_to_ignore_file('/work/.gitignore', 'build/', mut cx)
	repository_test_reply(duplicate.request_id, RepositoryResult{ text: '  build/  \n' }, mut cx)
	assert (duplicate.advance(mut cx) or { panic(err) }).value == ?bool(true)
	assert cx.requests.filter(it.kind == 'fs.save').len == 0
	mut append := append_pattern_to_ignore_file('/work/.gitignore', 'target/', mut cx)
	repository_test_reply(append.request_id, RepositoryResult{ text: 'build/' }, mut cx)
	assert (append.advance(mut cx) or { panic(err) }).value == none
	request := repository_test_last(&cx, 'fs.save')
	args := json2.decode[RepositoryRequest](request.payload) or { panic(err) }
	assert args.text == ?string('build/\ntarget/\n')
	assert args.data['line_ending'] == 'unix'
	cx.complete(request.id, HostReply{ failure: 'disk full' })
	mut failed := false
	append.advance(mut cx) or {
		failed = err.msg() == 'disk full'
		Pending[bool]{}
	}
	assert failed
}

fn test_repository_force_worktree_removal_waits_for_directory_deletion() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	pending := repo.remove_worktree(RepositoryRequest{ path: '/linked', force: true }, mut cx) or { panic(err) }
	repo.advance(mut cx)
	assert cx.requests.filter(it.kind == 'git.remove_worktree').len == 0
	cx.complete(repository_test_last(&cx, 'fs.remove_dir').id, HostReply{ failure: 'permission denied' })
	repo.advance(mut cx)
	assert repo.operations[pending.request_id].failure == ?string("failed to delete worktree directory '/linked': permission denied")
	assert cx.requests.filter(it.kind == 'git.remove_worktree').len == 0
}

fn test_repository_askpass_guard_cancels_active_request_and_dynamic_route() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	mut guard := RemoteAskPassOperation.new(7, 44, mut repo)
	request := request_remote_password(mut repo, 7, 'Password:', mut cx) or { panic(err) }
	mut rejected := false
	request_remote_password(mut repo, 7, 'Again:', mut cx) or {
		rejected = err.msg() == 'another askpass request is already active'
		Pending[RepositoryResult]{}
	}
	assert rejected
	guard.drop(mut repo, mut cx)
	assert 7 !in repo.askpass_delegates
	assert cx.effects.any(it.kind == 'askpass.cancel' && it.id == request.request_id)
	delegate := make_remote_delegate(3, 1, 8, 9, mut cx)
	assert begin_remote_delegate_prompt(delegate, 'Username:', none, mut cx) == none
	route := begin_remote_delegate_prompt(delegate, 'Username:', u64(22), mut cx) or { panic('missing route') }
	args := json2.decode[RpcPayload](repository_test_last(&cx, 'rpc.AskPassRequest').payload) or { panic(err) }
	assert repository_test_last(&cx, 'rpc.AskPassRequest').client_id == 22
	assert args.askpass_id == 8
	assert route > delegate
}

fn test_repository_auto_fetch_timer_waits_for_fetch_round_completion() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	repo.auto_fetch_enabled = true
	repo.auto_fetch_interval_secs = 30
	repo.restart_auto_fetch_timer(mut cx)
	generation := repo.auto_fetch_state.generation
	assert cx.effects.filter(it.kind == 'timer.schedule').len == 1
	pending := repo.auto_fetch_tick(generation, mut cx) or { panic(err) }
	assert cx.effects.filter(it.kind == 'timer.schedule').len == 1
	repo.advance(mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.default_branch').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.get_all_remotes').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	repo.advance(mut cx)
	assert repo.operations[pending.request_id].complete
	assert cx.effects.filter(it.kind == 'timer.schedule').len == 2
	repo.auto_fetch_enabled = false
	repo.restart_auto_fetch_timer(mut cx)
	assert (repo.auto_fetch_tick(generation, mut cx) or { panic(err) }).value != none
}

fn test_repository_graph_chunks_reject_stale_generation_and_keep_lookup_index() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	source := LogSource{ kind: .all }
	repo.graph_data(source.clone(), .date_order, 0, 10, mut cx)
	graph := repo.get_graph_data(source.clone(), .date_order) or { panic('missing graph') }
	repo.complete_graph_chunk(source.clone(), .date_order, graph.generation + 1, [InitialGraphCommitData{ sha: 'ignored' }], true, none, mut cx)
	assert (repo.get_graph_data(source.clone(), .date_order) or { panic('missing') }).commit_data.len == 0
	repo.complete_graph_chunk(source.clone(), .date_order, graph.generation, [
		InitialGraphCommitData{ sha: 'one' },
		InitialGraphCommitData{ sha: 'two' },
	], false, none, mut cx)
	result := repo.graph_data(source.clone(), .date_order, 0, 20, mut cx)
	assert result.commits.len == 2
	assert result.is_loading
	repo.complete_graph_chunk(source.clone(), .date_order, graph.generation, []InitialGraphCommitData{}, true, none, mut cx)
	final := repo.get_graph_data(source.clone(), .date_order) or { panic('missing') }
	assert !final.loading
	assert final.commit_oid_to_index['two'] == 1
	repo.snapshot_data.scan_id = 2
	repo.handle_subscribe_self(RepositoryEvent{ kind: .head_changed })
	assert repo.get_graph_data(source.clone(), .date_order) != none
	repo.handle_subscribe_self(RepositoryEvent{ kind: .tags_changed })
	assert repo.get_graph_data(source, .date_order) == none
}

fn test_repository_reload_change_preserves_unloaded_side_and_compares_options() {
	buffer := ReloadBufferState{ current_index: OptionalText{ present: true, value: 'old' }, current_head: OptionalText{ present: true, value: 'old' } }
	equal := reload_change(&buffer, [OptionalText{ present: true, value: 'new' },
		OptionalText{ present: true, value: 'new' }]) or { panic('expected change') }
	assert equal.kind == .set_both
	distinct := reload_change(&buffer, [OptionalText{ present: true, value: 'index' },
		OptionalText{ present: true, value: 'head' }]) or { panic('expected change') }
	assert distinct.kind == .set_each
	no_change := reload_change(&buffer, [OptionalText{ present: true, value: 'old' },
		OptionalText{ present: true, value: 'old' }])
	assert no_change == none
	one_side := ReloadBufferState{ current_head: OptionalText{ present: true, value: 'old' } }
	changed := reload_change(&one_side, [OptionalText{}, OptionalText{}]) or { panic('expected removal') }
	assert changed.kind == .set_head
	assert changed.head == none
}

fn test_repository_search_keeps_valid_prefix_before_malformed_sha() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	id := repo.search_commits(RepositoryRequest{}, mut cx)
	repo.receive_search_chunk(id, ['a', 'zz', 'b'], false, none, mut cx)
	chunk := repo.search_chunks.last().clone()
	assert chunk.done
	assert chunk.shas == [oid_from_str('a') or { panic(err) }]
}

fn test_repository_local_reader_failed_completion_restarts_idle_timeout() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	loading := repo.fetch_commit_data('a', true, mut cx)
	repository_test_reply(repository_test_last(&cx, 'git.commit_data_reader').id, RepositoryResult{ id: 88 }, mut cx)
	repo.advance(mut cx)
	read := repository_test_last(&cx, 'git.commit_data_reader.read')
	cx.now_ms = 20000
	cx.complete(read.id, HostReply{ failure: 'missing object' })
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .open
	assert repo.commit_handler.idle_deadline_ms == 30000
	assert repo.commit_data['a'].kind == .loading
	cx.now_ms = 29999
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .open
	cx.now_ms = 30000
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .closed
	// Loaded cache reads must borrow even through a mutable repository owner.
	repo.commit_data['cached'] = CommitDataState{ kind: .loaded, value: CommitData{ sha: 'cached', subject: 'retained' } }
	for _ in 0 .. 3 {
		cached := repo.fetch_commit_data('cached', true, mut cx)
		assert cached.kind == .loaded
		assert (cached.value or { panic('consumed cached value') }).subject == 'retained'
	}
	assert 'a' !in repo.commit_data
	request_id := loading.request_id or { panic('missing completion') }
	assert (cx.reply(request_id) or { panic('not cancelled') }).cancelled
}

fn test_repository_remote_reader_batches_on_gap_and_keeps_current_gap_after_response() {
	mut cx := GitContext{}
	mut repo := Repository.remote(RepositoryOptions{ snapshot: RepositorySnapshot.empty(1, '/work', none, none, none, .posix), store_id: 9, client_id: 22, project_id: 3 }, mut cx)
	repo.fetch_commit_data('a', true, mut cx)
	assert cx.requests.filter(it.kind == 'rpc.GetCommitData').len == 0
	cx.now_ms = 4
	repo.advance(mut cx)
	assert cx.requests.filter(it.kind == 'rpc.GetCommitData').len == 0
	cx.now_ms = 5
	repo.advance(mut cx)
	native := repository_test_last(&cx, 'rpc.GetCommitData')
	cx.now_ms = 10
	cx.complete(native.id, HostReply{ payload: json2.encode(RpcCommitDataResponse{}) })
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .open
	assert repo.commit_handler.batch_deadline_ms == 15
	cx.now_ms = 14
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .open
	cx.now_ms = 15
	repo.advance(mut cx)
	assert repo.commit_handler.kind == .closed
}

fn test_repository_empty_graph_chunk_notifies_and_closed_subscriber_is_removed() {
	mut cx := GitContext{}
	mut repo := repository_test_ready(1, 9, mut cx)
	source := LogSource{ kind: .all }
	repo.subscribe_graph(source.clone(), .date_order, 44, mut cx)
	repo.subscribe_graph(source.clone(), .date_order, 45, mut cx)
	repo.graph_subscriber_closed(44)
	graph := repo.get_graph_data(source.clone(), .date_order) or { panic('missing graph') }
	repo.complete_graph_chunk(source, .date_order, graph.generation, []InitialGraphCommitData{}, false, none, mut cx)
	chunks := cx.effects.filter(it.kind == 'graph.subscriber_chunk')
	assert chunks.len == 1
	assert chunks[0].id == 45
	assert repo.events.last().kind == .graph_count_updated
	assert repo.events.last().count == 0
}

fn test_repository_scan_captures_downstream_generation_before_native_completion() {
	mut cx := GitContext{}
	cx.downstream_enabled[9] = true
	cx.downstream_generations[9] = 3
	mut repo := repository_test_ready(1, 9, mut cx)
	repo.paths_changed(['a'], true, mut cx)
	repo.advance(mut cx)
	cx.downstream_generations[9] = 4
	repository_test_reply(repository_test_last(&cx, 'git.status').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	effects := cx.effects.filter(it.kind == 'store.downstream_snapshot')
	assert effects.len == 1
	assert effects[0].message == '3'
}

fn test_repository_remote_blob_uses_real_wire_payload_and_captured_client() {
	mut cx := GitContext{}
	mut repo := Repository.remote(RepositoryOptions{ snapshot: RepositorySnapshot.empty(1, '/work', none, none, none, .posix), store_id: 9, client_id: 22, project_id: 3 }, mut cx)
	pending := repo.load_blob_content(RepositoryRequest{ revision: 'a' }, mut cx) or { panic(err) }
	repo.advance(mut cx)
	request := repository_test_last(&cx, 'rpc.GetBlobContent')
	assert request.client_id == 22
	wire := json2.decode[RpcPayload](request.payload) or { panic(err) }
	assert wire.oid == 'a'
	assert wire.repository_id == 1
	assert wire.project_id == 3
	cx.complete(request.id, HostReply{ payload: json2.encode(RpcBlobResponse{ content: 'blob text' }) })
	result := repo.finish_operation(pending.request_id, mut cx) or { panic(err) }
	assert (result.value or { panic('pending blob') }).text == ?string('blob text')
	assert cx.requests.filter(it.kind == 'file_content.decode_git_text').len == 0
}

fn test_repository_remote_tree_filters_bad_entries_but_commit_diff_rejects_bad_path() {
	mut cx := GitContext{}
	mut repo := Repository.remote(RepositoryOptions{ snapshot: RepositorySnapshot.empty(1, '/work', none, none, none, .posix), store_id: 9, client_id: 22, project_id: 3 }, mut cx)
	pending := repo.diff_tree(RepositoryRequest{ diff_kind: 'merge_base_with_worktree', base: 'main' }, mut cx) or { panic(err) }
	repo.advance(mut cx)
	request := repository_test_last(&cx, 'rpc.GetTreeDiff')
	wire := json2.decode[RpcPayload](request.payload) or { panic(err) }
	assert wire.is_merge && wire.includes_worktree && wire.head == 'HEAD'
	cx.complete(request.id, HostReply{
		payload: json2.encode(RpcTreeDiffResponse{
			entries: [
				RpcTreeDiffEntry{ path: 'a', status: 1, oid: 'a' },
				RpcTreeDiffEntry{ path: 'missing', status: 2 },
				RpcTreeDiffEntry{ path: 'bad', status: 1, oid: 'zz' },
				RpcTreeDiffEntry{ path: 'new', status: 0 },
			]
		})
	})
	result := (repo.finish_operation(pending.request_id, mut cx) or { panic(err) }).value or { panic('pending tree') }
	diff := json2.decode[NativeTreeDiff](result.payload) or { panic(err) }
	assert diff.entries.len == 2
	assert diff.entries[0].old == ?string(oid_from_str('a') or { panic(err) })
	assert diff.entries[1].status == .added
	commit := repo.load_commit_diff(RepositoryRequest{ revision: 'a' }, mut cx) or { panic(err) }
	repo.advance(mut cx)
	cx.complete(repository_test_last(&cx, 'rpc.LoadCommitDiff').id, HostReply{ payload: json2.encode(RpcCommitDiffResponse{ files: [RpcCommitDiffFile{ path: '/absolute', new_text: 'text' }] }) })
	mut failed := false
	repo.finish_operation(commit.request_id, mut cx) or {
		failed = true
		Pending[RepositoryResult]{}
	}
	assert failed
}

fn test_repository_remote_delegate_waits_for_encryption_before_delivery_and_zeroize() {
	mut cx := GitContext{}
	delegate := make_remote_delegate(3, 1, 8, 9, mut cx)
	prompt := begin_remote_delegate_prompt(delegate, 'Password:', u64(22), mut cx) or { panic('missing prompt') }
	cx.complete(prompt, HostReply{ payload: json2.encode(NativePasswordResponse{ response_id: 70 }) })
	assert (finish_remote_delegate_password(prompt, mut cx) or { panic(err) }).value == none
	assert cx.effects.filter(it.kind == 'askpass.zeroize_response').len == 0
	encryption := repository_test_last(&cx, 'askpass.encrypt_response')
	assert encryption.payload == '70'
	repository_test_reply(encryption.id, RepositoryResult{ id: 55 }, mut cx)
	result := (finish_remote_delegate_password(prompt, mut cx) or { panic(err) }).value or { panic('pending encryption') }
	assert result.id == 55
	assert cx.effects[cx.effects.len - 2].kind == 'askpass.deliver_encrypted_password'
	assert cx.effects.last().kind == 'askpass.zeroize_response'
	assert cx.effects.last().id == 70
}

fn test_repository_worker_waits_for_optional_provider_registration() {
	mut cx := GitContext{ provider_registry_id: 99 }
	options := RepositoryOptions{ snapshot: RepositorySnapshot.empty(1, '/work', none, none, none, .posix), store_id: 9 }
	mut repo := Repository.local(options, mut cx)
	cx.repository_states[repo.state_key()] = RepositoryState{ kind: .local, ready: true, local: LocalRepositoryState{ backend_id: 55 } }
	barrier := repo.barrier(mut cx)
	repo.advance(mut cx)
	assert repo.state.ready
	assert repo.initialization_phase == 'providers'
	assert !repo.operations[barrier.request_id].complete
	repository_test_reply(repository_test_last(&cx, 'hosting.register_additional_providers').id, RepositoryResult{}, mut cx)
	repo.advance(mut cx)
	assert repo.operations[barrier.request_id].complete
}

fn test_repository_failed_initialization_closes_serial_worker_but_object_read_reports_error() {
	mut cx := GitContext{}
	mut repo := Repository.local(RepositoryOptions{ snapshot: RepositorySnapshot.empty(1, '/work', none, none, none, .posix), store_id: 9 }, mut cx)
	checkout := repo.checkout_files(RepositoryRequest{ paths: ['a'] }, mut cx) or { panic(err) }
	read := repo.show_commit(RepositoryRequest{ revision: 'a' }, mut cx) or { panic(err) }
	cx.complete(repo.worker_initialization or { panic('missing initialization') }, HostReply{ failure: 'environment entity dropped' })
	repo.advance(mut cx)
	assert repo.worker_closed
	assert repo.operations[checkout.request_id].cancelled
	assert repo.operations[checkout.request_id].failure == none
	assert (repo.pending_ops_for_path('a') or { panic('missing') }).ops[0].job_status == .skipped
	assert repo.operations[read.request_id].failure == ?string('environment entity dropped')
	assert cx.requests.filter(it.kind == 'git.show').len == 0
}
