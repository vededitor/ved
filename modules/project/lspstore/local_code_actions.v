module lspstore

import json2

pub fn (mut store LspStore) get_server_code_actions_from_action_kinds(language_server_id u64, code_action_kinds []string, buffer_id u64, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	file := buffer.file_snapshot() or { return error('buffer has no file') }
	uri := file_path_to_lsp_url(file.abs_path)!
	payload := json2.encode({
		'textDocument': json2.Any({
			'uri': json2.Any(uri)
		})
		'range':        json2.decode[json2.Any](json2.encode(LspRange{ end: buffer.point_for_offset(buffer.text.len) }))!
		'context':      json2.Any({
			'only':        json2.decode[json2.Any](json2.encode(code_action_kinds))!
			'diagnostics': json2.Any([]json2.Any{})
		})
	})
	return store.request_lsp(buffer_id, language_server_id, 'textDocument/codeAction', payload, mut cx)
}

pub fn finish_get_server_code_actions(request_id u64, buffer_id u64, server_id u64, cx &LspContext) !Pending[[]CodeAction] {
	if request_id == 0 { return Pending[[]CodeAction]{ value: []CodeAction{} } }
	encoded := cx.request_result(request_id)!.value or { return Pending[[]CodeAction]{} }
	if encoded == 'null' { return Pending[[]CodeAction]{ value: []CodeAction{} } }
	items := json2.decode[[]json2.Any](encoded)!
	buffer := cx.buffers[buffer_id] or { return error('buffer ${buffer_id} not found') }
	mut actions := []CodeAction{}
	for item in items {
		actions << CodeAction{ server_id: server_id, range: LspRange{ end: buffer.point_for_offset(buffer.text.len) }, lsp_action: decode_lsp_action(item.json_str())! }
	}
	return Pending[[]CodeAction]{ value: actions }
}

pub fn (mut local LocalLspStore) execute_code_actions_on_server(server_id u64, buffer_id u64, actions []CodeAction, push_to_history bool, project_transaction ProjectTransaction, mut cx LspContext) !u64 {
	server := local.language_server_for_id(server_id) or { return error('language server not found') }
	buffer := cx.buffers[buffer_id] or { return error('buffer not found') }
	state := local.language_servers[server_id] or { return error('language server is not running') }
	mut can_resolve := false
	for capabilities in text_document_capabilities_for_buffer(local, 'textDocument/codeAction', &buffer, &state.adapter, &server, &cx) {
		if options := capabilities.server_capabilities.code_action_options {
			can_resolve = can_resolve || options.resolve_provider
		}
	}
	id := cx.allocate_id()
	local.code_action_operations[id] = ServerCodeActionOperation{ id: id, server_id: server_id, buffer_id: buffer_id, actions: actions, push_to_history: push_to_history, can_resolve: can_resolve, transaction: project_transaction }
	return id
}

pub fn (mut store LspStore) resume_execute_code_actions_on_server(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut operation := store.local.code_action_operations[id] or { return error('code action operation ${id} not found') }
	if operation.stage == .failed { return error(operation.error) }
	for operation.index < operation.actions.len {
		mut action := operation.actions[operation.index].clone()
		match operation.stage {
			.resolve {
				if operation.request_id == 0 {
					operation.request_id = store.local.try_resolve_code_action(operation.server_id, action.clone(), operation.can_resolve, mut cx)!
				}
				if operation.request_id != 0 {
					resolved := store.local.resume_try_resolve_code_action(operation.request_id, action.clone(), &cx)!
					if value := resolved.value {
						action = value
					} else {
						store.local.code_action_operations[id] = operation
						return Pending[ProjectTransaction]{}
					}
				}
				operation.request_id = 0
				operation.actions[operation.index] = action.clone()
				if edit := action.lsp_action.edit {
					if edit.changes == none && edit.document_changes == none {
						// An action carrying an explicitly empty workspace edit skips its command too.
						operation.index++
						continue
					}
					operation.workspace_edit_id = store.local.deserialize_workspace_edit(edit, operation.push_to_history, operation.server_id, mut cx)!
					operation.stage = .edit
				} else {
					operation.stage = .command
				}
			}
			.edit {
				result := store.resume_workspace_edit(operation.workspace_edit_id, mut cx)!
				if transaction := result.value {
					for buffer_id, edit in transaction.transactions {
						operation.transaction.transactions[buffer_id] = edit.clone()
					}
					operation.stage = .command
				} else {
					store.local.code_action_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
			}
			.command {
				command := action.lsp_action.command or {
					operation.index++
					operation.stage = .resolve
					continue
				}
				server := store.local.language_server_for_id(operation.server_id) or { return error('language server disappeared') }
				if command.command !in server.capabilities.execute_command_provider {
					cx.log('Cannot execute a command ${command.command} not listed in the language server capabilities')
					operation.index++
					operation.stage = .resolve
					continue
				}
				if operation.request_id == 0 {
					store.local.last_workspace_edits_by_language_server.delete(operation.server_id)
					operation.request_id = cx.begin_request(operation.server_id, 'workspace/executeCommand', encode_lsp_command(command))
				}
				cx.request_result(operation.request_id)!.value or {
					store.local.code_action_operations[id] = operation
					return Pending[ProjectTransaction]{}
				}
				if transaction := store.local.last_workspace_edits_by_language_server[operation.server_id] {
					for buffer_id, edit in transaction.transactions {
						operation.transaction.transactions[buffer_id] = edit.clone()
					}
				}
				store.local.last_workspace_edits_by_language_server.delete(operation.server_id)
				operation.request_id = 0
				operation.index++
				operation.stage = .resolve
			}
			.complete { return Pending[ProjectTransaction]{ value: operation.transaction } }
			.failed { return error(operation.error) }
		}
	}
	operation.stage = .complete
	transaction := operation.transaction.clone()
	store.local.code_action_operations[id] = operation
	return Pending[ProjectTransaction]{ value: transaction }
}
