module lspstore

import json2

// RPC handlers return source-owned operation ids. This continuation performs the
// response conversions that Rust awaited before returning each typed envelope.
pub fn (mut store LspStore) finish_rpc_request(id u64, mut cx LspContext) !Pending[string] {
	op := store.pending_requests[id] or { return error('unknown RPC operation') }
	if op.rpc_complete { return Pending[string]{ value: op.rpc_result.clone() } }
	if op.rpc_response_request != 0 {
		ready := cx.request_result(op.rpc_response_request)!
		value := ready.value or { return Pending[string]{} }
		mut completed := store.pending_requests[id].clone()
		completed.rpc_complete = true
		completed.rpc_result = value.clone()
		store.pending_requests[id] = completed
		return Pending[string]{ value: value }
	}
	mut output := ''
	match op.kind {
		'rpc_command' {
			ready := store.poll_request_operation(id, mut cx)!
			result := ready.value or { return Pending[string]{} }
			buffer := cx.buffers[op.buffer_id] or { return error('buffer disappeared') }
			response := if result.children.len == 0 {
				'null'
			} else {
				result.children[0].result.clone()
			}
			request_id := cx.begin_request(0, 'lsp_command.response_to_proto', json2.encode(RpcEnvelope{ buffer_id: op.buffer_id, sender_id: op.sender_id, method: op.method.clone(), version: buffer.version, version_vector: buffer.version_vector.clone(), payload: response }))
			store.set_rpc_response_request(id, request_id)
			return Pending[string]{}
		}
		'apply_code_action', 'format', 'code_action_kind' {
			ready := match op.kind {
				'apply_code_action' { store.finish_apply_code_action(id, mut cx)! }
				'format' { store.finish_format(id, mut cx)! }
				else { store.finish_apply_code_action_kind(id, mut cx)! }
			}
			transaction := ready.value or { return Pending[string]{} }
			request_id := cx.begin_request(0, 'buffer_store.serialize_project_transaction_for_peer', json2.encode({
				'sender_id':   op.sender_id.str()
				'transaction': json2.encode(transaction)
			}))
			store.set_rpc_response_request(id, request_id)
			return Pending[string]{}
		}
		'resolve_code_action' {
			ready := store.finish_resolve_code_action(id, mut cx)!
			action := ready.value or { return Pending[string]{} }
			output = json2.encode(serialize_code_action(&action))
		}
		'rpc_completion_documentation' {
			ready := store.finish_resolve_completion_documentation(id, mut cx)!
			response := ready.value or { return Pending[string]{} }
			output = json2.encode(response)
		}
		'on_type_formatting', 'completion_additional_edits' {
			ready := if op.kind == 'on_type_formatting' {
				store.finish_on_type_formatting(id, mut cx)!
			} else {
				store.finish_additional_edits_for_completion(id, mut cx)!
			}
			response := ready.value or { return Pending[string]{} }
			output = json2.encode(response)
		}
		'symbols' {
			ready := store.finish_symbols(id, mut cx)!
			symbols := ready.value or { return Pending[string]{} }
			mut serialized := []SerializedSymbol{}
			for symbol in symbols { serialized << serialize_symbol(&symbol) }
			output = json2.encode(serialized)
		}
		'open_symbol', 'open_local_buffer' {
			ready := store.finish_open_buffer_for_symbol(id, mut cx)!
			buffer_id := ready.value or { return Pending[string]{} }
			output = json2.encode({
				'buffer_id': buffer_id.str()
			})
		}
		'execute_lsp_command' {
			ready := store.finish_execute_lsp_command(id, mut cx)!
			result := ready.value or { return Pending[string]{} }
			output = json2.encode({
				'result': result
			})
		}
		'rename_entry' { return store.finish_rename_project_entry(id, mut cx) }
		else { return error('operation ${op.kind} has no RPC response conversion') }
	}
	mut completed := store.pending_requests[id].clone()
	completed.rpc_complete = true
	completed.rpc_result = output.clone()
	store.pending_requests[id] = completed
	return Pending[string]{ value: output }
}

fn (mut store LspStore) set_rpc_response_request(id u64, request_id u64) {
	mut op := store.pending_requests[id].clone()
	op.rpc_response_request = request_id
	store.pending_requests[id] = op
}

// Deserializing a peer transaction waits for its causal edits and may register
// buffers. A received transport payload alone does not complete that operation.
fn (mut store LspStore) import_project_transaction(id u64, transaction ProjectTransaction, push_to_history bool, mut cx LspContext) !Pending[ProjectTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown transaction operation') }
	if op.transaction_import_request == 0 {
		op.transaction_import_request = cx.begin_request(0, 'buffer_store.deserialize_project_transaction', json2.encode({
			'transaction':     json2.encode(transaction)
			'push_to_history': push_to_history.str()
		}))
		store.pending_requests[id] = op
		return Pending[ProjectTransaction]{}
	}
	ready := cx.request_result(op.transaction_import_request)!
	payload := ready.value or { return Pending[ProjectTransaction]{} }
	return Pending[ProjectTransaction]{ value: json2.decode[ProjectTransaction](payload)! }
}
