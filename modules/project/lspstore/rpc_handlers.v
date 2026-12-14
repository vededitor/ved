module lspstore

import json2

pub fn (mut store LspStore) handle_lsp_get_completions(envelope RpcEnvelope, mut cx LspContext) !u64 {
	if envelope.buffer_id !in cx.buffers { return error('buffer is not open') }
	mut request := json2.decode[GetCompletionsRequest](envelope.payload)!
	if request.server_id != 0 {
		request.context = store.completion_context_for_server(envelope.buffer_id, request.server_id, request.context.clone(), cx)
	}
	return store.handle_routed_lsp_command(RpcEnvelope{ ...envelope, method: 'textDocument/completion', payload: json2.encode(request.clone()) }, request.server_id, mut cx)
}

pub struct GetCompletionsRequest implements IClone {
pub mut:
	position  PointUtf16
	context   CompletionContext
	server_id u64
}

pub fn (mut store LspStore) handle_lsp_command(envelope RpcEnvelope, mut cx LspContext) !u64 {
	return store.handle_routed_lsp_command(envelope.clone(), envelope.server_id, mut cx)
}

pub fn (mut store LspStore) handle_routed_lsp_command(envelope RpcEnvelope, server_to_query u64, mut cx LspContext) !u64 {
	if envelope.buffer_id !in cx.buffers { return error('buffer is not open') }
	request_id := store.request_lsp(envelope.buffer_id, server_to_query, envelope.method, envelope.payload, mut cx)!
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{
		id:                id
		kind:              'rpc_command'
		method:            envelope.method.clone()
		buffer_id:         envelope.buffer_id
		sender_id:         envelope.original_sender_id or { envelope.sender_id }
		remote_request_id: envelope.request_id
		children:          if request_id == 0 {
			[]RequestChild{}
		} else {
			[RequestChild{ server_id: server_to_query, request_id: request_id }]
		}
		done:              request_id == 0
	}
	return id
}

pub fn (mut store LspStore) handle_lsp_query(envelope RpcEnvelope, mut cx LspContext) !u64 {
	if envelope.method == '' { return error('invalid LSP query request') }
	mut request := envelope.clone()
	match request.method {
		'callHierarchy/incomingCalls', 'callHierarchy/outgoingCalls' {
			item := json2.decode[CallHierarchyItem](request.payload) or { return error('missing call hierarchy item') }
			request.server_id = item.server_id
			return store.query_lsp_locally(request, mut cx)
		}
		'textDocument/inlayHint' {
			range := request.range or { return error('invalid inlay hints range') }
			store.deduplicate_range_based_lsp_requests(request.clone(), range, mut cx)!
			return store.query_lsp_locally(request, mut cx)
		}
		'textDocument/diagnostic' {
			wait_id := store.wait_for_buffer_version(request.buffer_id, request.version_vector.clone(), mut cx)!
			id := cx.allocate_id()
			store.pending_requests[id] = RequestOperation{ id: id, kind: 'rpc_diagnostics', buffer_id: request.buffer_id, server_id: request.server_id, sender_id: request.original_sender_id or { request.sender_id }, remote_request_id: request.request_id, dependencies: [wait_id], stage: 'wait_version' }
			// New requests supersede previous pulls for the same request type,
			// server filter and peer. Cancellation reaches the real transport.
			for old_id, old in store.pending_requests.clone() {
				if old_id != id && old.kind == 'rpc_diagnostics' && old.buffer_id == request.buffer_id && old.server_id == request.server_id && old.sender_id == (request.original_sender_id or { request.sender_id }) {
					store.cancel_request_operation(old_id, mut cx)
				}
			}
			return id
		}
		'textDocument/documentLink', 'textDocument/semanticTokens/full' {
			// These cache modules are external to lsp_store.rs. Their completed
			// fetches are converted and served through the source-owned query path.
			wait_id := store.wait_for_buffer_version(request.buffer_id, request.version_vector.clone(), mut cx)!
			id := cx.allocate_id()
			store.pending_requests[id] = RequestOperation{ id: id, kind: 'rpc_cached_query', method: request.method.clone(), buffer_id: request.buffer_id, server_id: request.server_id, sender_id: request.original_sender_id or { request.sender_id }, remote_request_id: request.request_id, dependencies: [wait_id], stage: 'wait_version', query: json2.encode(request.clone()) }
			return id
		}
		else { return store.query_lsp_locally(request, mut cx) }
	}
}

pub fn (mut store LspStore) resume_rpc_special_query(id u64, mut cx LspContext) !bool {
	mut op := store.pending_requests[id] or { return error('unknown RPC query') }
	if op.done { return true }
	if op.stage == 'wait_version' {
		ready := store.poll_buffer_version(op.dependencies[0], cx)!
		if ready.value == none { return false }
		if op.kind == 'rpc_diagnostics' {
			op.dependencies = [store.pull_diagnostics_for_buffer(op.buffer_id, mut cx)!]
			op.stage = 'pulling'
		} else {
			request_id := cx.begin_request(0, if op.method == 'textDocument/documentLink' {
				'document_links.fetch_document_links'
			} else {
				'semantic_tokens.fetch_semantic_tokens_for_buffer'
			}, json2.encode({
				'buffer_id': op.buffer_id.str()
				'server_id': op.server_id.str()
			}))
			fetch_id := cx.allocate_id()
			store.pending_requests[fetch_id] = RequestOperation{ id: fetch_id, kind: 'external_cache_fetch', buffer_id: op.buffer_id, children: [RequestChild{ request_id: request_id }] }
			envelope := json2.decode[RpcEnvelope](op.query)!
			op.dependencies = [store.serve_lsp_query(envelope, fetch_id, mut cx)]
			op.stage = 'serving'
		}
		store.pending_requests[id] = op
		return false
	}
	if op.stage == 'pulling' {
		if store.finish_pull_diagnostics_for_buffer(op.dependencies[0], mut cx)!.value == none {
			return false
		}
	} else if op.stage == 'serving' {
		if !store.resume_local_query(op.dependencies[0], mut cx)! { return false }
	}
	op.done = true
	store.pending_requests[id] = op
	return true
}

pub fn (mut store LspStore) handle_lsp_query_response(envelope RpcQueryResponse, mut cx LspContext) ! {
	if store.mode != .remote || !store.remote.upstream_client { return }
	if envelope.request_id in cx.requests {
		cx.complete_request(envelope.request_id, RequestResult{ result: envelope.result.clone(), error: envelope.error.clone() })!
	} else {
		cx.emit('proto.handle_lsp_response', store.remote.upstream_project_id, {
			'response': json2.encode(envelope.clone())
		})
	}
}

pub fn (mut store LspStore) handle_resolve_code_action(envelope RpcEnvelope, mut cx LspContext) !u64 {
	action := deserialize_code_action(json2.decode[SerializedCodeAction](envelope.payload)!)!
	return store.resolve_code_action(envelope.buffer_id, action, mut cx)
}

pub fn (mut store LspStore) handle_apply_code_action(envelope RpcEnvelope, mut cx LspContext) !u64 {
	action := deserialize_code_action(json2.decode[SerializedCodeAction](envelope.payload)!)!
	id := store.apply_code_action(envelope.buffer_id, action, false, mut cx)!
	store.attach_rpc_sender(id, &envelope)
	return id
}

fn (mut store LspStore) attach_rpc_sender(id u64, envelope &RpcEnvelope) {
	if mut op := store.pending_requests[id] {
		op.sender_id = envelope.original_sender_id or { envelope.sender_id }
		op.remote_request_id = envelope.request_id
		store.pending_requests[id] = op
	}
}

pub fn (mut store LspStore) handle_register_buffer_with_language_servers(envelope RpcEnvelope, mut cx LspContext) ! {
	if envelope.buffer_id == 0 { return error('invalid buffer id') }
	if store.mode == .remote && store.remote.upstream_client {
		cx.emit('proto.RegisterBufferWithLanguageServers', store.remote.upstream_project_id, {
			'buffer_id':         envelope.buffer_id.str()
			'only_servers':      json2.encode(envelope.only_servers.clone())
			'only_server_names': json2.encode(envelope.only_server_names.clone())
		})
		return
	}
	if envelope.buffer_id !in cx.buffers { return error('buffer is not open') }
	selectors := selectors_from_envelope(&envelope)
	handle := store.register_buffer_with_language_servers(envelope.buffer_id, selectors, mut cx)
	// Pull even for a previously registered buffer, as the source does for
	// streamed diagnostics; registration alone does not imply a fresh report.
	store.pull_diagnostics_for_buffer(envelope.buffer_id, mut cx)!
	peer_id := envelope.original_sender_id or { envelope.sender_id }
	cx.emit('buffer_store.register_shared_lsp_handle', peer_id, {
		'buffer_id': envelope.buffer_id.str()
		'handle_id': handle.str()
	})
}

fn selectors_from_envelope(envelope &RpcEnvelope) []LanguageServerSelector {
	mut selectors := []LanguageServerSelector{}
	for id in envelope.only_servers { selectors << LanguageServerSelector{ id: id } }
	for name in envelope.only_server_names {
		selectors << LanguageServerSelector{ name: name.clone() }
	}
	return selectors
}

pub struct RenameEntryRequest implements IClone {
pub mut:
	entry_id        u64
	new_worktree_id u64
	new_path        string
}

pub fn (mut store LspStore) handle_rename_project_entry(envelope RpcEnvelope, mut cx LspContext) !u64 {
	request := json2.decode[RenameEntryRequest](envelope.payload)!
	if !valid_relative_symbol_path(request.new_path) { return error('invalid relative path') }
	new_worktree := cx.worktrees[request.new_worktree_id] or { return error('worktree not found') }
	for worktree_id, worktree in cx.worktrees {
		for _, entry in worktree.entries {
			if entry.id != request.entry_id { continue }
			old_path := worktree.abs_path.trim_right('/') + '/' + entry.path
			new_path := new_worktree.abs_path.trim_right('/') + '/' + request.new_path
			will := store.will_rename_entry(worktree_id, old_path, new_path, entry.is_dir, mut cx)
			id := cx.allocate_id()
			store.pending_requests[id] = RequestOperation{ id: id, kind: 'rename_entry', stage: 'will_rename', worktree_id: worktree_id, previous_path: old_path.clone(), path: new_path.clone(), is_dir: entry.is_dir, query: envelope.payload.clone(), dependencies: [will] }
			return id
		}
	}
	return error('worktree not found')
}

pub fn (mut store LspStore) finish_rename_project_entry(id u64, mut cx LspContext) !Pending[string] {
	mut op := store.pending_requests[id] or { return error('unknown rename entry operation') }
	if op.done { return Pending[string]{ value: op.result } }
	if op.stage == 'will_rename' {
		outcome := store.resume_will_rename_entry(op.dependencies[0], mut cx) or { Pending[ProjectTransaction]{ value: ProjectTransaction{} } }
		if outcome.value == none { return Pending[string]{} }
		request_id := cx.begin_request(0, 'worktree_store.handle_rename_project_entry', op.query.clone())
		op.children = [RequestChild{ request_id: request_id }]
		op.stage = 'rename'
		store.pending_requests[id] = op
		return Pending[string]{}
	}
	request := cx.requests[op.children[0].request_id] or { return Pending[string]{} }
	if !request.complete { return Pending[string]{} }
	store.did_rename_entry(op.worktree_id, op.previous_path, op.path, op.is_dir, mut cx)
	if request.error != '' { return error(request.error) }
	op.done = true
	op.result = request.result.clone()
	result := op.result.clone()
	store.pending_requests[id] = op
	return Pending[string]{ value: result }
}

pub struct DiagnosticSummaryUpdate implements IClone {
pub mut:
	worktree_id u64
	summaries   []ProtoDiagnosticSummary
}

pub fn (mut store LspStore) handle_update_diagnostic_summary(envelope RpcEnvelope, mut cx LspContext) ! {
	update := json2.decode[DiagnosticSummaryUpdate](envelope.payload)!
	mut paths := map[u64][]ProjectPath{}
	mut trees := store.diagnostic_summaries[update.worktree_id].clone()
	for summary in update.summaries {
		if !valid_relative_symbol_path(summary.path) { return error('invalid path') }
		mut servers := trees[summary.path].clone()
		if summary.error_count == 0 && summary.warning_count == 0 {
			servers.delete(summary.language_server_id)
		} else {
			servers[summary.language_server_id] = DiagnosticSummary{ error_count: summary.error_count, warning_count: summary.warning_count }
		}
		if servers.len == 0 {
			trees.delete(summary.path)
		} else {
			trees[summary.path.clone()] = servers
		}
		mut changed := paths[summary.language_server_id].clone()
		changed << ProjectPath{ worktree_id: update.worktree_id, path: summary.path.clone() }
		paths[summary.language_server_id] = changed
	}
	store.diagnostic_summaries[update.worktree_id] = trees
	if store.downstream_client_connected {
		cx.emit('proto.UpdateDiagnosticSummary', store.downstream_project_id, {
			'update': envelope.payload.clone()
		})
	}
	for server_id, changed in paths {
		cx.emit('DiagnosticsUpdated', server_id, {
			'paths': json2.encode(changed.clone())
		})
	}
}

pub struct StartServerRequest implements IClone {
pub mut:
	id            u64
	name          string
	language_name ?string
	worktree_id   ?u64
	capabilities  SyncedServerCapabilities
}

pub fn (mut store LspStore) handle_start_language_server(envelope RpcEnvelope, mut cx LspContext) ! {
	server := json2.decode[StartServerRequest](envelope.payload) or { return error('invalid server') }
	store.insert_synced_server_capabilities(server.id, json2.encode(server.capabilities.clone()))
	if language := server.language_name {
		store.try_register_remote_adapter_locally(server.name, language, mut cx)
	}
	store.language_server_statuses[server.id] = LanguageServerStatus{ name: server.name.clone(), language_name: server.language_name, worktree: server.worktree_id }
	cx.emit('LanguageServerAdded', server.id, {
		'name':        server.name.clone()
		'worktree_id': (server.worktree_id or { u64(0) }).str()
	})
	cx.notify()
}

pub struct UpdateServerRequest implements IClone {
pub mut:
	variant     string
	token       ?ProgressToken
	progress    LanguageServerProgress
	server_name ?string
	payload     string
}

pub fn (mut store LspStore) handle_update_language_server(envelope RpcEnvelope, mut cx LspContext) ! {
	update := json2.decode[UpdateServerRequest](envelope.payload)!
	match update.variant {
		'work_start', 'work_progress' {
			token := update.token or { return error('missing progress token') }
			mut progress := update.progress.clone()
			progress.last_update_at = cx.now_ms
			progress.is_disk_based_diagnostics_progress = false
			if update.variant == 'work_start' {
				store.on_lsp_work_start(envelope.server_id, token, progress, mut cx)
			} else {
				progress.title = none
				store.on_lsp_work_progress(envelope.server_id, token, progress, mut cx)
			}
		}
		'work_end' {
			store.on_lsp_work_end(envelope.server_id, update.token or { return error('missing progress token') }, mut cx)
		}
		'disk_diagnostics_updating' {
			store.disk_based_diagnostics_started(envelope.server_id, mut cx)
		}
		'disk_diagnostics_updated' {
			store.disk_based_diagnostics_finished(envelope.server_id, mut cx)
		}
		'removed' {
			store.language_server_statuses.delete(envelope.server_id)
			store.cleanup_lsp_data(envelope.server_id)
			cx.emit('LanguageServerRemoved', envelope.server_id, {})
			cx.notify()
		}
		'status', 'registered_for_buffer', 'metadata' {
			cx.emit('LanguageServerUpdate', envelope.server_id, {
				'name':    update.server_name or { '' }
				'variant': update.variant.clone()
				'payload': update.payload.clone()
			})
		}
		else { return error('invalid variant') }
	}
}

pub struct LanguageServerLogRequest implements IClone {
pub mut:
	log_type ?ProtoLanguageServerLogType
	message  string
}

pub fn (store &LspStore) handle_language_server_log(envelope RpcEnvelope, mut cx LspContext) ! {
	request := json2.decode[LanguageServerLogRequest](envelope.payload)!
	type_value := request.log_type or { return error('invalid language server log type') }
	log_type := LanguageServerLogType.from_proto(type_value)
	cx.emit('LanguageServerLog', envelope.server_id, {
		'log_type': json2.encode(log_type.clone())
		'message':  request.message.clone()
	})
}

pub fn (store &LspStore) handle_lsp_ext_cancel_flycheck(envelope RpcEnvelope, mut cx LspContext) {
	if envelope.server_id in cx.servers {
		cx.emit('lsp.notify', envelope.server_id, {
			'method':  'rust-analyzer/cancelFlycheck'
			'payload': 'null'
		})
	}
}

pub fn (store &LspStore) handle_lsp_ext_clear_flycheck(envelope RpcEnvelope, mut cx LspContext) {
	if envelope.server_id in cx.servers {
		cx.emit('lsp.notify', envelope.server_id, {
			'method':  'rust-analyzer/clearFlycheck'
			'payload': 'null'
		})
	}
}

pub fn (store &LspStore) handle_lsp_ext_run_flycheck(envelope RpcEnvelope, current_file_only bool, mut cx LspContext) ! {
	if envelope.server_id !in cx.servers { return }
	mut uri := ''
	if current_file_only && envelope.buffer_id != 0 {
		if buffer := cx.buffers[envelope.buffer_id] {
			if file := buffer.file {
				if file.is_local { uri = file_path_to_lsp_url(file.abs_path)! }
			}
		}
	}
	cx.emit('lsp.notify', envelope.server_id, {
		'method':  'rust-analyzer/runFlycheck'
		'payload': json2.encode({
			'text_document': uri
		})
	})
}

pub fn (mut store LspStore) handle_execute_lsp_command(envelope RpcEnvelope, mut cx LspContext) !u64 {
	request := json2.decode[ExecuteCommandRequest](envelope.payload)!
	return store.execute_lsp_command(envelope.server_id, request.command, request.arguments, mut cx)
}
