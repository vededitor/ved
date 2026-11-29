module lspstore

import json2

pub struct PulledBufferDiagnostics implements IClone {
pub mut:
	server_id        u64
	uri              string
	registration_id  ?string
	result_id        ?string
	unchanged        bool
	diagnostics      []LspDiagnostic
	default_response bool
}

pub struct DocumentDiagnosticsRequest implements IClone {
pub mut:
	uri                string
	previous_result_id ?string
	identifier         ?string
	registration_id    ?string
}

pub fn (mut store LspStore) pull_diagnostics(buffer_id u64, mut cx LspContext) !u64 {
	if buffer_id !in cx.buffers { return error('buffer is not open') }
	if store.mode == .remote {
		// RPC ignores these provider caps; the host pulls and propagates buffer
		// diagnostics. Its dummy response must not be merged by this peer.
		id := store.start_request_operation(buffer_id, none, 'textDocument/diagnostic', '{}', none, 'pull_diagnostics_remote', mut cx)!
		return id
	}
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'pull_diagnostics', buffer_id: buffer_id }
	for server_id in store.relevant_server_ids_for_capability_check(buffer_id, cx) {
		mut providers := []DocumentDiagnosticsRequest{}
		if caps := store.local.initial_server_capabilities[server_id] {
			if options := caps.diagnostic_provider {
				providers << DocumentDiagnosticsRequest{ uri: request_buffer_uri(buffer_id, cx), identifier: options.identifier }
			}
		}
		if registrations := store.local.language_server_dynamic_registrations[server_id] {
			for registration in registrations.text_documents['textDocument/diagnostic'] {
				adapter := store.language_server_adapter_for_id(server_id) or { continue }
				buffer := cx.buffers[buffer_id] or { continue }
				if !dynamic_text_document_registration_allows_buffer(&registration, &buffer, &adapter, cx) {
					continue
				}
				if options := registration.server_capabilities.diagnostic_provider {
					providers << DocumentDiagnosticsRequest{ uri: request_buffer_uri(buffer_id, cx), identifier: options.identifier, registration_id: registration.id.clone() }
				}
			}
		}
		for provider in providers {
			mut request := provider.clone()
			request.previous_result_id = store.result_id_for_buffer_pull(server_id, buffer_id, provider.registration_id, cx)
			request_id := store.request_lsp(buffer_id, server_id, 'textDocument/diagnostic', json2.encode(request.clone()), mut cx)!
			if request_id != 0 {
				op.children << RequestChild{ server_id: server_id, request_id: request_id }
			}
		}
	}
	op.done = op.children.len == 0
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (store &LspStore) diagnostic_registration_exists(server_id u64, registration_id ?string) bool {
	if store.mode != .local { return false }
	if id := registration_id {
		registrations := store.local.language_server_dynamic_registrations[server_id] or { return false }
		for registration in registrations.text_documents['textDocument/diagnostic'] {
			if registration.id == id { return true }
		}
		return false
	}
	caps := store.local.initial_server_capabilities[server_id] or { return false }
	return caps.diagnostic_provider != none
}

pub fn (mut store LspStore) pull_diagnostics_for_buffer(buffer_id u64, mut cx LspContext) !u64 {
	child := store.pull_diagnostics(buffer_id, mut cx)!
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: 'pull_diagnostics_for_buffer', buffer_id: buffer_id, dependencies: [child], retries_left: document_diagnostics_retrigger_limit }
	return id
}

pub fn (mut store LspStore) finish_pull_diagnostics_for_buffer(id u64, mut cx LspContext) !Pending[bool] {
	mut op := store.pending_requests[id] or { return error('unknown diagnostics operation') }
	if op.done { return Pending[bool]{ value: true } }
	if op.retry_at_ms > cx.now_ms { return Pending[bool]{} }
	if op.stage == 'retrigger' {
		op.dependencies = [store.pull_diagnostics(op.buffer_id, mut cx)!]
		op.stage = ''
	}
	child := store.pending_requests[op.dependencies[0]] or { return error('missing diagnostics pull') }
	for response in child.children {
		request := cx.requests[response.request_id] or { return Pending[bool]{} }
		if !request.complete && !request.cancelled { return Pending[bool]{} }
		if request.error != '' || request.cancelled {
			if request.retrigger && op.retries_left > 0 {
				op.retries_left--
				op.retry_at_ms = cx.now_ms + document_diagnostics_retrigger_delay_ms
				op.stage = 'retrigger'
				store.pending_requests[id] = op
				return Pending[bool]{}
			}
			if should_log_request_failure(request.error) && !request.cancelled {
				return error('pulling diagnostics: ${request.error}')
			}
			op.done = true
			store.pending_requests[id] = op
			return Pending[bool]{ value: true }
		}
	}
	completed := store.poll_request_operation(op.dependencies[0], mut cx)!.value or { return Pending[bool]{} }
	if completed.kind != 'pull_diagnostics_remote' && store.mode == .local {
		mut grouped := map[string][]LspDiagnosticsUpdate{}
		mut unchanged := map[string]map[string]bool{}
		mut registrations := map[string]?string{}
		for response in completed.children {
			sets := json2.decode[[]PulledBufferDiagnostics](response.result)!
			for set in sets {
				if set.default_response || !store.diagnostic_registration_exists(set.server_id, set.registration_id) {
					continue
				}
				reg_key := optional_token_key(set.registration_id)
				key := '${set.server_id}:${reg_key}'
				registrations[key] = set.registration_id
				if set.unchanged {
					mut uris := unchanged[reg_key].clone()
					uris[set.uri.clone()] = true
					unchanged[reg_key] = uris
				}
				mut disk_sources := []string{}
				if state := store.local.language_servers[set.server_id] {
					disk_sources = state.adapter.disk_based_diagnostic_sources.clone()
				}
				mut updates := grouped[key].clone()
				updates << LspDiagnosticsUpdate{
					server_id:          set.server_id
					diagnostics:        PublishDiagnosticsParams{
						uri:         set.uri.clone()
						diagnostics: if set.unchanged {
							[]LspDiagnostic{}
						} else {
							set.diagnostics.clone()
						}
					}
					result_id:          set.result_id
					registration_id:    set.registration_id
					disk_based_sources: disk_sources
				}
				grouped[key] = updates
			}
		}
		for key, updates in grouped {
			registration_id := registrations[key] or { none }
			reg_key := key.all_after(':')
			retention := DiagnosticRetention{ kind: .workspace_report, registration_id: registration_id, unchanged_uris: unchanged[reg_key].clone() }
			store.merge_lsp_diagnostics(.pulled, updates.clone(), retention, mut cx) or {
				cx.emit('log.error', 0, {
					'message': err.msg()
				})
			}
		}
	}
	op.done = true
	store.pending_requests[id] = op
	return Pending[bool]{ value: true }
}
