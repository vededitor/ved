module lspstore

import json2

pub fn (mut store LspStore) completions(buffer_id u64, position PointUtf16, context CompletionContext, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'completions', buffer_id: buffer_id, buffer_version: buffer.version, position: position, ignore_errors: true, known_text: buffer.text.clone() }
	if store.mode == .local && !buffer.completions_lsp {
		op.done = true
		store.pending_requests[op.id] = op.clone()
		return op.id
	}
	if store.mode == .remote && !store.remote.upstream_client {
		return error('No upstream client or local language server')
	}
	op.remote = store.mode == .remote
	for server_id in store.language_server_ids_for_request(buffer_id, 'textDocument/completion', cx) {
		if !store.request_scope_allows_server(buffer_id, position, server_id, cx) { continue }
		server_context := store.completion_context_for_server(buffer_id, server_id, context.clone(), cx)
		mut payload := json2.decode[json2.Any](position_request_payload(buffer_id, position, cx))!.as_map()
		mut trigger := map[string]json2.Any{}
		trigger['triggerKind'] = server_context.trigger_kind
		if character := server_context.trigger_character {
			trigger['triggerCharacter'] = character.clone()
		}
		payload['context'] = trigger
		request_id := if op.remote {
			cx.begin_request(0, 'proto.GetCompletions', json2.encode(RpcEnvelope{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, server_id: server_id, version: buffer.version, version_vector: buffer.version_vector.clone(), position: position, payload: json2.encode(payload.clone()) }))
		} else {
			store.request_lsp(buffer_id, server_id, 'textDocument/completion', json2.encode(payload.clone()), mut cx)!
		}
		if request_id == 0 { continue }
		op.children << RequestChild{
			server_id:   server_id
			request_id:  request_id
			deadline_ms: if buffer.completion_timeout_ms > 0 && !op.remote {
				cx.now_ms + buffer.completion_timeout_ms
			} else {
				i64(0)
			}
		}
	}
	op.done = op.children.len == 0
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (store &LspStore) completion_context_for_server(buffer_id u64, server_id u64, context CompletionContext, cx &LspContext) CompletionContext {
	mut result := context.clone()
	if result.trigger_kind != 2 || store.mode != .local { return result }
	adapter := store.language_server_adapter_for_id(server_id) or { return result }
	buffer := cx.buffers[buffer_id] or { return result }
	triggers := completion_trigger_characters_for_buffer(&store.local, server_id, &adapter, &buffer, cx)
	trigger := result.trigger_character or { '' }
	if trigger !in triggers {
		result.trigger_kind = 1
		result.trigger_character = none
	}
	return result
}

pub fn (mut store LspStore) finish_completions(id u64, mut cx LspContext) !Pending[[]CompletionResponse] {
	mut saved := store.pending_requests[id] or { return error('unknown completion operation') }
	buffer := cx.buffers[saved.buffer_id] or { return error('buffer disappeared') }
	if saved.stage == 'labels_ready' {
		return Pending[[]CompletionResponse]{ value: saved.completion_responses.clone() }
	}
	if saved.stage == 'token_ranges' {
		ready := cx.request_result(saved.children[0].request_id)!
		payload := ready.value or { return Pending[[]CompletionResponse]{} }
		fallback := json2.decode[CompletionFallbackRanges](payload)!
		for i in 0 .. saved.completion_responses.len {
			mut kept := []Completion{}
			for original in saved.completion_responses[i].completions {
				mut completion := original.clone()
				if completion.source.kind == .lsp && !completion_has_explicit_edit(&completion) {
					if !fallback.valid {
						saved.completion_responses[i].is_incomplete = true
						continue
					}
					completion.replace_range = fallback.replace
					completion.source.insert_range = fallback.insert
				}
				kept << completion
			}
			saved.completion_responses[i].completions = kept
		}
		saved.stage = 'labels_ready'
		saved.done = true
		responses := saved.completion_responses.clone()
		store.completions_by_request[id] = responses.clone()
		store.pending_requests[id] = saved
		return Pending[[]CompletionResponse]{ value: responses }
	}

	if saved.stage != 'labels' {
		ready := store.poll_request_operation(id, mut cx)!
		mut op := ready.value or { return Pending[[]CompletionResponse]{} }
		for child in op.children {
			mut response := json2.decode[CompletionResponse](child.result) or { continue }
			response.server_id = child.server_id
			for i in 0 .. response.completions.len {
				if response.completions[i].source.kind == .lsp {
					response.completions[i].source.server_id = child.server_id
				}
			}
			op.completion_responses << response.clone()
			if buffer.language_name != '' {
				items := response.completions.filter(it.source.kind == .lsp).map(it.source.lsp_completion.clone())
				request_id := cx.begin_request(child.server_id, 'adapter.labels_for_completions', json2.encode(CompletionLabelRequest{ language: buffer.language_name.clone(), items: items }))
				op.label_children << RequestChild{ server_id: child.server_id, request_id: request_id }
				op.label_indices << op.completion_responses.len - 1
			}
		}
		op.stage = 'labels'
		op.done = false
		saved = op
	}
	mut labels_by_index := map[int][]?CodeLabel{}
	for slot, child in saved.label_children {
		request := cx.requests[child.request_id] or {
			store.pending_requests[id] = saved
			return Pending[[]CompletionResponse]{}
		}
		if !request.complete {
			store.pending_requests[id] = saved
			return Pending[[]CompletionResponse]{}
		}
		if request.error == '' {
			labels_by_index[saved.label_indices[slot]] = json2.decode[[]?CodeLabel](request.result) or { []?CodeLabel{} }
		}
	}
	mut responses := []CompletionResponse{}
	for index, response in saved.completion_responses {
		mut cores := []CoreCompletion{}
		for completion in response.completions {
			cores << CoreCompletion{ replace_range: completion.replace_range, new_text: completion.new_text.clone(), source: completion.source.clone() }
		}
		populated := populate_labels_for_completions(cores, buffer.language_name.clone(), labels_by_index[index].clone())
		responses << CompletionResponse{ ...response, completions: populated }
	}
	saved.completion_responses = responses.clone()
	if buffer.version != saved.buffer_version {
		// The external completion module validates CRDT anchors and token boundaries;
		// coordinates alone cannot reconstruct deletion of the original separator.
		request_id := cx.begin_request(0, 'completion_cache.fallback_ranges', json2.encode(CompletionTokenRequest{ buffer_id: saved.buffer_id, requested_version: saved.buffer_version, position: saved.position, requested_text: saved.known_text.clone(), current_version: buffer.version }))
		saved.children = [RequestChild{ request_id: request_id }]
		saved.stage = 'token_ranges'
		store.pending_requests[id] = saved
		return Pending[[]CompletionResponse]{}
	}
	saved.stage = 'labels_ready'
	saved.done = true
	store.completions_by_request[id] = responses.clone()
	store.pending_requests[id] = saved
	return Pending[[]CompletionResponse]{ value: responses }
}

pub struct CompletionLabelRequest implements IClone {
pub mut:
	language string
	items    []LspCompletionItem
}

pub struct CompletionTokenRequest implements IClone {
pub mut:
	buffer_id         u64
	requested_version u64
	position          PointUtf16
	requested_text    string
	current_version   u64
}

pub struct CompletionFallbackRanges implements IClone {
pub mut:
	valid   bool
	replace LspRange
	insert  LspRange
}

fn completion_has_explicit_edit(completion &Completion) bool {
	if completion.source.lsp_completion.text_edit != none { return true }
	if completion.source.lsp_defaults != '' {
		fields := json2.decode[map[string]json2.Any](completion.source.lsp_defaults) or { return false }
		return 'editRange' in fields
	}
	return false
}

pub fn (mut store LspStore) resolve_completions(buffer_id u64, indices []int, completions []Completion, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'resolve_completions', buffer_id: buffer_id, buffer_version: buffer.version, completions: completions.clone(), ignore_errors: true }
	for index in indices {
		if index < 0 || index >= op.completions.len { return error('invalid completion index') }
		completion := op.completions[index].clone()
		if completion.source.kind == .buffer_word {
			resolve_word_completion(&BufferSnapshot{ text: buffer.text.clone(), version: buffer.version }, mut op.completions[index])
			continue
		}
		if completion.source.kind != .lsp { continue }
		server_id := completion.source.server_id
		if !store.can_resolve_completion(buffer_id, server_id, cx) { continue }
		request_id := if store.mode == .remote {
			store.resolve_completion_remote(buffer_id, server_id, completion.clone(), mut cx)!
		} else {
			store.resolve_completion_local(server_id, completion.clone(), true, mut cx)!
		}
		if request_id == 0 { continue }
		op.indices << index
		op.children << RequestChild{ server_id: server_id, request_id: request_id }
	}
	op.remote = store.mode == .remote
	op.done = op.children.len == 0
	id := op.id
	store.pending_requests[id] = op
	return id
}

fn (store &LspStore) can_resolve_completion(buffer_id u64, server_id u64, cx &LspContext) bool {
	for capabilities in store.request_capability_variants(buffer_id, server_id, 'textDocument/completion', cx) {
		if options := capabilities.completion_provider {
			if options.resolve_provider { return true }
		}
	}
	return false
}

pub fn (store &LspStore) resolve_completion_local(server_id u64, completion Completion, can_resolve bool, mut cx LspContext) !u64 {
	if !can_resolve || completion.source.kind != .lsp || completion.source.resolved { return 0 }
	if server_id != completion.source.server_id {
		return error('server_id mismatch, querying completion resolve for ${server_id} but completion server id is ${completion.source.server_id}')
	}
	if server_id !in cx.servers { return 0 }
	return cx.begin_request(server_id, 'completionItem/resolve', encode_completion_item(completion.source.lsp_completion))
}

pub fn (store &LspStore) resolve_completion_remote(buffer_id u64, server_id u64, completion Completion, mut cx LspContext) !u64 {
	if completion.source.kind != .lsp { return 0 }
	if server_id != completion.source.server_id {
		return error('remote server_id mismatch, querying completion resolve for ${server_id} but completion server id is ${completion.source.server_id}')
	}
	if completion.source.resolved { return 0 }
	if !store.remote.upstream_client { return error('no upstream client') }
	return cx.begin_request(0, 'proto.ResolveCompletionDocumentation', json2.encode(RpcEnvelope{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, server_id: server_id, payload: encode_completion_item(completion.source.lsp_completion) }))
}

pub fn (mut store LspStore) finish_resolve_completions(id u64, mut cx LspContext) !Pending[bool] {
	// Preserve child/index pairing even when a single server fails.
	mut op := store.pending_requests[id] or { return error('unknown completion operation') }
	if op.done && op.stage == 'resolved' { return Pending[bool]{ value: op.value_bool } }
	if op.stage == 'labels' {
		for slot, child in op.label_children {
			request := cx.requests[child.request_id] or { return Pending[bool]{} }
			if !request.complete { return Pending[bool]{} }
			labels := json2.decode[[]?CodeLabel](request.result) or { []?CodeLabel{} }
			index := op.label_indices[slot]
			if labels.len > 0 {
				regenerate_completion_labels(mut op.completions[index], '', labels[0])
			}
		}
		op.stage = 'resolved'
		op.done = true
		store.resolved_completions[id] = op.completions.clone()
		did_resolve := op.value_bool
		store.pending_requests[id] = op
		return Pending[bool]{ value: did_resolve }
	}

	buffer := cx.buffers[op.buffer_id] or { return error('buffer disappeared') }
	for child in op.children {
		request := cx.requests[child.request_id] or { return Pending[bool]{} }
		if !request.complete && !request.cancelled { return Pending[bool]{} }
	}
	mut did_resolve := false
	for slot, child in op.children {
		request := cx.requests[child.request_id] or { continue }
		if request.error != '' || request.cancelled {
			cx.emit('lsp.completion_resolve_error', child.server_id, {
				'error': request.error.clone()
			})
			continue
		}
		index := op.indices[slot]
		if index >= op.completions.len { continue }
		mut completion := op.completions[index].clone()
		if completion.source.resolved {
			did_resolve = true
			continue
		}
		if completion.source.server_id != child.server_id {
			return error('server_id mismatch, applying completion resolve')
		}
		if op.remote {
			response := json2.decode[CompletionDocumentationResponse](request.result)!
			completion.documentation = if response.documentation == '' {
				CompletionDocumentation{}
			} else {
				documentation_from_text(response.documentation, response.documentation_is_markdown, false)
			}
			completion.source.lsp_completion = decode_completion_item(response.lsp_completion)!
			if start := response.old_replace_start {
				if end := response.old_replace_end {
					completion.source.insert_range = none
					if a := response.old_insert_start {
						if b := response.old_insert_end {
							completion.source.insert_range = LspRange{ start: a, end: b }
						}
					}
					if response.new_text != '' {
						completion.new_text = response.new_text.clone()
						completion.replace_range = LspRange{ start: start, end: end }
					}
				}
			}
		} else {
			item := decode_completion_item(request.result)!
			completion.source.lsp_completion = item.clone()
			// sortText/filterText and the captured insert/replace anchors remain
			// unchanged. vtsls may add function-call snippet text during resolve;
			// take only that text because the resolved LSP ranges can be stale.
			if edit := item.text_edit {
				completion.new_text = edit.new_text.replace('\r\n', '\n').replace('\r', '\n')
			} else if item.insert_text != '' {
				completion.new_text = item.insert_text.replace('\r\n', '\n').replace('\r', '\n')
			}
			regenerate_completion_labels(mut completion, buffer.language_name, none)
		}
		completion.source.resolved = true
		if !op.remote && buffer.language_name != '' {
			label_request := cx.begin_request(child.server_id, 'adapter.labels_for_completions', json2.encode(CompletionLabelRequest{ language: buffer.language_name.clone(), items: [completion.source.lsp_completion.clone()] }))
			op.label_children << RequestChild{ server_id: child.server_id, request_id: label_request }
			op.label_indices << index
		}
		op.completions[index] = completion
		did_resolve = true
	}
	op.done = op.label_children.len == 0
	op.stage = if op.done { 'resolved' } else { 'labels' }
	op.value_bool = did_resolve
	if !op.done {
		store.pending_requests[id] = op
		return Pending[bool]{}
	}
	store.resolved_completions[id] = op.completions.clone()
	store.pending_requests[id] = op
	return Pending[bool]{ value: did_resolve }
}

pub fn regenerate_completion_labels(mut completion Completion, language_name string, label ?CodeLabel) {
	if completion.source.kind == .lsp {
		item := completion.source.lsp_completion.clone()
		completion.documentation = item.documentation or { CompletionDocumentation{} }
		// Servers can return detail lazily even when it was not advertised as a
		// resolvable property, so the fallback label is rebuilt after resolution.
		text := if item.detail == '' { item.label.clone() } else { '${item.label} ${item.detail}' }
		completion.label = CodeLabel{ text: text.replace('\r\n', ' ').replace('\n', ' ').replace('\r', ' ') }
	} else {
		completion.label = CodeLabel{ text: completion.new_text.replace('\r\n', ' ').replace('\n', ' ').replace('\r', ' ') }
	}
	if supplied := label { completion.label = supplied }
	ensure_uniform_list_compatible_label(mut completion.label)
	_ = language_name
}

pub fn (mut store LspStore) apply_additional_edits_for_completion(buffer_id u64, completions []Completion, index int, push_to_history bool, all_commit_ranges []LspRange, mut cx LspContext) !u64 {
	if index < 0 || index >= completions.len { return error('invalid completion index') }
	if buffer_id !in cx.buffers { return error('buffer is not open') }
	completion := completions[index].clone()
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'completion_additional_edits', buffer_id: buffer_id, push_to_history: push_to_history, completions: [completion.clone()], commit_ranges: all_commit_ranges.clone() }
	if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client') }
		op.remote = true
		payload := CompletionEditsRequest{ buffer_id: buffer_id, completion: serialize_completion(CoreCompletion{ replace_range: completion.replace_range, new_text: completion.new_text.clone(), source: completion.source.clone() }), all_commit_ranges: all_commit_ranges.clone() }
		request_id := cx.begin_request(0, 'proto.ApplyCompletionAdditionalEdits', json2.encode(payload.clone()))
		op.children << RequestChild{ request_id: request_id }
	} else if completion.source.kind == .lsp && completion.source.server_id in cx.servers {
		resolve := store.resolve_completions(buffer_id, [0], [completion.clone()], mut cx)!
		op.dependencies << resolve
	} else {
		op.done = true
		op.stage = 'applied'
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub struct CompletionEditsRequest implements IClone {
pub mut:
	buffer_id         u64
	completion        SerializedCompletion
	all_commit_ranges []LspRange
}

pub fn (mut store LspStore) finish_additional_edits_for_completion(id u64, mut cx LspContext) !Pending[OptionalTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown completion edits operation') }
	if op.stage == 'applied' {
		return Pending[OptionalTransaction]{ value: optional_transaction_from_operation(&op) }
	}
	if op.remote {
		if op.stage == 'waiting_remote_edits' {
			response := cx.request_result(op.children[0].request_id)!
			if response.value == none { return Pending[OptionalTransaction]{} }
		} else {
			ready := store.poll_request_operation(id, mut cx)!
			completed := ready.value or { return Pending[OptionalTransaction]{} }
			if completed.children.len == 0 || completed.children[0].result == 'null' {
				op.done = true
				op.stage = 'applied'
				store.pending_requests[id] = op
				return Pending[OptionalTransaction]{ value: OptionalTransaction{} }
			}
			transaction := json2.decode[Transaction](completed.children[0].result)!
			request_id := cx.begin_request(0, 'buffer.wait_for_transaction_edits', json2.encode(transaction.clone()))
			op.children = [RequestChild{ request_id: request_id }]
			op.transaction.transactions[op.buffer_id] = transaction
			op.stage = 'waiting_remote_edits'
			op.done = false
			store.pending_requests[id] = op
			return Pending[OptionalTransaction]{}
		}
	} else {
		for dependency in op.dependencies {
			if store.finish_resolve_completions(dependency, mut cx)!.value == none {
				return Pending[OptionalTransaction]{}
			}
			op.completions = store.resolved_completions[dependency].clone()
		}
		completion := op.completions[0].clone()
		edits := store.local.edits_from_lsp(op.buffer_id, completion.source.lsp_completion.additional_text_edits.clone(), completion.source.server_id, none, cx)!
		mut applicable := []TextEdit{}
		for edit in edits {
			insertion := request_point_cmp(edit.range.start, edit.range.end) == 0
			mut overlap := false
			for committed in op.commit_ranges {
				if insertion {
					// Zero-width additions may touch a committed boundary. Only an insertion
					// strictly inside the committed edit overlaps it.
					overlap = overlap || (request_point_cmp(committed.start, edit.range.start) < 0 && request_point_cmp(edit.range.start, committed.end) < 0)
				} else {
					overlap = overlap || (request_point_cmp(committed.start, edit.range.start) <= 0 && request_point_cmp(committed.end, edit.range.start) >= 0) || (request_point_cmp(edit.range.start, committed.end) <= 0 && request_point_cmp(edit.range.end, committed.end) >= 0)
				}
			}
			if !overlap { applicable << edit.clone() }
		}
		if applicable.len == 0 {
			op.done = true
			op.stage = 'applied'
			store.pending_requests[id] = op
			return Pending[OptionalTransaction]{ value: OptionalTransaction{} }
		}
		transaction := apply_text_edits(op.buffer_id, applicable, mut cx)!
		op.transaction.transactions[op.buffer_id] = transaction
	}
	transaction := (op.transaction.transactions[op.buffer_id] or { return error('missing transaction') }).clone()
	mut buffer := cx.buffers[op.buffer_id].clone()
	if !op.push_to_history {
		buffer.undo_transactions = buffer.undo_transactions.filter(it.id != transaction.id)
	} else if op.remote && !buffer.undo_transactions.any(it.id == transaction.id) {
		buffer.undo_transactions << transaction.clone()
	}
	cx.buffers[op.buffer_id] = buffer
	op.done = true
	op.stage = 'applied'
	store.pending_requests[id] = op
	return Pending[OptionalTransaction]{ value: OptionalTransaction{ transaction: transaction } }
}
