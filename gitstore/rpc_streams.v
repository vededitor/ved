// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

fn (mut stream RpcStream) append_graph_chunks(commits []InitialGraphCommitData) {
	for start := 0; start < commits.len; start += 1000 {
		end := if start + 1000 < commits.len { start + 1000 } else { commits.len }
		values := commits[start..end].map(initial_graph_commit_to_proto(&it))
		stream.chunks << RpcStreamChunk{ payload: json2.encode(RpcGraphResponse{ commits: values }) }
	}
}

fn (mut store GitStore) begin_rpc_stream(kind string, envelope RpcEnvelope, mut cx GitContext) !u64 {
	p := envelope.payload.clone()
	mut repo := store.repository_for_request(p.repository_id)!
	value := p.log_source or {
		return error(if kind == 'search_commits' {
			'missing search commit log source'
		} else {
			'missing initial graph data log source'
		})
	}
	source := log_source_from_proto(value)!
	id := cx.allocate_id()
	mut stream := RpcStream{ id: id, kind: kind, repository_id: p.repository_id, log_source: source.clone() }
	if kind == 'search_commits' {
		stream.child_id = repo.search_commits(RepositoryRequest{ log_source: source, query: p.query.clone(), case_sensitive: p.case_sensitive }, mut cx)
	} else {
		// Generated protobuf accessors map an unrecognized enum to DATE_ORDER.
		order := log_order_from_proto(if p.log_order in [0, 1, 2, 3] { p.log_order } else { 0 })!
		stream.log_order = order
		response := repo.graph_data(source.clone(), order, 0, max_int, mut cx)
		if response.is_loading { repo.subscribe_graph(source.clone(), order, id, mut cx) }
		if graph := repo.get_graph_data(source, order) {
			stream.graph_generation = graph.generation
		}
		if failure := response.error {
			stream.chunks << RpcStreamChunk{ failure: failure }
			stream.closed = true
		} else {
			stream.append_graph_chunks(response.commits)
			stream.closed = !response.is_loading
		}
	}
	store.repositories[p.repository_id] = repo.clone()
	store.rpc_streams[id] = stream.clone()
	return id
}

pub fn (store &GitStore) rpc_stream(id u64) ?RpcStream {
	if stream := store.rpc_streams[id] { return stream.clone() }
	return none
}

pub fn (mut store GitStore) take_rpc_stream_chunks(id u64) []RpcStreamChunk {
	mut stream := store.rpc_stream(id) or { return []RpcStreamChunk{} }
	chunks := stream.chunks.clone()
	stream.chunks.clear()
	store.rpc_streams[id] = stream.clone()
	return chunks
}

pub fn (mut store GitStore) cancel_rpc_stream(id u64) {
	mut stream := store.rpc_stream(id) or { return }
	stream.cancelled = true
	stream.closed = true
	stream.chunks.clear()
	stream.shas.clear()
	if stream.kind == 'get_initial_graph_data' {
		if mut repo := store.repository(stream.repository_id) {
			repo.graph_subscriber_closed(id)
			store.repositories[stream.repository_id] = repo.clone()
		}
	}
	store.rpc_streams[id] = stream.clone()
}

fn (mut store GitStore) advance_rpc_streams(mut cx GitContext) {
	// Dropping the response receiver also closes the search producer's output.
	// Stop its native stream once; graph loading itself remains shared/cached.
	for id in store.rpc_streams.keys() {
		stream := store.rpc_stream(id) or { continue }
		if !stream.cancelled || stream.kind != 'search_commits' { continue }
		mut repo := store.repository(stream.repository_id) or { continue }
		if original := (&repo).search_operations[stream.child_id] {
			if original.closed { continue }
			mut search := original.clone()
			search.closed = true
			repo.search_operations[stream.child_id] = search.clone()
			if search.started {
				cx.emit(HostEffect{ kind: 'task.cancel', id: stream.child_id, repository_id: stream.repository_id })
			}
			store.repositories[stream.repository_id] = repo.clone()
		}
	}
	// Repository graph senders retain their events in the host effect ledger.
	// This cursor delivers each queued message exactly once to the translated
	// stream, including chunks emitted before the repository loading flag drops.
	end := cx.effects.len
	for i := store.effect_cursor; i < end; i++ {
		effect := cx.effects[i].clone()
		if effect.kind !in ['graph.subscriber_chunk', 'graph.subscriber_error'] { continue }
		mut stream := store.rpc_stream(effect.id) or { continue }
		if stream.closed || stream.cancelled { continue }
		if effect.kind == 'graph.subscriber_error' {
			stream.chunks << RpcStreamChunk{ failure: effect.message.clone() }
			stream.closed = true
		} else {
			commits := json2.decode[[]InitialGraphCommitData](effect.payload) or {
				stream.chunks << RpcStreamChunk{ failure: err.msg() }
				stream.closed = true
				store.rpc_streams[stream.id] = stream.clone()
				continue
			}
			stream.append_graph_chunks(commits)
		}
		store.rpc_streams[stream.id] = stream.clone()
	}
	store.effect_cursor = end
	for repository_id in store.repositories.keys() {
		mut repo := store.repository(repository_id) or { continue }
		chunks := repo.search_chunks.clone()
		repo.search_chunks.clear()
		store.repositories[repository_id] = repo.clone()
		for chunk in chunks {
			for id in store.rpc_streams.keys() {
				mut stream := store.rpc_stream(id) or { continue }
				if stream.kind != 'search_commits' || stream.repository_id != repository_id || stream.child_id != chunk.request_id || stream.closed {
					continue
				}
				stream.shas << chunk.shas.clone()
				for stream.shas.len >= 100 {
					batch := stream.shas[..100].clone()
					stream.shas = stream.shas[100..].clone()
					stream.chunks << RpcStreamChunk{ payload: json2.encode(RpcSearchResponse{ shas: batch }) }
				}
				if chunk.done {
					if stream.shas.len > 0 {
						stream.chunks << RpcStreamChunk{ payload: json2.encode(RpcSearchResponse{ shas: stream.shas.clone() }) }
						stream.shas.clear()
					}
					stream.closed = true
				}
				store.rpc_streams[id] = stream.clone()
			}
		}
	}
	for id in store.rpc_streams.keys() {
		mut stream := store.rpc_stream(id) or { continue }
		if stream.closed || stream.kind != 'get_initial_graph_data' { continue }
		repo := store.repository(stream.repository_id) or {
			stream.closed = true
			store.rpc_streams[id] = stream.clone()
			continue
		}
		graph := repo.get_graph_data(stream.log_source, stream.log_order) or {
			stream.closed = true
			store.rpc_streams[id] = stream.clone()
			continue
		}
		if !graph.loading || graph.generation != stream.graph_generation {
			stream.closed = true
			store.rpc_streams[id] = stream.clone()
		}
	}
}
