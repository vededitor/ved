module lspstore

import json2

pub fn (store &LspStore) relevant_server_ids_for_capability_check(buffer_id u64, cx &LspContext) []u64 {
	if store.mode == .local { return store.local.buffers_opened_in_servers[buffer_id].keys() }
	buffer := cx.buffers[buffer_id] or { return []u64{} }
	language := cx.languages[buffer.language_name] or { return []u64{} }
	mut ids := []u64{}
	for id, status in store.language_server_statuses {
		if status.name in language.server_names { ids << id }
	}
	return ids
}

pub fn (store &LspStore) synced_server_capabilities(server &LanguageServer) SyncedServerCapabilities {
	mut result := SyncedServerCapabilities{ server_capabilities: server.capabilities.clone() }
	if store.mode == .local {
		if initial := store.local.initial_server_capabilities[server.id] {
			result.initial_server_capabilities = initial.clone()
		}
		if registration := store.local.language_server_dynamic_registrations[server.id] {
			mut documents := map[string][]TextDocumentRegistration{}
			for method, registrations in registration.text_documents {
				if registrations.len > 0 { documents[method.clone()] = registrations.clone() }
			}
			if documents.len > 0 { result.text_document_registrations = documents }
		}
	}
	return result
}

pub fn (store &LspStore) serialize_synced_server_capabilities(server &LanguageServer) string {
	capabilities := store.synced_server_capabilities(server)
	mut wire := decode_capability_wire_object(encode_server_capabilities(&capabilities.server_capabilities)) or { map[string]CapabilityWireValue{} }
	if initial := capabilities.initial_server_capabilities {
		wire['zedInitialServerCapabilities'] = decode_capability_wire_value(encode_server_capabilities(&initial)) or { json2.Null{} }
	}
	if registrations := capabilities.text_document_registrations {
		mut by_method := map[string]CapabilityWireValue{}
		for method, values in registrations {
			mut by_id := map[string]CapabilityWireValue{}
			for registration in values {
				selector := if compiled := registration.document_selector {
					decode_capability_wire_value(compiled.serialize()) or { CapabilityWireValue([]CapabilityWireValue{}) }
				} else {
					CapabilityWireValue(json2.Null{})
				}
				by_id[registration.id.clone()] = CapabilityWireValue({
					'document_selector':   selector
					'server_capabilities': decode_capability_wire_value(encode_server_capabilities(&registration.server_capabilities)) or { CapabilityWireValue(map[string]CapabilityWireValue{}) }
				})
			}
			by_method[method.clone()] = CapabilityWireValue(by_id)
		}
		wire['zedTextDocumentRegistrations'] = CapabilityWireValue(by_method)
	}
	return CapabilityWireValue(wire).json_str()
}

pub fn (store &LspStore) notify_server_capabilities_updated(server &LanguageServer, mut cx LspContext) {
	values := {
		'capabilities':      store.serialize_synced_server_capabilities(server)
		'binary':            json2.encode(server.binary)
		'configuration':     server.configuration.clone()
		'workspace_folders': json2.encode(server.workspace_folders.keys())
		'name':              server.name.clone()
	}
	if store.downstream_client_connected {
		mut downstream := values.clone()
		downstream['server_id'] = server.id.str()
		cx.emit('proto.UpdateLanguageServer.MetadataUpdated', store.downstream_project_id, downstream)
	}
	cx.emit('LanguageServerUpdate.MetadataUpdated', server.id, values)
}

pub fn (mut store LspStore) insert_synced_server_capabilities(server_id u64, encoded string) {
	mut parsing := LspContext{}
	defer {
		for effect in parsing.effects {
			if effect.kind == 'log' { eprintln(effect.values['message']) }
		}
	}
	capabilities := deserialize_synced_server_capabilities(encoded, mut parsing) or {
		eprintln(err.msg())
		return
	}
	store.lsp_server_capabilities[server_id] = capabilities.server_capabilities
	if initial := capabilities.initial_server_capabilities {
		store.lsp_server_initial_capabilities[server_id] = initial
	} else {
		store.lsp_server_initial_capabilities.delete(server_id)
	}
	if registrations := capabilities.text_document_registrations {
		store.lsp_server_text_document_registrations[server_id] = registrations
	} else {
		store.lsp_server_text_document_registrations.delete(server_id)
	}
}

fn deserialize_synced_server_capabilities(encoded string, mut cx LspContext) !SyncedServerCapabilities {
	wire := decode_capability_wire_object(encoded)!
	mut server_wire := wire.clone()
	// Synced metadata is flattened beside the LSP capabilities, but is not part
	// of their retained external JSON. Avoid reviving removed registrations.
	for key in ['zedInitialServerCapabilities', 'zedTextDocumentRegistrations',
		'initial_server_capabilities', 'text_document_registrations'] {
		server_wire.delete(key)
	}
	server_value := wire['server_capabilities'] or { CapabilityWireValue(server_wire) }
	mut capabilities := SyncedServerCapabilities{ server_capabilities: decode_server_capabilities(server_value.json_str())! }
	initial := wire['zedInitialServerCapabilities'] or { wire['initial_server_capabilities'] or { CapabilityWireValue(json2.Null{}) } }
	if initial !is json2.Null {
		capabilities.initial_server_capabilities = decode_server_capabilities(initial.json_str())!
	}
	registrations := wire['zedTextDocumentRegistrations'] or { wire['text_document_registrations'] or { CapabilityWireValue(json2.Null{}) } }
	if registrations !is json2.Null {
		capabilities.text_document_registrations = deserialize_synced_text_document_registrations(registrations, mut cx)!
	}
	return capabilities
}

fn deserialize_synced_text_document_registrations(value CapabilityWireValue, mut cx LspContext) !map[string][]TextDocumentRegistration {
	if value !is map[string]CapabilityWireValue {
		return error('text document registrations must be a method map')
	}
	mut converted := map[string][]TextDocumentRegistration{}
	for method, registrations in value {
		mut entries := []TextDocumentRegistration{}
		if registrations is map[string]CapabilityWireValue {
			for id, registration in registrations {
				entries << deserialize_synced_text_document_registration(registration, id.clone(), method.clone(), mut cx)!
			}
		} else if registrations is []CapabilityWireValue {
			// Also accept the earlier normalized adapter envelope, rebuilding its
			// selectors from original filter values just like canonical wire data.
			for registration in registrations {
				if registration !is map[string]CapabilityWireValue {
					return error('text document registration must be an object')
				}
				owned_registration := CapabilityWireValue(registration.clone())
				id := registration['id'] or { return error('normalized text document registration has no ID') }
				if id !is string { return error('text document registration ID must be a string') }
				entries << deserialize_synced_text_document_registration(owned_registration, id.clone(), method.clone(), mut cx)!
			}
		} else {
			return error('text document registrations must be an ID map')
		}
		converted[method.clone()] = entries.clone()
	}
	return converted
}

fn deserialize_synced_text_document_registration(value CapabilityWireValue, id string, method string, mut cx LspContext) !TextDocumentRegistration {
	if value !is map[string]CapabilityWireValue {
		return error('text document registration must be an object')
	}
	server_value := value['server_capabilities'] or { return error('text document registration has no server capabilities') }
	mut registration := TextDocumentRegistration{
		id:                  id
		method:              method
		server_capabilities: decode_server_capabilities(server_value.json_str())!
	}
	if selector := value['document_selector'] {
		if selector !is json2.Null {
			registration.document_selector = CompiledDocumentSelector.deserialize(selector.json_str(), mut cx)!
		}
	}
	return registration
}

pub fn (mut store LspStore) refresh_document_highlights(server_id ?u64, mut cx LspContext) {
	cx.emit('RefreshDocumentHighlights', server_id or { 0 }, {})
	if store.downstream_client_connected {
		cx.emit('proto.RefreshDocumentHighlights', store.downstream_project_id, {
			'server_id': json2.encode(server_id)
		})
	}
}

pub fn (mut store LspStore) handle_refresh_document_highlights(server_id ?u64, mut cx LspContext) {
	store.refresh_document_highlights(server_id, mut cx)
}

pub fn (store &LspStore) remote_document_selector_context(server_id u64, language_name string, path DocumentSelectorPath, cx &LspContext) ?DocumentSelectorContext {
	if language_name == '' { return none }
	status := store.language_server_statuses[server_id] or { return none }
	language := cx.languages[language_name] or { return none }
	if status.name !in language.server_names { return none }
	// Without the host adapter we cannot manufacture its language ID. The
	// synced-metadata path must fail closed when this lookup is unavailable.
	adapter := store.local.adapters[status.name] or { return none }
	return DocumentSelectorContext{ language_id: adapter.language_id(language_name), path: path }
}

pub fn (store &LspStore) remote_text_document_capability_matches(buffer_id u64, server_id u64, method string, cx &LspContext) bool {
	buffer := cx.buffers[buffer_id] or { return false }
	path := if file := buffer.file {
		DocumentSelectorPath.for_file(&file, cx)
	} else {
		DocumentSelectorPath{ kind: .unknown }
	}
	context := store.remote_document_selector_context(server_id, buffer.language_name.clone(), path, cx)
	initial := if value := store.lsp_server_initial_capabilities[server_id] {
		?ServerCapabilities(value)
	} else {
		?ServerCapabilities(none)
	}
	merged := if value := store.lsp_server_capabilities[server_id] {
		?ServerCapabilities(value)
	} else {
		?ServerCapabilities(none)
	}
	registrations := if value := store.lsp_server_text_document_registrations[server_id][text_document_registration_method(method)] {
		?[]TextDocumentRegistration(value)
	} else {
		?[]TextDocumentRegistration(none)
	}
	return remote_text_document_capabilities_match(initial, merged, registrations, context, method)
}

pub fn (store &LspStore) text_document_capability_matches_for_server(buffer_id u64, server_id u64, method string, cx &LspContext) bool {
	if store.mode == .remote {
		return store.remote_text_document_capability_matches(buffer_id, server_id, method, cx)
	}
	buffer := cx.buffers[buffer_id] or { return false }
	for item in store.local.language_servers_for_buffer(buffer_id, cx) {
		if item.server.id != server_id { continue }
		for capabilities in text_document_capabilities_for_buffer(&store.local, method, &buffer, &item.adapter, &item.server, cx) {
			if capabilities.server_capabilities.supports(method) { return true }
		}
		return false
	}
	return false
}

pub fn (store &LspStore) check_if_any_relevant_text_document_server_matches(buffer_id u64, method string, required_server_name string, cx &LspContext) bool {
	for server_id in store.relevant_server_ids_for_capability_check(buffer_id, cx) {
		if required_server_name != '' {
			status := store.language_server_statuses[server_id] or { continue }
			if status.name != required_server_name { continue }
		}
		if store.text_document_capability_matches_for_server(buffer_id, server_id, method, cx) {
			return true
		}
	}
	return false
}

pub fn (store &LspStore) is_capable_for_proto_request(buffer_id u64, method string, cx &LspContext) bool {
	return store.check_if_any_relevant_text_document_server_matches(buffer_id, method, '', cx)
}

pub fn (store &LspStore) language_server_capable_of_lsp_request(buffer_id u64, server_id u64, method string, cx &LspContext) bool {
	return store.text_document_capability_matches_for_server(buffer_id, server_id, method, cx)
}

pub fn (store &LspStore) all_capable_for_proto_request(buffer_id u64, method string, required_server_name string, cx &LspContext) map[u64]string {
	mut result := map[u64]string{}
	for id in store.relevant_server_ids_for_capability_check(buffer_id, cx) {
		status := store.language_server_statuses[id] or { continue }
		if required_server_name != '' && required_server_name != status.name { continue }
		if store.remote_text_document_capability_matches(buffer_id, id, method, cx) {
			result[id] = status.name.clone()
		}
	}
	return result
}

pub fn (store &LspStore) supports_range_formatting(buffer_id u64, cx &LspContext) bool {
	buffer := cx.buffers[buffer_id] or { return false }
	for formatter in buffer.formatting_settings.formatter {
		match formatter.kind {
			.none, .external, .code_action {}
			.prettier { return true }
			.auto {
				if buffer.formatting_settings.prettier_allowed || store.check_if_any_relevant_text_document_server_matches(buffer_id, 'textDocument/rangeFormatting', '', cx) {
					return true
				}
			}
			.language_server {
				if store.check_if_any_relevant_text_document_server_matches(buffer_id, 'textDocument/rangeFormatting', formatter.server_name.clone(), cx) {
					return true
				}
			}
		}
	}
	return false
}

pub fn (mut store LspStore) send_lsp_proto_request(buffer_id u64, project_id u64, method string, payload string, mut cx LspContext) !u64 {
	if !store.is_capable_for_proto_request(buffer_id, method, cx) { return 0 }
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	id := cx.begin_request(0, 'proto.LspCommand', json2.encode(RpcEnvelope{ project_id: project_id, buffer_id: buffer_id, method: method.clone(), payload: payload, version: buffer.version, version_vector: buffer.version_vector.clone() }))
	store.transport_requests[id] = TransportRequest{ id: id, buffer_id: buffer_id, method: method, remote: true }
	return id
}

pub fn (mut store LspStore) request_lsp(buffer_id u64, selected_server u64, method string, payload string, mut cx LspContext) !u64 {
	if upstream := store.upstream_client() {
		return store.send_lsp_proto_request(buffer_id, upstream.project_id, method, payload, mut cx)
	}
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut chosen := ?LanguageServer(none)
	mut early := ?string(none)
	if store.mode == .local {
		for item in store.local.language_servers_for_buffer(buffer_id, cx) {
			if selected_server != 0 && item.server.id != selected_server { continue }
			capabilities := applicable_lsp_command_capabilities_for_buffer(&store.local, method, &buffer, &item.adapter, &item.server, cx)
			if capabilities.len > 0 {
				policy := store.request_policies['${item.server.id}:${method}'] or { RequestPolicy{} }
				if response := policy.early_response {
					if early == none { early = response }
				} else {
					chosen = item.server.clone()
					break
				}
			}
			if selected_server != 0 { break }
		}
	}
	server := chosen or {
		if response := early {
			id := cx.allocate_id()
			cx.requests[id] = HostRequest{ id: id, server_id: selected_server, method: method, complete: true, result: response }
			return id
		}
		return 0
	}
	file := buffer.file or { return 0 }
	if !file.is_local { return 0 }
	policy := store.request_policies['${server.id}:${method}'] or { RequestPolicy{} }
	if policy.conversion_error != '' {
		message := '${method} via ${server.name} failed: ${policy.conversion_error}'
		if should_log_lsp_request_failure(message) { cx.log(message.clone()) }
		return error(message)
	}
	id := cx.begin_request(server.id, method.clone(), payload)
	store.transport_requests[id] = TransportRequest{
		id:          id
		buffer_id:   buffer_id
		server_id:   server.id
		method:      method
		status:      policy.status
		deadline_ms: if store.settings.request_timeout_ms == 0 {
			i64(0)
		} else {
			cx.now_ms + store.settings.request_timeout_ms
		}
	}
	if status := policy.status {
		store.on_lsp_work_start(server.id, ProgressToken{ kind: .number, number: int(id) }, LanguageServerProgress{ message: status, last_update_at: cx.now_ms }, mut cx)
	}
	return id
}

pub fn (mut store LspStore) poll_transport_requests(mut cx LspContext) {
	for id, original in store.transport_requests.clone() {
		if original.complete { continue }
		mut request := cx.requests[id] or { continue }
		if !request.complete && !request.cancelled && original.deadline_ms > 0 && cx.now_ms >= original.deadline_ms {
			request.complete = true
			request.error = 'language server request timed out'
			cx.requests[id] = request.clone()
			cx.emit('lsp.cancel_request', request.server_id, {
				'id': id.str()
			})
		}
		if !request.complete && !request.cancelled { continue }
		mut transport := original.clone()
		transport.complete = true
		transport.error = request.error.clone()
		if transport.status != none {
			store.on_lsp_work_end(transport.server_id, ProgressToken{ kind: .number, number: int(id) }, mut cx)
		}
		if request.error != '' && should_log_lsp_request_failure(request.error) {
			cx.log('${transport.method} via server ${transport.server_id} failed: ${request.error}')
		}
		store.transport_requests[id] = transport
	}
}

pub fn (store &LspStore) running_language_servers_for_local_buffer(buffer_id u64, cx &LspContext) []ServerAndAdapter {
	if store.mode != .local { return []ServerAndAdapter{} }
	return store.local.language_servers_for_buffer(buffer_id, cx)
}

pub fn (store &LspStore) language_servers_for_local_buffer(buffer_id u64, cx &LspContext) []u64 {
	if store.mode != .local { return []u64{} }
	return store.local.language_server_ids_for_buffer(buffer_id, cx)
}

pub fn (store &LspStore) language_server_ids_for_opened_buffer(buffer_id u64) ?[]u64 {
	if store.mode != .local { return none }
	servers := (store.local.buffers_opened_in_servers[buffer_id] or { return none }).clone()
	return servers.keys()
}

pub fn (store &LspStore) language_server_for_local_buffer(buffer_id u64, server_id u64, cx &LspContext) ?ServerAndAdapter {
	for item in store.running_language_servers_for_local_buffer(buffer_id, cx) {
		if item.server.id == server_id { return item }
	}
	return none
}
