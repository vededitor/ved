module lspstore

import json2

pub fn (store &LspStore) can_resolve_lsp_action_for_buffer(buffer_id u64, action &CodeAction, cx &LspContext) bool {
	method := match action.lsp_action.kind {
		.action { 'textDocument/codeAction' }
		.code_lens { 'textDocument/codeLens' }
		.command { return false }
	}
	if !store.text_document_capability_matches_for_server(buffer_id, action.server_id, method, cx) {
		return false
	}
	for capabilities in store.request_capability_variants(buffer_id, action.server_id, method, cx) {
		if action.lsp_action.kind == .code_lens {
			if capabilities.code_lens_resolve_provider { return true }
		} else if options := capabilities.code_action_options {
			if options.resolve_provider { return true }
		}
	}
	return false
}

pub fn (mut store LspStore) resolve_code_action(buffer_id u64, action CodeAction, mut cx LspContext) !u64 {
	if buffer_id !in cx.buffers { return error('buffer is not open') }
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'resolve_code_action', buffer_id: buffer_id, action: action.clone() }
	can_resolve := store.can_resolve_lsp_action_for_buffer(buffer_id, &action, cx)
	if action.resolved || !can_resolve {
		op.action.resolved = true
		op.done = true
	} else if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client and not local') }
		op.remote = true
		request_id := cx.begin_request(0, 'proto.ResolveCodeAction', json2.encode(CodeActionRequest{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, action: serialize_code_action(&action) }))
		op.children << RequestChild{ server_id: action.server_id, request_id: request_id }
	} else if action.server_id in cx.servers {
		request_id := store.local.try_resolve_code_action(action.server_id, action.clone(), true, mut cx)!
		if request_id == 0 {
			op.action.resolved = true
			op.done = true
		} else {
			op.children << RequestChild{ server_id: action.server_id, request_id: request_id }
		}
	} else {
		op.done = true
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_resolve_code_action(id u64, mut cx LspContext) !Pending[CodeAction] {
	mut op := store.poll_request_operation(id, mut cx)!.value or { return Pending[CodeAction]{} }
	if op.stage == 'resolved' || op.children.len == 0 {
		return Pending[CodeAction]{ value: op.action }
	}
	if op.remote {
		value := json2.decode[SerializedCodeAction](op.children[0].result)!
		op.action = deserialize_code_action(value)!
	} else {
		op.action = store.local.resume_try_resolve_code_action(op.children[0].request_id, op.action.clone(), cx)!.value or { return Pending[CodeAction]{} }
	}
	op.stage = 'resolved'
	action := op.action.clone()
	store.pending_requests[id] = op
	return Pending[CodeAction]{ value: action }
}

pub fn (mut store LspStore) apply_code_action(buffer_id u64, action CodeAction, push_to_history bool, mut cx LspContext) !u64 {
	if buffer_id !in cx.buffers { return error('buffer is not open') }
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'apply_code_action', buffer_id: buffer_id, action: action.clone(), push_to_history: push_to_history }
	if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client and not local') }
		op.remote = true
		request_id := cx.begin_request(0, 'proto.ApplyCodeAction', json2.encode(CodeActionRequest{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, action: serialize_code_action(&action) }))
		op.children << RequestChild{ request_id: request_id }
		op.stage = 'remote'
	} else if action.server_id !in cx.servers {
		op.done = true
		op.stage = 'applied'
	} else {
		resolve_id := store.resolve_code_action(buffer_id, action.clone(), mut cx)!
		op.dependencies = [resolve_id]
		op.stage = 'resolve'
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub fn (mut store LspStore) finish_apply_code_action(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown code action operation') }
	if op.stage == 'applied' { return Pending[ProjectTransaction]{ value: op.transaction } }
	if op.stage == 'remote' {
		result := store.poll_request_operation(id, mut cx)!.value or { return Pending[ProjectTransaction]{} }
		if result.children.len == 0 { return error('missing transaction') }
		transaction := json2.decode[ProjectTransaction](result.children[0].result)!
		imported := store.import_project_transaction(id, transaction, op.push_to_history, mut cx)!
		op.transaction = imported.value or { return Pending[ProjectTransaction]{} }
		op.stage = 'applied'
	} else if op.stage == 'resolve' {
		op.action = store.finish_resolve_code_action(op.dependencies[0], mut cx)!.value or { return Pending[ProjectTransaction]{} }
		if edit := op.action.lsp_action.edit {
			if edit.changes != none || edit.document_changes != none {
				edit_id := store.local.deserialize_workspace_edit(edit, op.push_to_history, op.action.server_id, mut cx)!
				op.dependencies = [edit_id]
				op.stage = 'workspace_edit'
				store.pending_requests[id] = op
				return Pending[ProjectTransaction]{}
			}
		}
		command := op.action.lsp_action.command or {
			op.done = true
			op.stage = 'applied'
			store.pending_requests[id] = op.clone()
			return Pending[ProjectTransaction]{ value: op.transaction }
		}
		server := cx.servers[op.action.server_id] or { return error('language server disappeared') }
		if command.command !in server.capabilities.execute_command_provider {
			cx.emit('lsp.command_skipped', server.id, {
				'command': command.command.clone()
				'reason':  'not listed in language server capabilities'
			})
			op.done = true
			op.stage = 'applied'
			store.pending_requests[id] = op.clone()
			return Pending[ProjectTransaction]{ value: op.transaction }
		}
		store.local.last_workspace_edits_by_language_server.delete(server.id)
		request_id := cx.begin_request(server.id, 'workspace/executeCommand', encode_lsp_command(command))
		op.children = [RequestChild{ server_id: server.id, request_id: request_id }]
		op.done = false
		op.stage = 'execute'
		store.pending_requests[id] = op
		return Pending[ProjectTransaction]{}
	} else if op.stage == 'workspace_edit' {
		op.transaction = store.resume_workspace_edit(op.dependencies[0], mut cx)!.value or { return Pending[ProjectTransaction]{} }
		op.stage = 'applied'
	} else if op.stage == 'execute' {
		store.poll_request_operation(id, mut cx)!.value or { return Pending[ProjectTransaction]{} }
		op.transaction = store.local.last_workspace_edits_by_language_server[op.action.server_id] or { ProjectTransaction{} }
		store.local.last_workspace_edits_by_language_server.delete(op.action.server_id)
		op.stage = 'applied'
	}
	op.done = true
	result := op.transaction.clone()
	store.pending_requests[id] = op
	return Pending[ProjectTransaction]{ value: result }
}

pub struct CodeActionRequest implements IClone {
pub mut:
	project_id u64
	buffer_id  u64
	action     SerializedCodeAction
}

fn encode_lsp_command(command LspCommand) string {
	mut encoded_arguments := []json2.Any{}
	for argument in command.arguments {
		encoded_arguments << json2.decode[json2.Any](argument.clone()) or { json2.Any(argument.clone()) }
	}
	return json2.encode({
		'command':   json2.Any(command.command.clone())
		'arguments': json2.Any(encoded_arguments)
	})
}

pub fn (mut store LspStore) execute_lsp_command(server_id u64, command string, arguments []string, mut cx LspContext) !u64 {
	for argument in arguments {
		json2.decode[json2.Any](argument.clone()) or { return error('deserializing executeCommand arguments: ${err}') }
	}
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'execute_lsp_command', server_id: server_id }
	request_id := if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client and not local') }
		op.remote = true
		cx.begin_request(0, 'proto.ExecuteLspCommand', json2.encode(ExecuteCommandRequest{ project_id: store.remote.upstream_project_id, language_server_id: server_id, command: command.clone(), arguments: arguments.clone() }))
	} else {
		server := cx.servers[server_id] or { return error('language server ${server_id} not found') }
		if command !in server.capabilities.execute_command_provider {
			return error('command ${command} is not advertised by the language server')
		}
		cx.begin_request(server_id, 'workspace/executeCommand', encode_lsp_command(LspCommand{ command: command.clone(), arguments: arguments.clone() }))
	}
	op.children = [RequestChild{ server_id: server_id, request_id: request_id }]
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub struct ExecuteCommandRequest implements IClone {
pub mut:
	project_id         u64
	language_server_id u64
	command            string
	arguments          []string
}

pub fn (mut store LspStore) finish_execute_lsp_command(id u64, mut cx LspContext) !Pending[string] {
	op := store.poll_request_operation(id, mut cx)!.value or { return Pending[string]{} }
	if op.children.len == 0 { return Pending[string]{ value: 'null' } }
	result := op.children[0].result.clone()
	json2.decode[json2.Any](result.clone()) or { return error('deserializing executeCommand result: ${err}') }
	return Pending[string]{ value: result }
}

pub fn (mut store LspStore) linked_edits(buffer_id u64, position PointUtf16, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	if !buffer.linked_edits || buffer.language_name == '' {
		return store.ready_request('linked_edits', buffer_id, mut cx)
	}
	mut servers := []u64{}
	for id in store.language_server_ids_for_request(buffer_id, 'textDocument/linkedEditingRange', cx) {
		if store.request_scope_allows_server(buffer_id, position, id, cx) {
			servers << id
			break
		}
	}
	if servers.len == 0 && store.mode == .local {
		return store.ready_request('linked_edits', buffer_id, mut cx)
	}
	return store.start_request_operation(buffer_id, position, 'textDocument/linkedEditingRange', position_request_payload(buffer_id, position, cx), if servers.len > 0 {
		?[]u64(servers)
	} else {
		none
	}, 'linked_edits', mut cx)
}
