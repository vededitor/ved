module lspstore

import json2
import os

// LSP transport is an external module. It decodes protocol values into this typed
// callback input and routes responses using request_id; no callback is silently
// accepted merely because its transport adapter is unavailable.
pub struct IncomingLspMessage implements IClone {
pub mut:
	server_id           u64
	request_id          ?u64
	method              string
	diagnostics         PublishDiagnosticsParams
	configuration_items []WorkspaceConfigurationItem
	capability_params   string
	edit                WorkspaceEdit
	token               ProgressToken
	progress            ProgressParams
	message_type        int
	message             string
	actions             []MessageActionItem
	uri                 string
	external            bool
	take_focus          bool
	selection           ?LspRange
	verbose             ?string
}

pub struct WorkspaceConfigurationItem implements IClone {
pub mut:
	scope_uri ?string
	section   ?string
}

pub enum IncomingLspStage {
	diagnostics
	configuration
	capabilities
	workspace_edit
	prompt
	document
	complete
}

pub struct IncomingLspOperation implements IClone {
pub mut:
	id                   u64
	message              IncomingLspMessage
	stage                IncomingLspStage
	request_id           u64
	adapter              CachedLspAdapter
	delegate             LocalLspAdapterDelegate
	configuration_id     u64
	configuration_index  int
	configuration_by_uri map[string]string
	toolchain            ?string
	response             string
}

pub struct ProcessedDiagnostics implements IClone {
pub mut:
	params             PublishDiagnosticsParams
	retained_group_ids []u64
}

pub struct ExternalCapabilityUpdate implements IClone {
pub mut:
	server_capabilities         ServerCapabilities
	initial_server_capabilities ?ServerCapabilities
	text_document_registrations map[string][]TextDocumentRegistration
	dynamic_registrations       DynamicRegistrations
}

fn reply_to_lsp(message &IncomingLspMessage, response string, mut cx LspContext) {
	if request_id := message.request_id {
		cx.emit('lsp.response', message.server_id, {
			'request_id': request_id.str()
			'result':     response
		})
	}
}

fn incoming_prompt_level(message_type int) PromptLevel {
	return match message_type {
		1 { .critical }
		2 { .warning }
		else { .info }
	}
}

pub fn (mut store LspStore) handle_lsp_message(message IncomingLspMessage, mut cx LspContext) !u64 {
	server_id := message.server_id
	state := store.local.language_servers[server_id] or { return error('language server not found') }
	adapter := state.adapter.clone()
	mut operation := IncomingLspOperation{ id: cx.allocate_id(), message: message.clone(), adapter: adapter.clone() }
	match message.method {
		'textDocument/publishDiagnostics' {
			operation.stage = .diagnostics
			// Adapter preprocessing and its retained-old-diagnostic predicate are
			// external behavior. The result supplies both processed data and the
			// exact retained group IDs; pulled diagnostics are always preserved.
			operation.request_id = cx.begin_request(server_id, 'adapter.processDiagnostics', json2.encode({
				'adapter':              adapter.name.clone()
				'params':               json2.encode(message.diagnostics)
				'previous_diagnostics': json2.encode(store.local.diagnostics)
			}))
		}
		'workspace/configuration' {
			if store.mode != .local { return error('Expected the LSP store to be in a local mode') }
			mut found := false
			for key, value in store.local.language_server_ids {
				if value.id == server_id {
					seed := store.local.language_server_seeds[key]
					operation.toolchain = seed.toolchain
					found = true
					break
				}
			}
			if !found { return error('Expected the LSP store to be in a local mode') }
			operation.delegate = store.local.server_delegates[server_id] or { return error('language server delegate not found') }
			operation.stage = .configuration
		}
		'workspace/workspaceFolders' {
			mut folders := []map[string]string{}
			if server := store.local.language_server_for_id(server_id) {
				mut uris := server.workspace_folders.keys()
				uris.sort()
				for uri in uris {
					path := lsp_uri_to_path(uri.clone()) or { uri.clone() }
					folders << {
						'uri':  uri
						'name': os.file_name(path)
					}
				}
				reply_to_lsp(&message, json2.encode(folders), mut cx)
			} else {
				reply_to_lsp(&message, 'null', mut cx)
			}
			return 0
		}
		'window/workDoneProgress/create' {
			// Respond even though the request otherwise only records a token;
			// servers such as gopls wait for this response during initialization.
			if mut status := store.language_server_statuses[server_id] {
				status.progress_tokens[message.token.key()] = message.token.clone()
				store.language_server_statuses[server_id] = status
			}
			reply_to_lsp(&message, 'null', mut cx)
			return 0
		}
		'client/registerCapability', 'client/unregisterCapability' {
			if store.mode != .local {
				reply_to_lsp(&message, 'null', mut cx)
				return 0
			}
			operation.stage = .capabilities
			operation.request_id = cx.begin_request(server_id, 'external.capabilities.${message.method}', message.capability_params.clone())
		}
		'workspace/applyEdit' {
			operation.stage = .workspace_edit
			operation.request_id = store.on_lsp_workspace_edit(message.edit, server_id, mut cx)!
		}
		'workspace/inlayHint/refresh' {
			store.refresh_inlay_hints(server_id, mut cx)
			reply_to_lsp(&message, 'null', mut cx)
			return 0
		}
		'workspace/codeLens/refresh' {
			store.refresh_code_lens(server_id, mut cx)
			reply_to_lsp(&message, 'null', mut cx)
			return 0
		}
		'workspace/semanticTokens/refresh' {
			store.refresh_semantic_tokens(server_id, mut cx)
			reply_to_lsp(&message, 'null', mut cx)
			return 0
		}
		'workspace/diagnostic/refresh' {
			store.pull_workspace_diagnostics(server_id)
			if store.downstream_client_connected {
				cx.emit('proto.PullWorkspaceDiagnostics', store.downstream_project_id, {
					'server_id': server_id.str()
				})
			}
			// Respond before pulling. Awaiting the same server here deadlocks
			// servers that bound concurrent requests and wait for our response.
			reply_to_lsp(&message, 'null', mut cx)
			store.pull_document_diagnostics_for_server(server_id, none, mut cx)
			return 0
		}
		'window/showMessageRequest', 'window/showMessage' {
			channel := if message.method == 'window/showMessageRequest' {
				cx.begin_request(server_id, 'host.awaitPromptAction', 'null')
			} else {
				cx.allocate_id()
			}
			request := LanguageServerPromptRequest.new(incoming_prompt_level(message.message_type), message.message.clone(), if message.method == 'window/showMessage' {
				[]MessageActionItem{}
			} else {
				message.actions.clone()
			}, adapter.name.clone(), channel)
			cx.prompt_requests[request.id] = request.clone()
			cx.emit('language_server_prompt', server_id, {
				'request': json2.encode(request)
			})
			if message.method == 'window/showMessage' { return 0 }
			operation.stage = .prompt
			operation.request_id = channel
		}
		'window/showDocument' {
			channel := cx.begin_request(server_id, 'host.awaitShowDocument', 'null')
			request := LanguageServerShowDocumentRequest{ uri: message.uri.clone(), external: message.external, take_focus: message.take_focus, selection: message.selection, response_channel: channel }
			cx.show_document_requests[channel] = request.clone()
			cx.emit('language_server_show_document', server_id, {
				'request': json2.encode(request)
			})
			operation.stage = .document
			operation.request_id = channel
		}
		'$/progress' {
			store.on_lsp_progress(message.progress, server_id, adapter.disk_based_diagnostics_progress_token, mut cx)
			return 0
		}
		'window/logMessage' {
			cx.emit('language_server_log', server_id, {
				'type':    json2.encode(LanguageServerLogType{ kind: .log, message_type: message.message_type })
				'message': message.message.clone()
			})
			return 0
		}
		'$/logTrace' {
			cx.emit('language_server_log', server_id, {
				'type':    json2.encode(LanguageServerLogType{ kind: .trace, verbose_info: message.verbose })
				'message': message.message.clone()
			})
			return 0
		}
		else { return error('unregistered language server callback ${message.method}') }
	}
	id := operation.id
	store.local.incoming_operations[id] = operation
	return id
}

pub fn (mut store LspStore) resume_lsp_message(id u64, mut cx LspContext) !bool {
	mut operation := store.local.incoming_operations[id] or { return error('incoming operation ${id} not found') }
	if operation.stage == .complete { return true }
	match operation.stage {
		.diagnostics {
			encoded := cx.request_result(operation.request_id)!.value or { return false }
			processed := json2.decode[ProcessedDiagnostics](encoded)!
			mut retained := map[u64]bool{}
			for group_id in processed.retained_group_ids { retained[group_id] = true }
			store.merge_lsp_diagnostics(.pushed, [LspDiagnosticsUpdate{ server_id: operation.message.server_id, diagnostics: processed.params, disk_based_sources: operation.adapter.disk_based_diagnostic_sources.clone() }], DiagnosticRetention{ kind: .pushed_adapter, retained_group_ids: retained }, mut cx)!
			operation.response = 'null'
		}
		.configuration {
			for operation.configuration_index < operation.message.configuration_items.len {
				item := operation.message.configuration_items[operation.configuration_index]
				key := optional_token_key(item.scope_uri)
				if key in operation.configuration_by_uri {
					operation.configuration_index++
					continue
				}
				if operation.configuration_id == 0 {
					operation.configuration_id = store.local.workspace_configuration_for_adapter(operation.adapter.clone(), operation.delegate.clone(), operation.toolchain, item.scope_uri, mut cx)
				}
				encoded := store.local.resume_adapter_configuration(operation.configuration_id, mut cx)!.value or {
					store.local.incoming_operations[id] = operation
					return false
				}
				operation.configuration_by_uri[key] = encoded
				operation.configuration_id = 0
				operation.configuration_index++
			}
			mut response := []string{}
			for item in operation.message.configuration_items {
				encoded := operation.configuration_by_uri[optional_token_key(item.scope_uri)] or { continue }
				if section := item.section {
					value := json2.decode[json2.Any](encoded)!
					if value is map[string]json2.Any {
						field := value[section] or { json2.Any(json2.Null{}) }
						response << field.json_str()
					} else {
						response << 'null'
					}
				} else {
					response << encoded.clone()
				}
			}
			operation.response = '[' + response.join(',') + ']'
		}
		.capabilities {
			result := cx.request_result(operation.request_id) or {
				cx.log(err.msg())
				if operation.message.method == 'client/registerCapability' { return err }
				Pending[string]{ value: 'null' }
			}
			encoded := result.value or { return false }
			if encoded != 'null' {
				update := json2.decode[ExternalCapabilityUpdate](encoded)!
				server_id := operation.message.server_id
				store.lsp_server_capabilities[server_id] = update.server_capabilities.clone()
				store.lsp_server_text_document_registrations[server_id] = update.text_document_registrations.clone()
				store.local.language_server_dynamic_registrations[server_id] = update.dynamic_registrations
				if initial := update.initial_server_capabilities {
					store.local.initial_server_capabilities[server_id] = initial
				}
				if mut state := store.local.language_servers[server_id] {
					state.server.capabilities = update.server_capabilities.clone()
					cx.servers[server_id] = state.server.clone()
					store.local.language_servers[server_id] = state
				}
			}
			operation.response = 'null'
		}
		.workspace_edit {
			response := store.complete_on_lsp_workspace_edit(operation.request_id, mut cx)!.value or { return false }
			operation.response = json2.encode(response)
		}
		.prompt {
			response := (cx.request_result(operation.request_id) or { Pending[string]{ value: 'null' } }).value or { return false }
			if response != 'null' {
				cx.emit('adapter.process_prompt_response', operation.message.server_id, {
					'adapter':         operation.adapter.name.clone()
					'message':         operation.message.message.clone()
					'selected_action': response.clone()
				})
			}
			operation.response = response
		}
		.document {
			result := cx.request_result(operation.request_id) or { Pending[string]{ value: 'false' } }
			response := result.value or { return false }
			operation.response = json2.encode({
				'success': response == 'true'
			})
		}
		.complete {}
	}
	reply_to_lsp(&operation.message, operation.response.clone(), mut cx)
	operation.stage = .complete
	store.local.incoming_operations[id] = operation
	return true
}
