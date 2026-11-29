module lspstore

import json2

pub fn (store &LspStore) language_server_ids_for_request(buffer_id u64, method string, cx &LspContext) []u64 {
	mut result := []u64{}
	for server_id in store.relevant_server_ids_for_capability_check(buffer_id, cx) {
		if !store.text_document_capability_matches_for_server(buffer_id, server_id, method, cx) {
			continue
		}
		if store.mode == .local {
			opened := (store.local.buffers_opened_in_servers[buffer_id] or { map[u64]bool{} }).clone()
			if !opened[server_id] { continue }
		}
		if server_id !in result { result << server_id }
	}
	return result
}

pub fn (mut store LspStore) request_multiple_lsp_locally(buffer_id u64, position ?PointUtf16, method string, payload string, mut cx LspContext) !u64 {
	return store.request_filtered_lsp_locally(buffer_id, position, method, payload, none, mut cx)
}

pub fn (mut store LspStore) request_filtered_lsp_locally(buffer_id u64, position ?PointUtf16, method string, payload string, only_servers ?[]u64, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut operation := RequestOperation{
		id:             cx.allocate_id()
		kind:           'fanout'
		method:         method.clone()
		buffer_id:      buffer_id
		buffer_version: buffer.version
		ignore_errors:  true
		unordered:      true
	}
	if store.mode != .local {
		operation.done = true
		store.pending_requests[operation.id] = operation.clone()
		return operation.id
	}
	if at := position { operation.position = at }
	for server_id in store.language_server_ids_for_request(buffer_id, method, cx) {
		if allowed := only_servers {
			if server_id !in allowed { continue }
		}
		if at := position {
			if !store.request_scope_allows_server(buffer_id, at, server_id, cx) { continue }
		}
		request_id := store.request_lsp(buffer_id, server_id, method, payload, mut cx) or {
			cx.emit('lsp.request_error', server_id, {
				'method': method.clone()
				'error':  err.msg()
			})
			continue
		}
		if request_id == 0 { continue }
		operation.children << RequestChild{ server_id: server_id, request_id: request_id }
	}
	operation.done = operation.children.len == 0
	id := operation.id
	store.pending_requests[id] = operation
	return id
}

// Language-scope rules are supplied with Buffer snapshots by the external language
// module. They are consulted at the captured position for embedded languages.
fn (store &LspStore) request_scope_allows_server(buffer_id u64, position PointUtf16, server_id u64, cx &LspContext) bool {
	buffer := cx.buffers[buffer_id] or { return false }
	server_name := if server := cx.servers[server_id] {
		server.name.clone()
	} else {
		store.language_server_statuses[server_id].name.clone()
	}
	if server_name == '' { return false }
	for scope in buffer.language_scopes {
		if request_point_cmp(position, scope.range.start) >= 0 && request_point_cmp(position, scope.range.end) <= 0 {
			if scope.allowed_servers.len > 0 && server_name !in scope.allowed_servers {
				return false
			}
		}
	}
	return true
}

fn request_point_cmp(a PointUtf16, b PointUtf16) int {
	if a.row < b.row { return -1 }
	if a.row > b.row { return 1 }
	if a.column < b.column { return -1 }
	if a.column > b.column { return 1 }
	return 0
}

fn request_range_contains(range LspRange, point PointUtf16) bool {
	return request_point_cmp(range.start, point) <= 0 && request_point_cmp(point, range.end) <= 0
}

fn (mut store LspStore) start_request_operation(buffer_id u64, position ?PointUtf16, method string, payload string, only_servers ?[]u64, kind string, mut cx LspContext) !u64 {
	if store.mode == .local {
		id := store.request_filtered_lsp_locally(buffer_id, position, method, payload, only_servers, mut cx)!
		mut op := store.pending_requests[id].clone()
		op.kind = kind.clone()
		store.pending_requests[id] = op
		return id
	}
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut operation := RequestOperation{ id: cx.allocate_id(), kind: kind.clone(), method: method.clone(), buffer_id: buffer_id, buffer_version: buffer.version, remote: true }
	if at := position { operation.position = at }
	if !store.remote.upstream_client { return error('No upstream client or local language server') }
	if kind !in ['incoming_calls', 'outgoing_calls'] && !store.is_capable_for_proto_request(buffer_id, method, cx) {
		operation.done = true
		operation.absent = true
	} else {
		request := RpcEnvelope{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, version: buffer.version, version_vector: buffer.version_vector.clone(), method: method.clone(), payload: payload.clone(), only_servers: only_servers or { []u64{} }, position: position }
		request_id := cx.begin_request(0, 'proto.LspQuery', json2.encode(request.clone()))
		operation.children << RequestChild{ request_id: request_id }
	}
	id := operation.id
	store.pending_requests[id] = operation
	return id
}

// Polling is a continuation, not a busy wait. It returns none while the host or a
// source-owned dependency is pending. Errors from local fanout are logged and
// omitted as in FuturesUnordered; remote conversion failures remain errors.
pub fn (mut store LspStore) poll_request_operation(id u64, mut cx LspContext) !Pending[RequestOperation] {
	store.poll_transport_requests(mut cx)
	mut op := store.pending_requests[id] or { return error('unknown LSP operation ${id}') }
	if op.cancelled { return error('LSP request cancelled') }
	if op.done {
		if op.error != '' { return error(op.error) }
		return Pending[RequestOperation]{ value: op }
	}
	for dependency in op.dependencies {
		if store.poll_request_operation(dependency, mut cx)!.value == none {
			return Pending[RequestOperation]{}
		}
	}
	mut remaining := false
	for i in 0 .. op.children.len {
		if op.children[i].complete { continue }
		request := cx.requests[op.children[i].request_id] or {
			remaining = true
			continue
		}
		if request.cancelled {
			op.children[i].complete = true
			op.children[i].error = 'LSP request cancelled'
		} else if request.complete {
			op.children[i].complete = true
			op.children[i].result = request.result.clone()
			op.children[i].error = request.error.clone()
			op.children[i].completed_sequence = request.completed_sequence
		} else if op.children[i].deadline_ms > 0 && cx.now_ms >= op.children[i].deadline_ms {
			op.children[i].complete = true
			op.children[i].error = 'Fetching completions timed out'
			cx.emit('lsp.request_timeout', op.children[i].server_id, {
				'request_id': request.id.str()
			})
		} else {
			remaining = true
		}
	}
	if remaining {
		store.pending_requests[id] = op
		return Pending[RequestOperation]{}
	}
	mut successful := []RequestChild{}
	for child in op.children {
		if child.error == '' {
			successful << child.clone()
		} else if op.ignore_errors {
			if should_log_request_failure(child.error) {
				cx.emit('lsp.request_error', child.server_id, {
					'method': op.method.clone()
					'error':  child.error.clone()
				})
			}
		} else {
			op.error = child.error.clone()
		}
	}
	if op.error != '' {
		op.done = true
		store.pending_requests[id] = op.clone()
		return error(op.error)
	}
	// Remote LSP-query envelopes carry server ids. Plain completion or symbol
	// arrays are not envelopes; decoding them as RpcQueryResponse would silently
	// discard their payload because protobuf/default-field decoding is permissive.
	if op.remote && op.method != '' {
		mut expanded := []RequestChild{}
		for child in successful {
			if child.result.trim_space() == 'null' {
				op.absent = true
				continue
			}
			value := json2.decode[json2.Any](child.result.clone()) or { return error('invalid upstream response: ${err}') }
			mut envelopes := []json2.Any{}
			if value is []json2.Any {
				if value.len > 0 && 'result' in value[0].as_map() && 'server_id' in value[0].as_map() {
					envelopes = value.clone()
				}
			} else if value is map[string]json2.Any {
				if payload := value['payload'] { envelopes = payload.as_array() }
			}
			if envelopes.len == 0 {
				expanded << child.clone()
				continue
			}
			for envelope in envelopes {
				response := json2.decode[RpcQueryResponse](json2.encode(envelope))!
				if response.error != '' && !op.ignore_errors && op.kind !in [
					'inlay_fetch',
					'inlay_chunk',
				] {
					return error(response.error)
				}
				expanded << RequestChild{ server_id: response.server_id, request_id: child.request_id, complete: true, result: response.result.clone(), error: response.error.clone() }
			}
		}
		successful = expanded.clone()
	}
	if op.unordered { successful.sort(a.completed_sequence < b.completed_sequence) }
	op.children = successful
	op.done = true
	store.pending_requests[id] = op.clone()
	return Pending[RequestOperation]{ value: op }
}

fn should_log_request_failure(message string) bool {
	return !message.contains('ContentModified') && !message.contains('RequestCancelled') && !message.contains('server is loading') && !message.contains('cancelled')
}

pub fn (mut store LspStore) cancel_request_operation(id u64, mut cx LspContext) {
	mut op := store.pending_requests[id] or { return }
	if op.done || op.cancelled { return }
	op.cancelled = true
	for child in op.children {
		if mut request := cx.requests[child.request_id] {
			if !request.complete {
				request.cancelled = true
				cx.requests[child.request_id] = request
				cx.emit('lsp.cancel_request', child.server_id, {
					'request_id': child.request_id.str()
				})
			}
		}
	}
	store.pending_requests[id] = op
}

fn (mut store LspStore) ready_request(kind string, buffer_id u64, mut cx LspContext) u64 {
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: kind.clone(), buffer_id: buffer_id, done: true }
	return id
}

fn position_request_payload(buffer_id u64, position PointUtf16, cx &LspContext) string {
	mut values := map[string]json2.Any{}
	values['position'] = protocol_point_value(position)
	values['textDocument'] = json2.Any({
		'uri': json2.Any(request_buffer_uri(buffer_id, cx))
	})
	return json2.encode(values.clone())
}

fn request_buffer_uri(buffer_id u64, cx &LspContext) string {
	if buffer := cx.buffers[buffer_id] {
		if file := buffer.file { return 'file://${file.abs_path}' }
	}
	return 'untitled:${buffer_id}'
}

fn (store &LspStore) request_capability_variants(buffer_id u64, server_id u64, method string, cx &LspContext) []ServerCapabilities {
	buffer := cx.buffers[buffer_id] or { return []ServerCapabilities{} }
	mut result := []ServerCapabilities{}
	if store.mode == .local {
		for item in store.local.language_servers_for_buffer(buffer_id, cx) {
			if item.server.id != server_id { continue }
			for caps in text_document_capabilities_for_buffer(&store.local, method, &buffer, &item.adapter, &item.server, cx) {
				result << caps.server_capabilities.clone()
			}
		}
		return result
	}
	if initial := store.lsp_server_initial_capabilities[server_id] {
		result << initial.clone()
		path := if file := buffer.file {
			DocumentSelectorPath.for_file(&file, cx)
		} else {
			DocumentSelectorPath{ kind: .unknown }
		}
		context := store.remote_document_selector_context(server_id, buffer.language_name.clone(), path, cx)
		for registration in store.lsp_server_text_document_registrations[server_id][text_document_registration_method(method)] {
			if selector_context := context {
				if !document_selector_matches(registration.document_selector, selector_context) {
					continue
				}
			}
			result << registration.server_capabilities.clone()
		}
	} else if merged := store.lsp_server_capabilities[server_id] {
		result << merged.clone()
	}
	return result
}
