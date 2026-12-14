module lspstore

import json2

pub fn (mut store LspStore) handle_resolve_completion_documentation(envelope RpcEnvelope, mut cx LspContext) !u64 {
	item := decode_completion_item(envelope.payload)!
	if envelope.buffer_id !in cx.buffers { return error('buffer is not open') }
	if envelope.server_id !in cx.servers {
		return error('No language server ${envelope.server_id}')
	}
	can_resolve := store.can_resolve_completion(envelope.buffer_id, envelope.server_id, cx)
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'rpc_completion_documentation', buffer_id: envelope.buffer_id, server_id: envelope.server_id, completions: [Completion{ source: CompletionSource{ kind: .lsp, server_id: envelope.server_id, lsp_completion: item.clone() } }] }
	if can_resolve {
		request_id := cx.begin_request(envelope.server_id, 'completionItem/resolve', encode_completion_item(item))
		op.children << RequestChild{ server_id: envelope.server_id, request_id: request_id }
	} else {
		op.done = true
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_resolve_completion_documentation(id u64, mut cx LspContext) !Pending[CompletionDocumentationResponse] {
	ready := store.poll_request_operation(id, mut cx)!
	op := ready.value or { return Pending[CompletionDocumentationResponse]{} }
	item := if op.children.len > 0 {
		decode_completion_item(op.children[0].result)!
	} else {
		op.completions[0].source.lsp_completion.clone()
	}
	mut response := CompletionDocumentationResponse{ lsp_completion: encode_completion_item(item.clone()) }
	if documentation := item.documentation {
		response.documentation = documentation.text.clone()
		response.documentation_is_markdown = documentation.kind in [
			.multi_line_markdown,
			.non_interactive_markdown,
		]
	}
	// A supplied buffer id identifies a newer client that understands the
	// replacement and insertion anchors returned with resolved completion text.
	if op.buffer_id != 0 {
		buffer := cx.buffers[op.buffer_id] or { return error('buffer is not open') }
		if edit := item.text_edit {
			if request_point_cmp(edit.replace.start, edit.replace.end) <= 0 {
				response.old_replace_start = buffer.clip_point(edit.replace.start)
				response.old_replace_end = buffer.clip_point(edit.replace.end)
				response.new_text = edit.new_text.replace('\r\n', '\n').replace('\r', '\n')
				if range := edit.insert {
					response.old_insert_start = buffer.clip_point(range.start)
					response.old_insert_end = buffer.clip_point(range.end)
				}
			}
		}
	}
	return Pending[CompletionDocumentationResponse]{ value: response }
}

pub fn (mut store LspStore) handle_on_type_formatting(envelope RpcEnvelope, mut cx LspContext) !u64 {
	position := envelope.position or { return error('invalid position') }
	return store.apply_on_type_formatting(envelope.buffer_id, position, envelope.payload, mut cx)
}

pub fn (mut store LspStore) handle_pull_workspace_diagnostics(envelope RpcEnvelope) {
	store.pull_workspace_diagnostics(envelope.server_id)
}

pub fn (mut store LspStore) handle_open_buffer_for_symbol(envelope RpcEnvelope, mut cx LspContext) !u64 {
	core := deserialize_symbol(json2.decode[SerializedSymbol](envelope.payload)!)!
	if core.path.kind == .outside_project && store.symbol_signature(core.path.path) != core.path.signature {
		return error('invalid symbol signature')
	}
	symbol := symbol_from_core(core)
	id := store.open_buffer_for_symbol(&symbol, mut cx)!
	store.attach_rpc_sender(id, &envelope)
	return id
}

pub fn (mut store LspStore) finish_open_buffer_for_symbol(id u64, mut cx LspContext) !Pending[u64] {
	ready := store.finish_open_local_buffer(id, mut cx)!
	buffer_id := ready.value or { return Pending[u64]{} }
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	if file := buffer.file {
		if file.private { return error('UnsharedItem') }
	}
	op := store.pending_requests[id]
	cx.emit('buffer_store.create_buffer_for_peer', op.sender_id, {
		'buffer_id': buffer_id.str()
	})
	return Pending[u64]{ value: buffer_id }
}

pub fn (mut store LspStore) handle_get_project_symbols(envelope RpcEnvelope, mut cx LspContext) !u64 {
	return store.symbols(envelope.payload, mut cx)
}

pub fn (mut store LspStore) handle_restart_language_servers(envelope RpcEnvelope, mut cx LspContext) {
	buffers := store.buffer_ids_to_buffers(envelope.buffer_ids, cx)
	store.restart_language_servers_for_buffers(buffers, selectors_from_envelope(&envelope), mut cx)
}

pub fn (mut store LspStore) handle_stop_language_servers(envelope RpcEnvelope, all bool, mut cx LspContext) {
	if all && envelope.only_servers.len == 0 && envelope.only_server_names.len == 0 && envelope.buffer_ids.len == 0 {
		store.stop_all_language_servers(mut cx)
		return
	}
	buffers := store.buffer_ids_to_buffers(envelope.buffer_ids, cx)
	store.stop_language_servers_for_buffers(buffers, selectors_from_envelope(&envelope), mut cx)
}

pub fn (mut store LspStore) handle_cancel_language_server_work(envelope RpcEnvelope, for_buffers bool, token ?ProgressToken, mut cx LspContext) ! {
	if for_buffers {
		store.cancel_language_server_work_for_buffers(store.buffer_ids_to_buffers(envelope.buffer_ids, cx), mut cx)
	} else {
		store.cancel_language_server_work(envelope.server_id, token, mut cx)
	}
}

pub fn (store &LspStore) buffer_ids_to_buffers(buffer_ids []u64, cx &LspContext) []u64 {
	mut result := []u64{}
	for id in buffer_ids { if id > 0 && id in cx.buffers { result << id } }
	return result
}

pub fn (mut store LspStore) handle_apply_additional_edits_for_completion(envelope RpcEnvelope, mut cx LspContext) !u64 {
	request := json2.decode[CompletionEditsRequest](envelope.payload)!
	core := deserialize_completion(request.completion)!
	completion := Completion{ replace_range: core.replace_range, new_text: core.new_text.clone(), source: core.source.clone() }
	return store.apply_additional_edits_for_completion(envelope.buffer_id, [completion], 0, false, request.all_commit_ranges, mut cx)
}

pub fn (mut store LspStore) handle_format_buffers(envelope RpcEnvelope, mut cx LspContext) !u64 {
	request := json2.decode[FormatRequest](envelope.payload)!
	mut buffers := []u64{}
	for id in request.buffer_ids {
		if id == 0 || id !in cx.buffers { return error('buffer is not open') }
		if id !in buffers { buffers << id }
	}
	for _, ranges in request.ranges {
		for range in ranges {
			if request_point_cmp(range.start, range.end) > 0 {
				return error('invalid anchor range')
			}
		}
	}
	id := store.format(buffers, request.ranges, false, FormatTrigger.from_proto(request.trigger), mut cx)!
	store.attach_rpc_sender(id, &envelope)
	return id
}

pub fn (mut store LspStore) handle_apply_code_action_kind(envelope RpcEnvelope, mut cx LspContext) !u64 {
	request := json2.decode[CodeActionKindRequest](envelope.payload)!
	if request.kind !in ['', 'quickfix', 'refactor', 'refactor.extract', 'refactor.inline',
		'refactor.rewrite', 'source', 'source.organizeImports', 'source.fixAll'] {
		return error('Invalid code action kind ${request.kind}')
	}
	mut buffers := []u64{}
	for id in request.buffer_ids {
		if id == 0 || id !in cx.buffers { return error('buffer is not open') }
		if id !in buffers { buffers << id }
	}
	id := store.apply_code_action_kind(buffers, request.kind, false, mut cx)!
	store.attach_rpc_sender(id, &envelope)
	return id
}

// The inlay resolution implementation belongs to lsp_store/inlay_hints.rs, an
// external module boundary for this translation. Preserve its asynchronous result.
pub fn (mut store LspStore) resolve_inlay_hint(buffer_id u64, hint InlayHint, server_id u64, mut cx LspContext) !u64 {
	if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client') }
		return cx.begin_request(0, 'proto.ResolveInlayHint', json2.encode(RpcEnvelope{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, server_id: server_id, payload: json2.encode(hint.clone()) }))
	}
	if server_id !in cx.servers { return error('language server not found') }
	return cx.begin_request(server_id, 'inlayHint/resolve', json2.encode(hint.clone()))
}
