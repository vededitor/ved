// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn rpc_test_store(mut cx GitContext) GitStore {
	cx.fs_is_fake = true
	mut store := GitStore.local(GitStoreOptions{ id: 71, fs_id: 99 }, mut cx)
	repo := Repository{ snapshot_data: RepositorySnapshot.empty(1, '/repo', none, none, none, .posix), state: RepositoryState{ kind: .local, ready: true, local: LocalRepositoryState{ backend_id: 44, fs_id: 99, trusted: true } }, git_store_id: 71, buffer_store_id: 2 }
	cx.repository_states[repo.state_key()] = repo.state.clone()
	store.repositories[1] = repo.clone()
	return store.clone()
}

fn rpc_test_request(cx &GitContext, kind string) HostRequest {
	for i := cx.requests.len - 1; i >= 0; i-- {
		if cx.requests[i].kind == kind { return cx.requests[i].clone() }
	}
	panic('missing request ' + kind)
}

fn test_rpc_registration_and_validation_preserve_source_boundaries() {
	registrations := GitStore.init()
	assert registrations.len == 58
	assert registrations.filter(it.kind == 'stream_request').len == 2
	assert registrations.filter(it.kind == 'message').len == 3
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	store.handle_run_hook(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, hook: 99 } }, mut cx) or { assert err.msg() == 'invalid hook' }
	store.handle_edit_ref(RpcEnvelope{ payload: RpcPayload{ repository_id: 1 } }, mut cx) or { assert err.msg() == 'GitEditRef missing action' }
	store.handle_git_diff(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, diff_mode: 2 } }, mut cx) or { assert err.msg() == 'merge_base_ref is required for MergeBase diff type' }
	store.handle_get_blob_content(RpcEnvelope{ payload: RpcPayload{ repository_id: 999, oid: 'bad?' } }, mut cx) or { assert err.msg() != 'missing repository' }
	assert cx.requests.len == 0
	// Staged stash deliberately ignores path validation; ordinary stash does not.
	store.handle_stash(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, staged: true, paths: ['/invalid'] } }, mut cx) or { panic(err) }
	assert cx.requests.len > 0
	before := cx.requests.len
	store.handle_stash(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, paths: ['/invalid'] } }, mut cx) or { assert err.msg().len > 0 }
	assert cx.requests.len == before
}

fn test_clone_rpc_returns_failure_boolean_and_waits_for_filesystem() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	pending := store.handle_git_clone(RpcEnvelope{ payload: RpcPayload{ abs_path: '/destination', remote_repo: 'https://example.test/repo' } }, mut cx) or { panic(err) }
	assert pending.value == none
	request := rpc_test_request(&cx, 'fs.git_clone')
	assert request.fs_id == 99
	store.complete_request(request.id, HostReply{ failure: 'destination exists' }, mut cx)
	result := store.finish_rpc(pending.request_id, mut cx) or { panic(err) }
	response := json2.decode[RpcSuccessResponse]((result.value or { panic('not complete') }).payload) or { panic(err) }
	assert !response.success
	mut guest := GitStore.remote(GitStoreOptions{ id: 72, via_collab: true }, mut cx)
	denied := guest.handle_git_clone(RpcEnvelope{}, mut cx) or { panic(err) }
	assert (denied.value or { panic('missing failure') }).payload.contains('false')
}

fn test_get_remotes_awaits_names_before_urls_and_preserves_missing_url() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	pending := store.handle_get_remotes(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, branch_name: 'main', is_push: true } }, mut cx) or { panic(err) }
	assert pending.value == none
	first := rpc_test_request(&cx, 'git.get_push_remote')
	args := json2.decode[RepositoryRequest](first.payload) or { panic(err) }
	assert args.optional_branch == ?string('main') && args.is_push
	assert cx.requests.filter(it.kind == 'git.remote_urls').len == 0
	store.complete_request(first.id, HostReply{ payload: json2.encode(RepositoryResult{}) }, mut cx)
	names := rpc_test_request(&cx, 'git.get_all_remotes')
	assert cx.requests.filter(it.kind == 'git.remote_urls').len == 0
	store.complete_request(names.id, HostReply{
		payload: json2.encode(RepositoryResult{
			remotes: [
				Remote{ name: 'origin' },
				Remote{ name: 'missing' },
			]
		})
	}, mut cx)
	second := rpc_test_request(&cx, 'git.remote_urls')
	store.complete_request(second.id, HostReply{
		payload: json2.encode(RepositoryResult{
			remote_urls: {
				'origin': 'ssh://example/repo'
			}
		})
	}, mut cx)
	complete := store.finish_rpc(pending.request_id, mut cx) or { panic(err) }
	response := json2.decode[RpcRemotesResponse]((complete.value or { panic('not complete') }).payload) or { panic(err) }
	assert response.remotes.len == 2 && response.remotes[0].url == ?string('ssh://example/repo')
	assert response.remotes[1].url == none
}

fn test_cached_rpc_diffs_retain_original_sender_and_actual_base_text() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	cx.buffers[5] = BufferSnapshot{ id: 5 }
	cx.diff.diffs[6] = NativeBufferDiff{ id: 6, buffer_id: 5, base_text: 'index' }
	cx.diff.diffs[7] = NativeBufferDiff{ id: 7, buffer_id: 5, base_text: 'head' }
	store.diffs[5] = BufferGitState{ unstaged_diff_id: 6, uncommitted_diff_id: 7, index_text_buffer_language_enabled: true, index_text: 'index', head_text: 'head', index_text_identity: 1, head_text_identity: 2 }
	first := store.handle_open_unstaged_diff(RpcEnvelope{ sender_id: 11, original_sender_id: 12, payload: RpcPayload{ buffer_id: 5 } }, mut cx) or { panic(err) }
	response := json2.decode[RpcUnstagedResponse]((first.value or { panic('cached diff did not finish') }).payload) or { panic(err) }
	assert response.staged_text == ?string('index')
	second := store.handle_open_uncommitted_diff(RpcEnvelope{ sender_id: 11, original_sender_id: 12, payload: RpcPayload{ buffer_id: 5 } }, mut cx) or { panic(err) }
	combined := json2.decode[RpcUncommittedResponse]((second.value or { panic('cached diff did not finish') }).payload) or { panic(err) }
	assert combined.mode == 1 && combined.staged_text == ?string('index') && combined.committed_text == ?string('head')
	// Serialization borrows retained diffs; a second request sees the same bases.
	again := store.handle_open_unstaged_diff(RpcEnvelope{ sender_id: 12, payload: RpcPayload{ buffer_id: 5 } }, mut cx) or { panic(err) }
	assert (json2.decode[RpcUnstagedResponse]((again.value or { panic('cached diff disappeared') }).payload) or { panic(err) }).staged_text == ?string('index')
	assert (cx.diff.native_diff(6) or { panic('native diff disappeared') }).base_text == ?string('index')
	assert (store.buffer_git_state(5) or { panic('state disappeared') }).head_text == ?string('head')
	store.diffs[10] = BufferGitState{ head_text: 'retained', index_text: 'retained' }
	store.handle_update_diff_bases(RpcEnvelope{ payload: RpcPayload{ diff_bases: UpdateDiffBases{ buffer_id: 10 } } }, mut cx) or { panic(err) }
	assert (store.buffer_git_state(10) or { panic('state disappeared') }).head_text == ?string('retained')
	assert store.shared_diffs[12][5].unstaged == ?u64(6) && store.shared_diffs[12][5].uncommitted == ?u64(7)
	assert 11 !in store.shared_diffs
	store.on_buffer_store_event(BufferStoreEvent{ kind: .shared_closed, peer_id: 12, buffer_id: 5 }, mut cx)
	assert 5 !in store.shared_diffs[12]
}

fn test_commit_data_join_keeps_cached_first_and_duplicate_shared_receivers() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	known := '1'.repeat(40)
	waiting := '2'.repeat(40)
	mut repo := store.repository(1) or { panic('missing repo') }
	repo.commit_data[known] = CommitDataState{ kind: .loaded, value: CommitData{ sha: known.clone(), subject: 'cached' } }
	store.repositories[1] = repo.clone()
	pending := store.handle_get_commit_data(RpcEnvelope{
		payload: RpcPayload{
			repository_id: 1
			shas:          [
				waiting.clone(),
				'invalid?',
				known.clone(),
				waiting.clone(),
			]
		}
	}, mut cx) or { panic(err) }
	assert pending.value == none
	op := store.rpc_operation(pending.request_id) or { panic('missing operation') }
	assert op.waits.len == 2 && op.waits[0] == op.waits[1]
	cx.complete(op.waits[0], HostReply{ payload: json2.encode(CommitData{ sha: waiting.clone(), subject: 'loaded' }) })
	result := store.finish_rpc(pending.request_id, mut cx) or { panic(err) }
	response := json2.decode[RpcCommitDataResponse]((result.value or { panic('join not ready') }).payload) or { panic(err) }
	assert response.commits.map(it.sha) == [known, waiting.clone(), waiting.clone()]
}

fn test_graph_and_search_streams_chunk_and_close_in_source_order() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	source := LogSource{ kind: .all }
	mut repo := store.repository(1) or { panic('missing repo') }
	mut cached := []InitialGraphCommitData{}
	for _ in 0 .. 1001 { cached << InitialGraphCommitData{ sha: '1'.repeat(40) } }
	repo.initial_graph_data[graph_key(source, .date_order)] = InitialGitGraphData{ generation: 9, loading: true, native_request_id: 77, commit_data: cached.clone() }
	store.repositories[1] = repo.clone()
	id := store.begin_rpc_stream('get_initial_graph_data', RpcEnvelope{ payload: RpcPayload{ repository_id: 1, log_source: log_source_to_proto(&source) } }, mut cx) or { panic(err) }
	first := store.take_rpc_stream_chunks(id)
	assert first.len == 2
	assert (json2.decode[RpcGraphResponse](first[0].payload) or { panic(err) }).commits.len == 1000
	assert (json2.decode[RpcGraphResponse](first[1].payload) or { panic(err) }).commits.len == 1
	repo = store.repository(1) or { panic('missing repo') }
	repo.complete_graph_chunk(source.clone(), .date_order, 9, [InitialGraphCommitData{ sha: '2'.repeat(40) }], true, none, mut cx)
	store.repositories[1] = repo.clone()
	store.advance_rpc_streams(mut cx)
	assert store.take_rpc_stream_chunks(id).len == 1
	assert (store.rpc_stream(id) or { panic('missing stream') }).closed
	search := store.begin_rpc_stream('search_commits', RpcEnvelope{ payload: RpcPayload{ repository_id: 1, log_source: log_source_to_proto(&source), query: 'needle' } }, mut cx) or { panic(err) }
	state := store.rpc_stream(search) or { panic('missing search') }
	repo = store.repository(1) or { panic('missing repo') }
	repo.receive_search_chunk(state.child_id, []string{len: 101, init: 'a'.repeat(40)}, true, none, mut cx)
	store.repositories[1] = repo.clone()
	store.advance_rpc_streams(mut cx)
	chunks := store.take_rpc_stream_chunks(search)
	assert chunks.len == 2
	assert (json2.decode[RpcSearchResponse](chunks[0].payload) or { panic(err) }).shas.len == 100
	assert (json2.decode[RpcSearchResponse](chunks[1].payload) or { panic(err) }).shas.len == 1
	assert (store.rpc_stream(search) or { panic('missing stream') }).closed
}

fn test_unicode_diff_limit_is_characters_after_byte_length_threshold() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	op := RpcOperation{ kind: 'git_diff' }
	text := 'é'.repeat(600001)
	payload := store.rpc_repository_response(&op, RepositoryResult{ text: text.clone() }, mut cx) or { panic(err) }
	response := json2.decode[RpcDiffResponse](payload) or { panic(err) }
	assert response.diff == text
	long_text := 'é'.repeat(1000001)
	limited := store.rpc_repository_response(&op, RepositoryResult{ text: long_text }, mut cx) or { panic(err) }
	assert (json2.decode[RpcDiffResponse](limited) or { panic(err) }).diff.runes().len == 1000000
}

fn test_blame_waits_for_requested_version_and_captured_text() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	cx.worktrees[1] = WorktreeSnapshot{ id: 1, abs_path: '/repo' }
	cx.buffers[3] = BufferSnapshot{
		id:          3
		text:        'current'
		version:     {
			u64(1): u64(4)
		}
		line_ending: 'crlf'
		file:        BufferFile{ worktree_id: 1, path: 'file.rs' }
	}
	pending := store.handle_blame_buffer(RpcEnvelope{
		payload: RpcPayload{
			buffer_id: 3
			version:   {
				u64(1): u64(2)
			}
		}
	}, mut cx) or { panic(err) }
	wait := rpc_test_request(&cx, 'buffer.wait_for_version')
	assert cx.requests.filter(it.kind == 'git.blame').len == 0
	store.complete_request(wait.id, HostReply{}, mut cx)
	rope := rpc_test_request(&cx, 'buffer.rope_for_version')
	store.complete_request(rope.id, HostReply{ payload: json2.encode(CoreResult{ text: 'old content' }) }, mut cx)
	request := rpc_test_request(&cx, 'git.blame')
	args := json2.decode[BlameInput](request.payload) or { panic(err) }
	assert args.content == 'old content' && args.line_ending == 'crlf' && args.version[u64(1)] == 2
	store.complete_request(request.id, HostReply{ payload: json2.encode(CoreResult{ blame: Blame{} }) }, mut cx)
	assert (store.finish_rpc(pending.request_id, mut cx) or { panic(err) }).value != none
}

fn test_permalink_holds_repository_job_through_native_provider_completion() {
	for via_rpc in [true, false] {
		mut cx := GitContext{}
		mut store := rpc_test_store(mut cx)
		cx.worktrees[1] = WorktreeSnapshot{ id: 1, abs_path: '/repo' }
		id := if via_rpc {
			pending := store.handle_get_file_permalink(RpcEnvelope{ payload: RpcPayload{ project_path: ProjectPath{ worktree_id: 1, path: './src/main.v/' } } }, mut cx) or { panic(err) }
			pending.request_id
		} else {
			pending := store.get_file_permalink(ProjectPath{ worktree_id: 1, path: 'src/main.v' }, mut cx) or { panic(err) }
			assert store.rpc_operations.len == 0
			pending.request_id
		}
		store.advance(mut cx)
		remote := rpc_test_request(&cx, 'git.remote_url')
		assert store.repositories[1].active_job != none
		store.complete_request(remote.id, HostReply{ payload: json2.encode(CoreResult{ text: 'https://github.com/vlang/zed.v' }) }, mut cx)
		head := rpc_test_request(&cx, 'git.head_sha')
		store.complete_request(head.id, HostReply{ payload: json2.encode(RepositoryResult{ text: 'a'.repeat(40) }) }, mut cx)
		parse := rpc_test_request(&cx, 'git.parse_remote_url')
		store.complete_request(parse.id, HostReply{ payload: json2.encode(CoreResult{ id: 8, text: 'vlang/zed.v' }) }, mut cx)
		build := rpc_test_request(&cx, 'git_provider.build_permalink')
		args := json2.decode[PermalinkInput](build.payload) or { panic(err) }
		assert args.repo_path == 'src/main.v' && args.target.selection() == none && args.sha == 'a'.repeat(40)
		store.complete_request(build.id, HostReply{ payload: json2.encode(CoreResult{ text: 'https://github.com/vlang/zed.v/blob/a/src/main.v' }) }, mut cx)
		// complete_request must drive the bridge and release its serial job
		// before a caller polls the completed outer operation again.
		assert store.repositories[1].active_job == none
		if via_rpc {
			result := store.finish_rpc(id, mut cx) or { panic(err) }
			assert (json2.decode[RpcPermalinkResponse]((result.value or { panic('not complete') }).payload) or { panic(err) }).permalink.ends_with('/src/main.v')
		} else {
			operation := store.core_operation(id) or { panic('missing direct operation') }
			assert operation.complete
			assert (operation.result or { panic('not complete') }).text.ends_with('/src/main.v')
		}
	}
}

fn test_resharing_rejects_old_snapshot_and_askpass_uses_current_client() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	store.shared(1, 10, mut cx)
	old := store.downstream_client() or { panic('not shared') }
	delegate := make_remote_delegate(1, 1, 4, store.id, mut cx)
	store.unshared(mut cx)
	assert store.dispatch_remote_delegate(delegate, 'password', mut cx) == none
	store.shared(2, 20, mut cx)
	current := store.downstream_client() or { panic('not shared') }
	cx.emit(HostEffect{ kind: 'store.downstream_snapshot', repository_id: 1, message: old.generation.str(), payload: json2.encode(store.repositories[1].snapshot_data) })
	store.advance_store_effects(mut cx)
	assert (store.downstream_client() or { panic('not shared') }).updates.len == 0
	request := store.dispatch_remote_delegate(delegate, 'password', mut cx) or { panic('no route') }
	native := rpc_test_request(&cx, 'rpc.AskPassRequest')
	args := json2.decode[RpcPayload](native.payload) or { panic(err) }
	assert request > 0 && native.client_id == 20 && args.askpass_id == 4 && current.generation != old.generation
	// A failed downstream worker drops its state. Later jobs must capture that
	// absence rather than retain the previous session's enabled flag.
	waiting := current.waiting or { panic('missing downstream send') }
	store.complete_request(waiting, HostReply{ failure: 'transport closed' }, mut cx)
	assert store.downstream_client() == none
	assert !cx.downstream_enabled[store.id]
}

fn test_trust_acknowledgment_updates_only_the_captured_shared_backend() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	mut captured := store.repository(1) or { panic('missing repo') }
	old_key := captured.state_key()
	mut alias := captured.clone()
	alias.snapshot_data.id = 2
	store.repositories[2] = alias.clone()
	cx.repository_states[alias.state_key()] = alias.state.clone()
	cx.repository_initializations['captured'] = RepositoryInitialization{ state: captured.state.clone() }
	store.worktree_ids[1] = [u64(5)]
	store.on_trusted_worktrees_event(TrustedWorktreesEvent{ worktree_ids: [u64(5)], trusted: false }, mut cx)
	request := rpc_test_request(&cx, 'git.set_trusted')
	assert request.backend_id == 44
	assert (store.repository(1) or { panic('missing repo') }).is_trusted()
	assert cx.repository_states[old_key].local.trusted
	// A new worker can replace the repository while the old setter is pending.
	captured.worker_generation++
	captured.state.local.backend_id = 55
	store.repositories[1] = captured.clone()
	cx.repository_states[captured.state_key()] = captured.state.clone()
	cx.repository_initializations['replacement'] = RepositoryInitialization{ state: captured.state.clone() }
	cx.complete(request.id, HostReply{})
	store.advance_core_operations(mut cx)
	assert (store.repository(1) or { panic('missing repo') }).is_trusted()
	assert !(store.repository(2) or { panic('missing alias') }).is_trusted()
	assert !cx.repository_states[old_key].local.trusted
	assert !cx.repository_states[alias.state_key()].local.trusted
	assert !cx.repository_initializations['captured'].state.local.trusted
	assert cx.repository_states[captured.state_key()].local.trusted
	assert cx.repository_initializations['replacement'].state.local.trusted
	// A ready failed future is ignored without calling the native setter.
	captured.state.failure = 'repository open failed'
	store.repositories[1] = captured.clone()
	before := cx.requests.len
	store.on_trusted_worktrees_event(TrustedWorktreesEvent{ worktree_ids: [u64(5)], trusted: false }, mut cx)
	assert cx.requests.len == before
}

fn test_cancelled_rpc_streams_release_graph_subscribers_and_search_producers() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	source := LogSource{ kind: .all }
	mut repo := store.repository(1) or { panic('missing repo') }
	repo.initial_graph_data[graph_key(&source, .date_order)] = InitialGitGraphData{ generation: 9, loading: true, native_request_id: 77 }
	store.repositories[1] = repo.clone()
	graph := store.begin_rpc_stream('get_initial_graph_data', RpcEnvelope{ payload: RpcPayload{ repository_id: 1, log_source: log_source_to_proto(&source) } }, mut cx) or { panic(err) }
	repo = store.repository(1) or { panic('missing repo') }
	assert graph in (repo.get_graph_data(source.clone(), .date_order) or { panic('missing graph') }).subscribers
	store.cancel_rpc_stream(graph)
	repo = store.repository(1) or { panic('missing repo') }
	assert graph !in (repo.get_graph_data(source.clone(), .date_order) or { panic('missing graph') }).subscribers
	assert (repo.get_graph_data(source.clone(), .date_order) or { panic('missing graph') }).loading
	search := store.begin_rpc_stream('search_commits', RpcEnvelope{ payload: RpcPayload{ repository_id: 1, log_source: log_source_to_proto(&source), query: 'needle' } }, mut cx) or { panic(err) }
	child := (store.rpc_stream(search) or { panic('missing search') }).child_id
	store.cancel_rpc_stream(search)
	store.advance_rpc_streams(mut cx)
	store.advance_rpc_streams(mut cx)
	repo = store.repository(1) or { panic('missing repo') }
	assert repo.search_operations[child].closed
	assert cx.effects.filter(it.kind == 'task.cancel' && it.id == child).len == 1
	assert store.take_rpc_stream_chunks(search).len == 0
}

fn test_create_worktree_preserves_absent_and_present_empty_base_commit() {
	for mode in 0 .. 3 {
		mut cx := GitContext{}
		mut store := rpc_test_store(mut cx)
		present := mode > 0
		existing := mode == 2
		commit := if present { ?string('') } else { ?string(none) }
		store.handle_create_worktree(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, directory: '/linked', name: 'topic', optional_commit: commit, use_existing_branch: existing } }, mut cx) or { panic(err) }
		store.advance(mut cx)
		request := rpc_test_request(&cx, 'git.create_worktree')
		args := json2.decode[RepositoryRequest](request.payload) or { panic(err) }
		assert args.use_existing_branch == existing
		assert (args.commit != none) == (present && !existing)
		if present && !existing {
			assert args.commit == ?string('')
		}
	}
}

fn test_askpass_response_uses_the_pinned_protobuf_field() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	mut repo := store.repository(1) or { panic('missing repo') }
	repo.askpass_delegates[7] = RemoteAskPassDelegate{ delegate_id: 8 }
	store.repositories[1] = repo.clone()
	pending := store.handle_askpass(RpcEnvelope{ payload: RpcPayload{ repository_id: 1, askpass_id: 7, prompt: 'password' } }, mut cx) or { panic(err) }
	request := rpc_test_request(&cx, 'askpass.ask_password')
	store.complete_request(request.id, HostReply{ payload: json2.encode(RepositoryResult{ id: 9 }) }, mut cx)
	decrypt := rpc_test_request(&cx, 'askpass.decrypt')
	store.complete_request(decrypt.id, HostReply{ payload: '{"response":"native value"}' }, mut cx)
	result := store.finish_rpc(pending.request_id, mut cx) or { panic(err) }
	response := (result.value or { panic('missing response') }).payload
	assert (json2.decode[RpcPasswordResponse](response.clone()) or { panic(err) }).response == 'native value'
	assert !response.contains('"password"')
}

fn test_permalink_bridge_uses_the_job_generation_backend() {
	mut cx := GitContext{}
	mut store := rpc_test_store(mut cx)
	mut repo := store.repository(1) or { panic('missing repo') }
	key := repo.state_key()
	repo.worker_generation++
	repo.state.local.backend_id = 55
	repo.operations[8] = RepositoryOperation{ id: 8, state_key: key }
	store.repositories[1] = repo.clone()
	input := PermalinkInput{ repo_path: 'main.v', remote: 'origin', target: PermalinkTarget{ kind: .file } }
	store.begin_permalink_bridge(repo.clone(), StoreContinuation{ id: 9, operation_id: 8, payload: json2.encode(RepositoryRequest{ payload: json2.encode(input) }) }, mut cx) or { panic(err) }
	assert rpc_test_request(&cx, 'git.remote_url').backend_id == 44
}
