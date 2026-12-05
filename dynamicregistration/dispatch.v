// SPDX-License-Identifier: GPL-3.0-or-later
module dynamicregistration

import json2

fn refresh_capability(method &string, change CapabilityRegistrationChange, server_id int, host &Host) {
	if *method == 'textDocument/semanticTokens' {
		if change.ordered_capability_may_have_changed() {
			// Re-query already-open buffers, which would otherwise keep
			// tree-sitter-only highlighting until edited.
			host.refresh(.semantic_tokens, server_id)
		}
		return
	}
	if !change.applicability_may_have_changed() { return }
	match *method {
		'textDocument/inlayHint' { host.refresh(.inlay_hints, server_id) }
		'textDocument/documentSymbol' { host.refresh(.document_symbols, server_id) }
		'textDocument/documentHighlight' { host.refresh(.document_highlights, server_id) }
		'textDocument/codeLens' { host.refresh(.code_lens, server_id) }
		'textDocument/documentColor' { host.refresh(.document_colors, server_id) }
		'textDocument/foldingRange' { host.refresh(.folding_ranges, server_id) }
		'textDocument/documentLink' { host.refresh(.document_links, server_id) }
		else {}
	}
}

fn (mut store LspStore) register_one(server_id int, registration Registration, host &Host) ! {
	method := registration.method.clone()
	match method {
		'workspace/didChangeWatchedFiles' {
			if options := registration.register_options {
				if store.local {
					caps := host.decode_capability(&method, &options)!
					index := store.server_index(server_id)!
					host.on_lsp_did_change_watched_files(server_id, &registration.id, caps)
					if registration.id !in store.servers[index].dynamic.did_change_watched_files {
						store.servers[index].dynamic.did_change_watched_files << registration.id.clone()
					}
					host.notify_server_capabilities_updated(server_id, &store.servers[index].capabilities)
				}
			}
		}
		'workspace/didChangeConfiguration' {
			// Ignore payload since we notify clients of setting changes unconditionally, relying on them pulling the latest settings.
		}
		'workspace/didChangeWorkspaceFolders' {
			// In this case register options is an empty object, we can ignore it
			caps := Capability{ value: '{"changeNotifications":${json2.encode(registration.id.clone())},"supported":true}' }
			store.register_dynamic_capability(server_id, &method, registration.id, caps, host)!
		}
		'workspace/symbol' {
			caps := parse_register_capabilities(&method, registration.register_options, host)!
			store.register_dynamic_capability(server_id, &method, registration.id, caps, host)!
		}
		'workspace/fileOperations', 'workspace/executeCommand' {
			if options := registration.register_options {
				caps := host.decode_capability(&method, &options)!
				changed := store.register_dynamic_capability(server_id, &method, registration.id, caps, host)!
				if method == 'workspace/fileOperations' && changed {
					store.update_paths_watched_for_rename(server_id, host)
				}
			}
		}
		'textDocument/didChange' {
			selector := parse_text_document_registration(&registration, host)!
			if options := registration.register_options {
				kind := host.decode_sync_kind(&options)!
				if value := kind.value {
					store.register_dynamic_text_document_sync(server_id, &method, registration.id, selector.value,
						TextDocumentSyncOptions{ change: value }, host)!
				}
			}
		}
		'textDocument/didSave' {
			selector := parse_text_document_registration(&registration, host)!
			mut include_text := ?bool(none)
			if options := registration.register_options {
				include_text = (host.decode_include_text(&options)!).value
			}
			store.register_dynamic_text_document_sync(server_id, &method, registration.id, selector.value,
				TextDocumentSyncOptions{ save: TextDocumentSyncSaveOptions(SaveOptions{ include_text: include_text }) }, host)!
		}
		'textDocument/rangeFormatting', 'textDocument/formatting', 'textDocument/rename',
		'textDocument/inlayHint', 'textDocument/documentSymbol', 'textDocument/codeAction',
		'textDocument/prepareCallHierarchy', 'textDocument/definition',
		'textDocument/documentHighlight',
		'textDocument/hover', 'textDocument/documentColor', 'textDocument/foldingRange' {
			selector := parse_text_document_registration(&registration, host)!
			caps := parse_register_capabilities(&method, registration.register_options, host)!
			change := store.register_dynamic_text_document_capability(server_id, &method, registration.id, caps, selector.value, host)!
			refresh_capability(&method, change, server_id, host)
		}
		'textDocument/onTypeFormatting', 'textDocument/completion', 'textDocument/signatureHelp',
		'textDocument/codeLens', 'textDocument/diagnostic', 'textDocument/documentLink',
		'textDocument/semanticTokens' {
			selector := parse_text_document_registration(&registration, host)!
			if options := registration.register_options {
				caps := host.decode_capability(&method, &options)!
				// The diagnostic branch retains a second copy for its background task,
				// corresponding to caps.clone() in the Rust registration call.
				if method == 'textDocument/diagnostic' {
					store.register_dynamic_text_document_capability(server_id, &method, registration.id.clone(), caps.clone(), selector.value, host)!
					index := store.server_index(server_id)!
					mut server := &store.servers[index]
					if server.state == .absent {
						return error('Could not obtain Language Servers state')
					}
					if server.state == .running {
						server.workspace_diagnostics_refresh_tasks.delete(registration.id)
						if caps.workspace_diagnostics {
							if task := host.lsp_workspace_diagnostics_refresh(registration.id.clone(), caps, server.handle.clone()) {
								server.workspace_diagnostics_refresh_tasks[registration.id.clone()] = task
							}
						}
					}
					host.pull_document_diagnostics_for_server(server_id) or {}
				} else {
					change := store.register_dynamic_text_document_capability(server_id, &method, registration.id, caps, selector.value, host)!
					if method == 'textDocument/completion' {
						store.apply_completion_triggers(server_id, host)
					} else {
						refresh_capability(&method, change, server_id, host)
					}
				}
			}
		}
		else {
			message := 'unhandled capability registration: ${method}, ${registration.id}'
			host.warn(&message)
		}
	}
}

pub fn (mut store LspStore) register_server_capabilities(server_id int, params RegistrationParams, host &Host) ! {
	store.server_index(server_id)!
	// Keep valid siblings even when a batch is partially invalid, but report its failures
	// to the server rather than acknowledging the whole batch as successful.
	mut registration_errors := []string{}
	for registration in params.registrations {
		method := registration.method.clone()
		registration_id := registration.id.clone()
		store.register_one(server_id, registration, host) or {
			registration_errors << 'server ${server_id}, method ${method}, registration ${json2.encode(registration_id.clone())}: ${err.msg()}'
		}
	}
	if registration_errors.len > 0 {
		return error('Failed to register server capabilities:\n${registration_errors.join('\n')}')
	}
}

pub fn (mut store LspStore) unregister_server_capabilities(server_id int, params &UnregistrationParams, host &Host) ! {
	store.server_index(server_id)!
	for unregistration in params.unregisterations {
		method := &unregistration.method
		match *method {
			'workspace/didChangeWatchedFiles' {
				if store.local {
					index := store.server_index(server_id)!
					host.on_lsp_unregister_did_change_watched_files(server_id, &unregistration.id)
					mut ids := &store.servers[index].dynamic.did_change_watched_files
					for i, id in *ids {
						if id == unregistration.id {
							ids.delete(i)
							break
						}
					}
					host.notify_server_capabilities_updated(server_id, &store.servers[index].capabilities)
				}
			}
			'workspace/didChangeConfiguration' {
				// Ignore payload since we notify clients of setting changes unconditionally, relying on them pulling the latest settings.
			}
			'workspace/didChangeWorkspaceFolders', 'workspace/symbol', 'workspace/fileOperations',
			'workspace/executeCommand' {
				change := store.unregister_dynamic_capability(server_id, &unregistration, host)!
				if *method == 'workspace/fileOperations' {
					if changed := change.change {
						if changed { store.update_paths_watched_for_rename(server_id, host) }
					}
				}
			}
			'textDocument/didChange', 'textDocument/didSave' {
				store.unregister_dynamic_text_document_sync(server_id, &unregistration, host)!
			}
			'textDocument/rangeFormatting', 'textDocument/onTypeFormatting',
			'textDocument/formatting',
			'textDocument/rename', 'textDocument/codeAction', 'textDocument/prepareCallHierarchy',
			'textDocument/definition', 'textDocument/documentHighlight', 'textDocument/completion',
			'textDocument/hover', 'textDocument/signatureHelp', 'textDocument/semanticTokens',
			'textDocument/inlayHint', 'textDocument/documentSymbol', 'textDocument/codeLens',
			'textDocument/diagnostic', 'textDocument/documentColor', 'textDocument/foldingRange',
			'textDocument/documentLink' {
				change := store.unregister_dynamic_text_document_capability(server_id, &unregistration, host)!
				if value := change.change {
					match *method {
						'textDocument/completion' {
							store.apply_completion_triggers(server_id, host)
						}
						'textDocument/diagnostic' {
							index := store.server_index(server_id)!
							mut server := &store.servers[index]
							if server.state == .absent {
								return error('Could not obtain Language Servers state')
							}
							if server.state == .running {
								server.workspace_diagnostics_refresh_tasks.delete(unregistration.id)
							}
							host.clear_unregistered_diagnostics(server_id, unregistration.id.clone())!
						}
						else { refresh_capability(method, value, server_id, host) }
					}
				}
			}
			else {
				message := 'unhandled capability unregistration: ${method}, ${unregistration.id}'
				host.warn(&message)
			}
		}
	}
}
