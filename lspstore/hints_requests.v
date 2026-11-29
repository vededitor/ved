module lspstore

import json2

pub struct InlayHintCache implements IClone {
pub mut:
	chunks          []InlayChunk
	fetched_servers []u64
	hint_resolves   map[u64]u64
}

pub fn (mut cache InlayHintCache) clear() {
	cache.chunks.clear()
	cache.fetched_servers.clear()
	cache.hint_resolves.clear()
}

pub fn (mut cache InlayHintCache) remove_server_data(server_id u64) {
	cache.fetched_servers = cache.fetched_servers.filter(it != server_id)
	mut removed := []u64{}
	for i in 0 .. cache.chunks.len {
		for hint in cache.chunks[i].hints[server_id] { removed << hint.id }
		cache.chunks[i].hints.delete(server_id)
		cache.chunks[i].fetched_servers = cache.chunks[i].fetched_servers.filter(it != server_id)
	}
	for hint_id in removed { cache.hint_resolves.delete(hint_id) }
}

pub fn (mut store LspStore) applicable_inlay_chunks(buffer_id u64, ranges []LspRange, mut cx LspContext) []RowRange {
	buffer := cx.buffers[buffer_id] or { return []RowRange{} }
	row_count := buffer.text.count('\n') + 1
	mut result := []RowRange{}
	for start := 0; start < row_count; start += 50 {
		end := if start + 50 < row_count { start + 50 } else { row_count }
		for range in ranges {
			if range.start.row < end && range.end.row >= start {
				result << RowRange{ start: start, end: end }
				break
			}
		}
	}
	return result
}

pub fn (mut store LspStore) invalidate_inlay_hints(buffer_ids []u64) {
	for buffer_id in buffer_ids {
		store.hint_chunks.delete(buffer_id)
		if mut data := store.lsp_data[buffer_id] {
			data.inlay_hints.clear()
			store.lsp_data[buffer_id] = data
		}
	}
}

pub fn (mut store LspStore) inlay_hints(buffer_id u64, ranges []LspRange, refresh_server ?u64, known_version ?u64, known_chunks []RowRange, mut cx LspContext) !map[string]u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	current_servers := store.language_server_ids_for_request(buffer_id, 'textDocument/inlayHint', cx)
	mut existing := store.hint_chunks[buffer_id].clone()
	if existing.len > 0 && existing[0].version != buffer.version { existing.clear() }
	for i in 0 .. existing.len {
		existing[i].fetched_servers = existing[i].fetched_servers.filter(it in current_servers)
		if server_id := refresh_server {
			existing[i].hints.delete(server_id)
			existing[i].fetched_servers = existing[i].fetched_servers.filter(it != server_id)
		}
	}
	mut result := map[string]u64{}
	applicable := store.applicable_inlay_chunks(buffer_id, ranges, mut cx)
	for rows in applicable {
		if version := known_version {
			if version == buffer.version && known_chunks.any(it.start == rows.start && it.end == rows.end) {
				continue
			}
		}
		mut index := -1
		for i, chunk in existing {
			if chunk.start_row == rows.start && chunk.end_row == rows.end {
				index = i
				break
			}
		}
		if index < 0 {
			index = existing.len
			existing << InlayChunk{ start_row: rows.start, end_row: rows.end, version: buffer.version }
		}
		mut chunk := existing[index].clone()
		missing := current_servers.filter(it !in chunk.fetched_servers)
		key := '${rows.start}:${rows.end}'
		if missing.len == 0 {
			if chunk.fetch_id != 0 {
				result[key] = chunk.fetch_id
			} else {
				id := store.ready_request('inlay_cached', buffer_id, mut cx)
				mut op := store.pending_requests[id].clone()
				op.hints = chunk.hints.clone()
				store.pending_requests[id] = op
				result[key] = id
			}
			continue
		}
		range := LspRange{ start: PointUtf16{ row: rows.start }, end: PointUtf16{ row: rows.end } }
		id := if chunk.fetch_id == 0 {
			store.fetch_inlay_hints(missing, buffer_id, range, mut cx)!
		} else {
			// Let the earlier fetch merge before starting this fetch; both servers'
			// results must survive in the chunk's cache.
			new_id := cx.allocate_id()
			store.pending_requests[new_id] = RequestOperation{ id: new_id, kind: 'inlay_chunk', buffer_id: buffer_id, buffer_version: buffer.version, range: range, dependencies: [chunk.fetch_id], buffer_ids: missing.clone(), stage: 'waiting_previous' }
			new_id
		}
		mut op := store.pending_requests[id].clone()
		op.kind = 'inlay_chunk'
		op.range = range
		op.buffer_ids = missing.clone()
		store.pending_requests[id] = op
		chunk.fetch_id = id
		for server_id in missing {
			if server_id !in chunk.fetched_servers { chunk.fetched_servers << server_id }
		}
		existing[index] = chunk
		result[key] = id
	}
	store.hint_chunks[buffer_id] = existing
	return result
}

pub fn (mut store LspStore) fetch_inlay_hints(for_servers ?[]u64, buffer_id u64, range LspRange, mut cx LspContext) !u64 {
	payload := json2.encode({
		'textDocument': json2.Any({
			'uri': json2.Any(request_buffer_uri(buffer_id, cx))
		})
		'range':        protocol_range_value(range)
	})
	id := store.start_request_operation(buffer_id, none, 'textDocument/inlayHint', payload, for_servers, 'inlay_fetch', mut cx)!
	mut op := store.pending_requests[id].clone()
	op.range = range
	op.ignore_errors = !op.remote
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_inlay_hints(id u64, mut cx LspContext) !Pending[map[u64][]InlayHint] {
	mut initial := store.pending_requests[id] or { return error('unknown inlay hint fetch') }
	if initial.stage == 'cached' || initial.kind == 'inlay_cached' {
		return Pending[map[u64][]InlayHint]{ value: initial.hints }
	}
	if initial.stage == 'waiting_previous' {
		for dependency in initial.dependencies {
			previous := store.finish_inlay_hints(dependency, mut cx) or { Pending[map[u64][]InlayHint]{ value: map[u64][]InlayHint{} } }
			previous.value or { return Pending[map[u64][]InlayHint]{} }
		}
		fetch := store.fetch_inlay_hints(initial.buffer_ids.clone(), initial.buffer_id, initial.range, mut cx)!
		initial.children = store.pending_requests[fetch].children.clone()
		initial.dependencies.clear()
		initial.stage = 'fetching'
		initial.done = initial.children.len == 0
		store.pending_requests[id] = initial.clone()
	}
	ready := store.poll_request_operation(id, mut cx) or {
		store.fail_inlay_hint_fetch(&initial)
		return err
	}
	op := ready.value or { return Pending[map[u64][]InlayHint]{} }
	buffer := cx.buffers[op.buffer_id] or { return error('buffer disappeared') }
	// A chunk index belongs to its captured buffer version. Never index a rebuilt
	// cache with an old index when a shorter/newer buffer superseded the request.
	if buffer.version != op.buffer_version {
		return Pending[map[u64][]InlayHint]{ value: map[u64][]InlayHint{} }
	}
	mut new_hints := map[u64][]InlayHint{}
	mut has_errors := false
	for child in op.children {
		if child.error != '' {
			has_errors = true
			continue
		}
		values := json2.decode[[]InlayHint](child.result) or {
			has_errors = true
			continue
		}
		mut hints := []InlayHint{}
		for value in values {
			if !request_range_contains(op.range, value.position) { continue }
			mut hint := value.clone()
			store.next_hint_id++
			hint.id = store.next_hint_id
			hint.server_id = child.server_id
			hints << hint
		}
		new_hints[child.server_id] = hints
	}
	if has_errors && new_hints.len == 0 && op.remote {
		mut chunks := store.hint_chunks[op.buffer_id].clone()
		for i in 0 .. chunks.len {
			if chunks[i].start_row == op.range.start.row {
				chunks[i].fetched_servers = chunks[i].fetched_servers.filter(it !in op.buffer_ids)
				chunks[i].fetch_id = 0
			}
		}
		store.hint_chunks[op.buffer_id] = chunks
		return error('Failed to fetch inlay hints')
	}
	mut merged := new_hints.clone()
	mut chunks := store.hint_chunks[op.buffer_id].clone()
	for i in 0 .. chunks.len {
		if chunks[i].start_row != op.range.start.row || chunks[i].end_row != op.range.end.row {
			continue
		}
		if new_hints.len == 0 {
			chunks[i].hints.clear()
		} else {
			for server_id, hints in new_hints { chunks[i].hints[server_id] = hints.clone() }
		}
		chunks[i].fetch_id = 0
		merged = chunks[i].hints.clone()
	}
	store.hint_chunks[op.buffer_id] = chunks
	mut cached := op.clone()
	cached.hints = merged.clone()
	cached.stage = 'cached'
	store.pending_requests[id] = cached
	return Pending[map[u64][]InlayHint]{ value: merged }
}

pub fn (mut store LspStore) resolved_hint(buffer_id u64, hint_id u64, mut cx LspContext) ?ResolvedHint {
	buffer := cx.buffers[buffer_id] or { return none }
	mut chunks := store.hint_chunks[buffer_id].clone()
	for chunk_index, chunk in chunks {
		for server_id, hints in chunk.hints {
			for hint_index, hint in hints {
				if hint.id != hint_id { continue }
				match hint.resolve_state {
					.resolved { return ResolvedHint{ resolved: true, hint: hint.clone() } }
					.resolving {
						for op_id, resolve in store.hint_resolves {
							if resolve.buffer_id == buffer_id && resolve.hint_id == hint_id {
								return ResolvedHint{ request_id: op_id }
							}
						}
						return none
					}
					.can_resolve {
						if chunk.version != buffer.version { return none }
						request_id := store.resolve_inlay_hint(buffer_id, hint.clone(), server_id, mut cx) or { return none }
						id := cx.allocate_id()
						store.hint_resolves[id] = HintResolveOperation{ id: id, buffer_id: buffer_id, hint_id: hint_id, buffer_version: buffer.version, server_id: server_id, request_id: request_id, resolve_data: hint.resolve_data.clone() }
						mut changed := hints.clone()
						changed[hint_index].resolve_state = .resolving
						chunks[chunk_index].hints[server_id] = changed
						store.hint_chunks[buffer_id] = chunks
						return ResolvedHint{ request_id: id }
					}
				}
			}
		}
	}
	return none
}

pub fn (mut store LspStore) finish_resolved_hint(id u64, mut cx LspContext) !Pending[InlayHint] {
	resolve := store.hint_resolves[id] or { return error('unknown inlay hint resolution') }
	request := cx.requests[resolve.request_id] or { return Pending[InlayHint]{} }
	if !request.complete && !request.cancelled { return Pending[InlayHint]{} }
	mut chunks := store.hint_chunks[resolve.buffer_id].clone()
	for chunk_index, chunk in chunks {
		for server_id, hints in chunk.hints {
			for hint_index, old in hints {
				if old.id != resolve.hint_id { continue }
				mut updated := old.clone()
				if request.error == '' && !request.cancelled {
					updated = json2.decode[InlayHint](request.result)!
					updated.id = old.id
					updated.resolve_state = .resolved
				} else {
					updated.resolve_state = .can_resolve
					updated.server_id = resolve.server_id
					updated.resolve_data = resolve.resolve_data.clone()
					cx.emit('log.error', server_id, {
						'message': 'Inlay hint resolve failed: ${request.error}'
					})
				}
				mut changed := hints.clone()
				changed[hint_index] = updated.clone()
				chunks[chunk_index].hints[server_id] = changed
				store.hint_chunks[resolve.buffer_id] = chunks
				store.hint_resolves.delete(id)
				if request.error != '' { return error(request.error) }
				return Pending[InlayHint]{ value: updated }
			}
		}
	}
	store.hint_resolves.delete(id)
	return Pending[InlayHint]{}
}

fn (mut store LspStore) fail_inlay_hint_fetch(op &RequestOperation) {
	mut chunks := store.hint_chunks[op.buffer_id].clone()
	for i in 0 .. chunks.len {
		if chunks[i].version == op.buffer_version && chunks[i].start_row == op.range.start.row {
			chunks[i].fetched_servers = chunks[i].fetched_servers.filter(it !in op.buffer_ids)
			chunks[i].fetch_id = 0
		}
	}
	store.hint_chunks[op.buffer_id] = chunks
}
