module lspstore

import json2

pub fn (mut store LspStore) update_last_formatting_failure(failure ?string) {
	if message := failure {
		store.last_formatting_failure = message.split_into_lines().join(' ')
	} else {
		store.last_formatting_failure = none
	}
}

pub fn (mut store LspStore) cleanup_lsp_data(server_id u64) {
	store.lsp_server_capabilities.delete(server_id)
	store.lsp_server_initial_capabilities.delete(server_id)
	store.lsp_server_text_document_registrations.delete(server_id)
	store.semantic_stylizers.delete(server_id)
	for buffer_id, original in store.lsp_data.clone() {
		mut data := original.clone()
		data.remove_server_data(server_id)
		store.lsp_data[buffer_id] = data
	}
	for buffer_id, original in store.hint_chunks.clone() {
		mut chunks := original.clone()
		for mut chunk in chunks {
			chunk.hints.delete(server_id)
			chunk.fetched_servers = chunk.fetched_servers.filter(it != server_id)
		}
		store.hint_chunks[buffer_id] = chunks
	}
	if store.mode == .local {
		store.local.buffer_pull_diagnostics_result_ids.delete(server_id)
		store.local.workspace_pull_diagnostics_result_ids.delete(server_id)
		for buffer_id, original in store.local.buffers_opened_in_servers.clone() {
			mut servers := original.clone()
			servers.delete(server_id)
			store.local.buffers_opened_in_servers[buffer_id] = servers
		}
	}
}

pub fn (mut store LspStore) cleanup_buffer_lsp_data(buffer_id u64) {
	store.lsp_data.delete(buffer_id)
	store.buffer_reload_tasks.delete(buffer_id)
	store.hint_chunks.delete(buffer_id)
}

pub fn (mut store LspStore) current_lsp_data(buffer_id u64) ?BufferLspData {
	if buffer_id !in store.lsp_data { return none }
	return store.lsp_data[buffer_id].clone()
}

pub fn (mut store LspStore) latest_lsp_data(buffer_id u64, cx &LspContext) BufferLspData {
	buffer := cx.buffers[buffer_id] or { return BufferLspData{} }
	if buffer_id !in store.lsp_data { store.lsp_data[buffer_id] = BufferLspData.new(buffer_id, cx) }
	mut data := store.lsp_data[buffer_id].clone()
	if !version_observes(data.version_vector, buffer.version_vector) {
		for _, running in data.lsp_requests {
			for _, query_id in running {
				if mut query := store.local_queries[query_id] {
					query.cancelled = true
					store.local_queries[query_id] = query
				}
			}
		}
		data.reset_for_newer_buffer_version(buffer_id, cx)
		store.hint_chunks.delete(buffer_id)
		store.lsp_data[buffer_id] = data
	}
	return store.lsp_data[buffer_id].clone()
}

pub fn (mut store LspStore) wait_for_buffer_version(buffer_id u64, required map[u64]u64, mut cx LspContext) !u64 {
	if buffer_id == 0 { return error('invalid buffer id') }
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	id := cx.allocate_id()
	store.version_waits[id] = VersionWait{ id: id, buffer_id: buffer_id, version: buffer.version, version_vector: required.clone(), ready: version_observes(buffer.version_vector, required) }
	return id
}

pub fn (mut store LspStore) poll_buffer_version(id u64, cx &LspContext) !Pending[BufferSnapshot] {
	mut wait := store.version_waits[id] or { return error('unknown version wait') }
	buffer := cx.buffers[wait.buffer_id] or { return error('buffer is not open') }
	if !version_observes(buffer.version_vector, wait.version_vector) {
		return Pending[BufferSnapshot]{}
	}
	wait.ready = true
	wait.version = buffer.version
	store.version_waits[id] = wait
	return Pending[BufferSnapshot]{ value: buffer.snapshot() }
}

fn query_key(method string, server_id ?u64, sender_id u64) string {
	return json2.encode([method, json2.encode(server_id), sender_id.str()])
}

pub fn (mut store LspStore) deduplicate_range_based_lsp_requests(envelope RpcEnvelope, range LspRange, mut cx LspContext) !u64 {
	buffer := cx.buffers[envelope.buffer_id] or { return error('buffer is not open') }
	if !version_observes(buffer.version_vector, envelope.version_vector) {
		id := store.wait_for_buffer_version(envelope.buffer_id, envelope.version_vector, mut cx)!
		return id
	}
	store.latest_lsp_data(envelope.buffer_id, cx)
	chunks := store.applicable_inlay_chunks(envelope.buffer_id, [range], mut cx)
	if chunks.len != 1 { return 0 }
	server_id := if envelope.server_id == 0 { ?u64(none) } else { ?u64(envelope.server_id) }
	key := query_key(envelope.method, server_id, envelope.sender_id)
	chunk_key := '${chunks[0].start}:${chunks[0].end}'
	mut data := store.lsp_data[envelope.buffer_id].clone()
	mut chunks_by_key := data.chunk_lsp_requests[key].clone()
	previous := chunks_by_key[chunk_key].clone()
	mut running := data.lsp_requests[key].clone()
	for previous_id, _ in previous {
		if task_id := running[previous_id] { store.cancel_local_query(task_id, mut cx) }
		running.delete(previous_id)
	}
	chunks_by_key[chunk_key] = {
		envelope.request_id: u64(1)
	}
	data.chunk_lsp_requests[key.clone()] = chunks_by_key
	data.lsp_requests[key] = running
	store.lsp_data[envelope.buffer_id] = data
	return 0
}

pub fn (mut store LspStore) query_lsp_locally(envelope RpcEnvelope, mut cx LspContext) !u64 {
	if envelope.buffer_id == 0 || envelope.buffer_id !in cx.buffers {
		return error('buffer is not open')
	}
	id := cx.allocate_id()
	store.local_queries[id] = LocalQuery{
		id:             id
		buffer_id:      envelope.buffer_id
		buffer_version: envelope.version
		version_vector: envelope.version_vector
		server_id:      if envelope.server_id == 0 {
			?u64(none)
		} else {
			?u64(envelope.server_id)
		}
		sender_id:      envelope.sender_id
		request_id:     envelope.request_id
		method:         envelope.method
		payload:        envelope.payload
		range:          envelope.range
		position:       envelope.position
		stop_previous:  envelope.stop_previous
	}
	store.resume_local_query(id, mut cx)!
	return id
}

fn (mut store LspStore) cache_local_query(query &LocalQuery, mut cx LspContext) {
	store.latest_lsp_data(query.buffer_id, cx)
	key := query_key(query.method, query.server_id, query.sender_id)
	mut data := store.lsp_data[query.buffer_id].clone()
	mut running := data.lsp_requests[key].clone()
	if query.stop_previous {
		for _, previous in running {
			if previous != query.id { store.cancel_local_query(previous, mut cx) }
		}
		running.clear()
	}
	running[query.request_id] = query.id
	data.lsp_requests[key] = running
	store.lsp_data[query.buffer_id] = data
}

pub fn (mut store LspStore) cancel_local_query(id u64, mut cx LspContext) {
	mut query := store.local_queries[id] or { return }
	if query.complete || query.cancelled { return }
	query.cancelled = true
	if query.transport_id != 0 { cx.cancel_request(query.transport_id) }
	if query.operation_id != 0 { store.cancel_request_operation(query.operation_id, mut cx) }
	store.local_queries[id] = query
}

pub fn (mut store LspStore) resume_local_query(id u64, mut cx LspContext) !bool {
	mut query := store.local_queries[id] or { return error('unknown local query') }
	if query.cancelled { return true }
	if query.complete { return true }
	buffer := cx.buffers[query.buffer_id] or { return error('buffer is not open') }
	if !query.started {
		if !version_observes(buffer.version_vector, query.version_vector) { return false }
		query.buffer_version = buffer.version
		query.version_vector = buffer.version_vector.clone()
		if range := query.range {
			store.deduplicate_range_based_lsp_requests(RpcEnvelope{ buffer_id: query.buffer_id, server_id: query.server_id or { 0 }, sender_id: query.sender_id, request_id: query.request_id, method: query.method.clone(), version_vector: query.version_vector.clone() }, range, mut cx)!
		}
		if server_id := query.server_id {
			query.transport_id = store.request_lsp(query.buffer_id, server_id, query.method.clone(), query.payload.clone(), mut cx)!
		} else {
			query.operation_id = store.request_multiple_lsp_locally(query.buffer_id, query.position, query.method.clone(), query.payload.clone(), mut cx)!
		}
		query.started = true
		store.local_queries[id] = query.clone()
		store.cache_local_query(&query, mut cx)
	}
	mut response := map[u64]string{}
	if query.operation_id != 0 {
		operation := store.poll_request_operation(query.operation_id, mut cx)!
		completed := operation.value or { return false }
		for child in completed.children {
			if child.error == '' { response[child.server_id] = child.result.clone() }
		}
	} else if query.transport_id != 0 {
		mut response_error := ''
		result := cx.request_result(query.transport_id) or {
			response_error = err.msg()
			Pending[string]{}
		}
		if response_error == '' {
			value := result.value or { return false }
			response[query.server_id or { 0 }] = value
		} else if should_log_lsp_request_failure(response_error) {
			cx.log('Error handling response for request ${query.method}: ${response_error}')
		}
	}
	if store.downstream_client_connected {
		cx.emit('proto.LspQueryResponse', store.downstream_project_id, {
			'sender_id':      query.sender_id.str()
			'request_id':     query.request_id.str()
			'responses':      json2.encode(response)
			'version_vector': json2.encode(query.version_vector.clone())
		})
	}
	query.complete = true
	store.local_queries[id] = query
	return true
}

pub fn (mut store LspStore) serve_lsp_query(envelope RpcEnvelope, fetch_operation_id u64, mut cx LspContext) u64 {
	if !store.downstream_client_connected { return 0 }
	id := cx.allocate_id()
	query := LocalQuery{
		id:             id
		buffer_id:      envelope.buffer_id
		buffer_version: envelope.version
		version_vector: envelope.version_vector
		server_id:      if envelope.server_id == 0 {
			?u64(none)
		} else {
			?u64(envelope.server_id)
		}
		sender_id:      envelope.sender_id
		request_id:     envelope.request_id
		method:         envelope.method
		operation_id:   fetch_operation_id
		started:        true
		stop_previous:  envelope.stop_previous
	}
	store.local_queries[id] = query.clone()
	store.cache_local_query(&query, mut cx)
	return id
}

// Feature refresh implementations live in other project modules upstream.
// These typed adapters invalidate the shared snapshot and notify the host cache.
pub fn (mut store LspStore) refresh_inlay_hints(server_id u64, mut cx LspContext) {
	for buffer_id, original in store.hint_chunks.clone() {
		mut chunks := original.clone()
		for mut chunk in chunks {
			chunk.fetched_servers = chunk.fetched_servers.filter(it != server_id)
		}
		store.hint_chunks[buffer_id] = chunks
	}
	for buffer_id, original in store.lsp_data.clone() {
		mut data := original.clone()
		data.inlay_hints.fetched_servers = data.inlay_hints.fetched_servers.filter(it != server_id)
		store.lsp_data[buffer_id] = data
	}
	cx.emit('RefreshInlayHints', server_id, {})
	if store.downstream_client_connected {
		cx.emit('proto.RefreshInlayHints', store.downstream_project_id, {
			'server_id':  server_id.str()
			'request_id': next_wire_refresh_request_id().str()
		})
	}
}

pub fn (mut store LspStore) refresh_inlay_hints_on_work_end(server_id u64, mut cx LspContext) {
	store.refresh_inlay_hints(server_id, mut cx)
}

pub fn (mut store LspStore) refresh_semantic_tokens(server_id u64, mut cx LspContext) {
	store.refresh_feature_cache('semantic_tokens', server_id, mut cx)
}

pub fn (mut store LspStore) refresh_code_lens(server_id ?u64, mut cx LspContext) {
	store.refresh_feature_cache('code_lens', server_id, mut cx)
}

pub fn (mut store LspStore) refresh_document_colors(server_id ?u64, mut cx LspContext) {
	store.refresh_feature_cache('document_colors', server_id, mut cx)
}

pub fn (mut store LspStore) refresh_document_links(server_id ?u64, mut cx LspContext) {
	store.refresh_feature_cache('document_links', server_id, mut cx)
}

pub fn (mut store LspStore) refresh_folding_ranges(server_id ?u64, mut cx LspContext) {
	store.refresh_feature_cache('folding_ranges', server_id, mut cx)
}

pub fn (mut store LspStore) refresh_document_symbols(server_id ?u64, mut cx LspContext) {
	store.refresh_feature_cache('document_symbols', server_id, mut cx)
}

fn refresh_server_cache(mut cache ServerDataCache, server_id ?u64) {
	if id := server_id { cache.fetched_servers.delete(id) } else { cache.fetched_servers.clear() }
	cache.update = none
}

fn (mut store LspStore) refresh_feature_cache(feature string, server_id ?u64, mut cx LspContext) {
	for buffer_id, original in store.lsp_data.clone() {
		mut data := original.clone()
		match feature {
			'semantic_tokens' {
				if mut cache := data.semantic_tokens {
					refresh_server_cache(mut cache, server_id)
					data.semantic_tokens = cache
				}
			}
			'code_lens' {
				if mut cache := data.code_lens {
					refresh_server_cache(mut cache, server_id)
					data.code_lens = cache
				}
			}
			'document_colors' {
				if mut cache := data.document_colors {
					refresh_server_cache(mut cache, server_id)
					data.document_colors = cache
				}
			}
			'document_links' {
				if mut cache := data.document_links {
					refresh_server_cache(mut cache, server_id)
					data.document_links = cache
				}
			}
			'folding_ranges' {
				if mut cache := data.folding_ranges {
					refresh_server_cache(mut cache, server_id)
					data.folding_ranges = cache
				}
			}
			'document_symbols' {
				if mut cache := data.document_symbols {
					refresh_server_cache(mut cache, server_id)
					data.document_symbols = cache
				}
			}
			else {}
		}
		store.lsp_data[buffer_id] = data
	}
	cx.emit('feature.refresh', server_id or { 0 }, {
		'feature': feature.clone()
	})
	if store.downstream_client_connected {
		cx.emit('proto.FeatureRefresh', store.downstream_project_id, {
			'feature':    feature
			'server_id':  json2.encode(server_id)
			'request_id': next_wire_refresh_request_id().str()
		})
	}
}
