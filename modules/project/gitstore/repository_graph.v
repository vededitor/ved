// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn graph_key(source &LogSource, order LogOrder) string {
	return '${source.kind}:${source.value}:${order}'
}

pub fn (repo &Repository) get_graph_data(source LogSource, order LogOrder) ?InitialGitGraphData {
	if graph := repo.initial_graph_data[graph_key(&source, order)] { return graph.clone() }
	return none
}

pub fn (mut repo Repository) graph_data(source LogSource, order LogOrder, start int, end int, mut cx GitContext) GraphDataResponse {
	key := graph_key(&source, order)
	if key !in repo.initial_graph_data {
		id := cx.allocate_id()
		repo.graph_sources[key] = source.clone()
		repo.graph_orders[key] = order
		repo.initial_graph_data[key] = InitialGitGraphData{ request_id: id, generation: id, loading: true, state_key: repo.state_key() }
		repo.advance_graphs(mut cx)
	}
	graph := repo.get_graph_data(source.clone(), order) or { return GraphDataResponse{} }
	max_start := if graph.commit_data.len > 0 { graph.commit_data.len - 1 } else { 0 }
	a := if start < max_start { start } else { max_start }
	b := if end < graph.commit_data.len { end } else { graph.commit_data.len }
	return GraphDataResponse{ commits: graph.commit_data[a..b].clone(), is_loading: graph.loading, error: graph.error }
}

pub fn (mut repo Repository) subscribe_graph(source LogSource, order LogOrder, subscriber u64, mut cx GitContext) {
	repo.graph_data(source.clone(), order, 0, 0, mut cx)
	key := graph_key(&source, order)
	mut graph := repo.get_graph_data(source.clone(), order) or { return }
	graph.subscribers << subscriber
	repo.initial_graph_data[key] = graph.clone()
}

pub fn (mut repo Repository) append_initial_graph_commits(source LogSource, order LogOrder, commits []InitialGraphCommitData, mut cx GitContext) {
	key := graph_key(&source, order)
	mut graph := repo.get_graph_data(source.clone(), order) or {
		cx.emit(HostEffect{ kind: 'debug.error', message: "This task should be dropped if data doesn't exist" })
		return
	}
	for subscriber in graph.subscribers {
		cx.emit(HostEffect{
			kind:          'graph.subscriber_chunk'
			id:            subscriber
			repository_id: repo.snapshot_data.id
			payload:       json2.encode(commits.clone(),
				escape_unicode: true
				time_as_unix:   true
			)
		})
	}
	for commit in commits {
		graph.commit_oid_to_index[commit.sha] = graph.commit_data.len
		graph.commit_data << commit.clone()
	}
	count := graph.commit_data.len
	repo.initial_graph_data[key] = graph.clone()
	repo.emit_repository_event(RepositoryEvent{ kind: .graph_count_updated, log_source: source, log_order: order, count: count }, mut cx)
}

pub fn (mut repo Repository) local_git_graph_data(source LogSource, order LogOrder, mut cx GitContext) u64 {
	return repo.native_request('git.initial_graph_data', RepositoryRequest{
		log_source: source.clone()
		log_order:  order
		data:       {
			'repository_state_key': repo.graph_state_key(&source, order)
		}
	}, mut cx)
}

pub fn (mut repo Repository) remote_git_graph_data(source LogSource, order LogOrder, mut cx GitContext) u64 {
	return repo.native_request('rpc.GetInitialGraphData', RepositoryRequest{
		log_source: source.clone()
		log_order:  order
		data:       {
			'repository_state_key': repo.graph_state_key(&source, order)
		}
		payload:    json2.encode(log_source_to_proto(source),
			escape_unicode: true
			time_as_unix:   true
		)
	}, mut cx)
}

fn (mut repo Repository) advance_graphs(mut cx GitContext) {
	keys := repo.initial_graph_data.keys()
	for key in keys {
		mut graph := repo.initial_graph_data[key].clone()
		if !graph.loading || graph.native_request_id != 0 { continue }
		state := repository_captured_state(graph.state_key, &repo.state, mut cx) or { continue }
		if !state.ready { continue }
		source := repo.graph_sources[key].clone()
		order := repo.graph_orders[key]
		if failure := state.failure {
			repo.complete_graph_chunk(source, order, graph.generation, []InitialGraphCommitData{}, true, failure, mut cx)
			continue
		}
		graph.native_request_id = if state.kind == .local {
			repo.local_git_graph_data(source, order, mut cx)
		} else {
			repo.remote_git_graph_data(source, order, mut cx)
		}
		repo.initial_graph_data[key] = graph.clone()
	}
	search_ids := repo.search_operations.keys()
	for id in search_ids {
		mut search := repo.search_operations[id].clone()
		if search.started || search.closed { continue }
		state := repository_captured_state(search.state_key, &repo.state, mut cx) or { continue }
		if !state.ready { continue }
		if failure := state.failure {
			repo.receive_search_chunk(id, []string{}, true, 'failed to get repository state for commit search: ' + failure, mut cx)
			continue
		}
		method := if state.kind == .local { 'git.search_commits' } else { 'rpc.SearchCommits' }
		mut request := search.request.clone()
		request.data['repository_state_key'] = search.state_key.clone()
		request.data['backend_id'] = state.local.backend_id.str()
		payload := if state.kind == .local {
			json2.encode(request.clone(), escape_unicode: true, time_as_unix: true)
		} else {
			json2.encode(repository_rpc_payload(method.clone(), &request, repo.snapshot_data.id, state.remote.project_id),
				escape_unicode: true
				time_as_unix:   true
			)
		}
		cx.request(HostRequest{ id: id, kind: method, repository_id: repo.snapshot_data.id, project_id: state.remote.project_id, client_id: state.remote.client_id, backend_id: state.local.backend_id, fs_id: state.local.fs_id, payload: payload })

		search.started = true
		repo.search_operations[id] = search.clone()
	}
}

pub fn (mut repo Repository) complete_graph_chunk(source LogSource, order LogOrder, generation u64, commits []InitialGraphCommitData, done bool, failure ?string, mut cx GitContext) {
	key := graph_key(&source, order)
	mut graph := repo.get_graph_data(source.clone(), order) or { return }
	if graph.generation != generation || !graph.loading { return }
	if commits.len > 0 || (!done && failure == none) {
		repo.append_initial_graph_commits(source.clone(), order, commits, mut cx)
		graph = repo.get_graph_data(source.clone(), order) or { return }
	}
	if !done && failure == none { return }
	graph.loading = false
	had_error := failure != none
	if message := failure {
		for subscriber in graph.subscribers {
			cx.emit(HostEffect{ kind: 'graph.subscriber_error', id: subscriber, message: message.clone() })
		}
	}
	graph.error = failure
	graph.subscribers.clear()
	repo.initial_graph_data[key] = graph.clone()
	repo.emit_repository_event(RepositoryEvent{
		kind:       if !had_error {
			.graph_fully_loaded
		} else {
			.graph_loading_error
		}
		log_source: source
		log_order:  order
	}, mut cx)
}

pub fn (mut repo Repository) complete_remote_graph_chunk(source LogSource, order LogOrder, generation u64, commits []ProtoInitialGraphCommit, done bool, failure ?string, mut cx GitContext) {
	mut values := []InitialGraphCommitData{}
	for commit in commits {
		values << initial_graph_commit_from_proto(commit) or {
			repo.complete_graph_chunk(source, order, generation, []InitialGraphCommitData{}, true, err.msg(), mut cx)
			return
		}
	}
	repo.complete_graph_chunk(source, order, generation, values, done, failure, mut cx)
}

pub fn (mut repo Repository) search_commits(request RepositoryRequest, mut cx GitContext) u64 {
	id := cx.allocate_id()
	repo.search_operations[id] = SearchState{ request: request.clone(), state_key: repo.state_key() }
	repo.advance_graphs(mut cx)
	return id
}

pub fn (mut repo Repository) receive_search_chunk(id u64, shas []string, done bool, failure ?string, mut cx GitContext) {
	mut search := repo.search_snapshot(id) or { return }
	if search.closed { return }
	mut values := []string{}
	for sha in shas {
		values << oid_from_str(sha) or {
			search.closed = true
			repo.search_operations[id] = search.clone()
			repo.search_chunks << SearchChunk{ request_id: id, shas: values.clone(), done: true }
			return
		}
	}
	if message := failure { cx.emit(HostEffect{ kind: 'log.error', message: message.clone() }) }
	closed := done || failure != none
	search.closed = closed
	repo.search_operations[id] = search.clone()
	repo.search_chunks << SearchChunk{ request_id: id, shas: values, done: closed, failure: failure }
}

pub fn (mut repo Repository) fetch_commit_data(sha string, await_result bool, mut cx GitContext) CommitDataState {
	if existing := repo.commit_data_snapshot(sha.clone()) {
		if existing.kind == .loading && existing.request_id == none && await_result {
			id := cx.allocate_id()
			repo.get_handler(mut cx)
			repo.commit_handler.completion_senders[sha] << id
			repo.commit_data[sha] = CommitDataState{ kind: .loading, request_id: id }
		}
		return repo.commit_data_snapshot(sha.clone()) or { CommitDataState{ kind: .loading } }
	}
	id := if await_result { ?u64(cx.allocate_id()) } else { ?u64(none) }
	repo.commit_data[sha] = CommitDataState{ kind: .loading, request_id: id }
	repo.get_handler(mut cx)
	if subscriber := id { repo.commit_handler.completion_senders[sha] << subscriber }
	if repo.commit_handler.input_closed {
		repo.commit_handler.completion_senders.delete(sha)
		repo.commit_data.delete(sha)
		return CommitDataState{ kind: .loading }
	}
	repo.commit_handler.queue << sha.clone()
	repo.commit_handler.batch_deadline_ms = cx.now_ms + 5
	if sha !in repo.commit_handler.pending_requests {
		repo.commit_handler.pending_requests << sha.clone()
	}
	repo.advance_commit_data_reader(mut cx)
	return repo.commit_data_snapshot(sha.clone()) or { CommitDataState{ kind: .loading } }
}

pub fn (mut repo Repository) get_handler(mut cx GitContext) CommitDataHandler {
	if repo.commit_handler.kind == .closed {
		repo.commit_handler = repo.open_commit_data_handler(mut cx)
	}
	return repo.commit_handler.clone()
}

pub fn (repo &Repository) open_commit_data_handler(mut cx GitContext) CommitDataHandler {
	id := cx.allocate_id()
	return CommitDataHandler{ kind: .open, generation: id, request_id: id, idle_deadline_ms: cx.now_ms + 10000, batch_deadline_ms: cx.now_ms + 5, state_key: repo.state_key() }
}

pub fn (mut repo Repository) receive_commit_data_request() ?string {
	if repo.commit_handler.queue.len == 0 { return none }
	sha := repo.commit_handler.queue[0].clone()
	repo.commit_handler.queue.delete(0)
	return sha
}

pub fn (mut repo Repository) get_next_request(mut cx GitContext) NextCommitDataRequest {
	if repo.commit_handler.queue.len == 0 {
		return NextCommitDataRequest{
			kind: if repo.commit_handler.input_closed {
				.closed
			} else if cx.now_ms >= repo.commit_handler.batch_deadline_ms {
				.idle
			} else {
				.pending
			}
		}
	}
	if repo.commit_handler.queue.len < 64 && !repo.commit_handler.input_closed && cx.now_ms < repo.commit_handler.batch_deadline_ms {
		return NextCommitDataRequest{ kind: .pending }
	}
	mut shas := []string{}
	for shas.len < 64 && repo.commit_handler.queue.len > 0 {
		sha := repo.receive_commit_data_request() or { break }
		shas << sha
	}
	id := repo.native_request('rpc.GetCommitData', RepositoryRequest{
		paths: shas.clone()
		data:  {
			'repository_state_key': repo.commit_handler.state_key.clone()
		}
	}, mut cx)
	repo.commit_handler.in_flight[id] = shas
	repo.commit_handler.batch_deadline_ms = cx.now_ms + 5
	return NextCommitDataRequest{ kind: .request, request_id: id }
}

pub fn (mut repo Repository) local_commit_data_reader(mut cx GitContext) {
	if repo.commit_handler.reader_id == 0 {
		if repo.commit_handler.read_request_id == 0 {
			repo.commit_handler.read_request_id = repo.native_request('git.commit_data_reader', RepositoryRequest{
				data: {
					'repository_state_key': repo.commit_handler.state_key.clone()
				}
			}, mut cx)
			return
		}
		reply := cx.take_reply(repo.commit_handler.read_request_id) or { return }
		result := repo_reply_result(reply) or {
			cx.emit(HostEffect{ kind: 'log.error', message: 'failed to create commit data reader: ' + err.msg() })
			repo.close_commit_data_handler(mut cx)
			return
		}
		repo.commit_handler.reader_id = result.id
		repo.commit_handler.read_request_id = 0
	}
	for repo.commit_handler.queue.len > 0 {
		sha := repo.receive_commit_data_request() or { break }
		id := repo.native_request('git.commit_data_reader.read', RepositoryRequest{
			revision: sha.clone()
			name:     repo.commit_handler.reader_id.str()
			data:     {
				'repository_state_key': repo.commit_handler.state_key.clone()
			}
		}, mut cx)
		repo.commit_handler.in_flight[id] = [sha]
		repo.commit_handler.idle_deadline_ms = cx.now_ms + 10000
	}
}

pub fn (mut repo Repository) remote_commit_data_reader(mut cx GitContext) {
	for {
		next := repo.get_next_request(mut cx)
		if next.kind != .request {
			if next.kind == .idle && repo.commit_handler.in_flight.len > 0 {
				repo.commit_handler.batch_deadline_ms = cx.now_ms + 5
			}
			break
		}
	}
}

fn (mut repo Repository) advance_commit_data_reader(mut cx GitContext) {
	if repo.commit_handler.kind != .open { return }
	state := repository_captured_state(repo.commit_handler.state_key, &repo.state, mut cx) or { return }
	if !state.ready { return }
	if failure := state.failure {
		cx.emit(HostEffect{ kind: 'log.error', message: 'failed to get repository state: ' + failure })
		repo.close_commit_data_handler(mut cx)
		return
	}
	// Remote select_biased admits ready request batches before responses. Local
	// select_biased gives completed reads priority over incoming requests.
	if state.kind == .remote { repo.remote_commit_data_reader(mut cx) }
	ids := repo.commit_handler.in_flight.keys()
	for id in ids {
		reply := cx.take_reply(id) or { continue }
		shas := repo.commit_handler.in_flight[id].clone()
		repo.commit_handler.in_flight.delete(id)
		if state.kind == .local && repo.commit_handler.in_flight.len == 0 {
			repo.commit_handler.idle_deadline_ms = cx.now_ms + 10000
		}
		if state.kind == .local {
			result := repo_reply_result(reply) or {
				cx.emit(HostEffect{ kind: 'log.error', message: 'failed to read commit data for ' + shas.join(', ') + ': ' + err.msg() })
				continue
			}
			if data := result.commit_data {
				repo.deliver_commit_data(repo.commit_handler.generation, shas[0], data, mut cx)
			}
		} else {
			if reply.failure != none || reply.cancelled { continue }
			response := json2.decode[RpcCommitDataResponse](reply.payload) or { continue }
			for value in response.commits {
				data := commit_data_from_proto(value) or { continue }
				repo.deliver_commit_data(repo.commit_handler.generation, data.sha.clone(), data, mut cx)
			}
		}
	}
	if state.kind == .local {
		repo.local_commit_data_reader(mut cx)
	}
	if repo.commit_handler.in_flight.len == 0 && repo.commit_handler.queue.len == 0 {
		if (state.kind == .local && cx.now_ms >= repo.commit_handler.idle_deadline_ms) || (state.kind == .remote && (repo.commit_handler.input_closed || cx.now_ms >= repo.commit_handler.batch_deadline_ms)) {
			repo.close_commit_data_handler(mut cx)
		}
	}
}

pub fn (mut repo Repository) deliver_commit_data(generation u64, sha string, data CommitData, mut cx GitContext) {
	if repo.commit_handler.kind != .open || repo.commit_handler.generation != generation { return }
	if existing := repo.commit_data_snapshot(sha.clone()) {
		assert existing.kind != .loaded, 'We should never overwrite commit data'
	}
	repo.commit_handler.pending_requests = repo.commit_handler.pending_requests.filter(it != sha)
	if subscribers := repo.commit_handler.completion_senders[sha] {
		for subscriber in subscribers {
			cx.complete(subscriber, HostReply{ payload: json2.encode(data.clone()) })
		}
	}
	repo.commit_handler.completion_senders.delete(sha)
	repo.commit_data[sha] = CommitDataState{ kind: .loaded, value: data.clone() }
	repo.commit_handler.idle_deadline_ms = cx.now_ms + 10000
	repo.notify(mut cx)
}

pub fn (mut repo Repository) close_commit_data_handler(mut cx GitContext) {
	for sha in repo.commit_handler.pending_requests { repo.commit_data.delete(sha) }
	for _, subscribers in repo.commit_handler.completion_senders {
		for id in subscribers { cx.complete(id, HostReply{ cancelled: true }) }
	}
	if repo.commit_handler.reader_id != 0 {
		cx.emit(HostEffect{ kind: 'git.commit_data_reader.close', repository_id: repo.snapshot_data.id, payload: repo.commit_handler.reader_id.str() })
	}
	repo.commit_handler = CommitDataHandler{}
}

fn (repo &Repository) graph_state_key(source &LogSource, order LogOrder) string {
	if graph := repo.initial_graph_data[graph_key(source, order)] { return graph.state_key.clone() }
	return repo.state_key()
}

// A closed native unbounded receiver reports the failed try_send here; the
// source removes that subscription immediately and does not retry delivery.
pub fn (mut repo Repository) graph_subscriber_closed(subscriber_id u64) {
	for key in repo.initial_graph_data.keys() {
		mut graph := repo.initial_graph_data[key].clone()
		graph.subscribers = graph.subscribers.filter(it != subscriber_id)
		repo.initial_graph_data[key] = graph.clone()
	}
}

pub fn (repo &Repository) commit_data_snapshot(sha string) ?CommitDataState {
	if value := repo.commit_data[sha] { return value.clone() }
	return none
}

fn (repo &Repository) search_snapshot(id u64) ?SearchState {
	if value := repo.search_operations[id] { return value.clone() }
	return none
}
