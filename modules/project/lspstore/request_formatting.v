module lspstore

import json2

pub fn (store &LspStore) last_formatting_failure() ?string { return store.last_formatting_failure }

pub fn (mut store LspStore) reset_last_formatting_failure() { store.last_formatting_failure = none }

pub fn (mut store LspStore) environment_for_buffer(buffer_id u64, mut cx LspContext) u64 {
	if store.mode != .local { return store.ready_request('environment_none', buffer_id, mut cx) }
	request_id := cx.begin_request(0, 'environment.buffer_environment', json2.encode({
		'buffer_id':      buffer_id.str()
		'worktree_store': store.worktree_store_id.str()
	}))
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: 'environment', buffer_id: buffer_id, children: [RequestChild{ request_id: request_id }] }
	return id
}

pub fn (mut store LspStore) format(buffer_ids []u64, ranges map[u64][]LspRange, push_to_history bool, trigger FormatTrigger, mut cx LspContext) !u64 {
	mut op := RequestOperation{
		id:              cx.allocate_id()
		kind:            'format'
		buffer_ids:      buffer_ids.clone()
		format_ranges:   ranges.clone()
		push_to_history: push_to_history
		trigger:         if trigger == .manual {
			'manual'
		} else {
			'save'
		}
	}
	for buffer_id in buffer_ids {
		if buffer := cx.buffers[buffer_id] { op.format_versions[buffer_id] = buffer.version }
	}
	if store.mode == .local {
		if ranges.len > 0 {
			for buffer_id in buffer_ids {
				if buffer_id !in ranges { return error('No format ranges provided for buffer') }
			}
		}
		for buffer_id in buffer_ids {
			op.dependencies << store.environment_for_buffer(buffer_id, mut cx)
		}
		op.stage = 'environments'
	} else if store.remote.upstream_client {
		op.remote = true
		request_id := cx.begin_request(0, 'proto.FormatBuffers', json2.encode(FormatRequest{ buffer_ids: buffer_ids.clone(), ranges: ranges.clone(), trigger: int(trigger) }))
		op.children << RequestChild{ request_id: request_id }
		op.stage = 'remote'
	} else {
		op.done = true
		op.stage = 'applied'
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub struct FormatRequest implements IClone {
pub mut:
	buffer_ids []u64
	ranges     map[u64][]LspRange
	trigger    int
}

pub fn (mut store LspStore) finish_format(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown formatting operation') }
	if op.stage == 'applied' { return Pending[ProjectTransaction]{ value: op.transaction } }
	if op.stage == 'environments' {
		for dependency in op.dependencies {
			environment := store.poll_request_operation(dependency, mut cx)!.value or { return Pending[ProjectTransaction]{} }
			if environment.children.len > 0 && environment.children[0].result != 'null' {
				cx.buffer_environments[environment.buffer_id] = json2.decode[map[string]string](environment.children[0].result)!
			} else {
				cx.buffer_environments.delete(environment.buffer_id)
			}
		}
		for buffer_id, ranges in op.format_ranges.clone() {
			buffer := cx.buffers[buffer_id] or { return error('buffer disappeared while loading environment') }
			captured_version := op.format_versions[buffer_id]
			mut rebased := []LspRange{}
			for range in ranges {
				rebased << LspRange{
					start: map_snapshot_anchor(range.start, true, buffer.edits.clone(), captured_version, buffer.version)
					end:   map_snapshot_anchor(range.end, false, buffer.edits.clone(), captured_version, buffer.version)
				}
			}
			op.format_ranges[buffer_id] = rebased
			op.format_versions[buffer_id] = buffer.version
		}
		child := store.local.format_locally(op.buffer_ids.clone(), op.format_ranges.clone(), if op.trigger == 'manual' {
			.manual
		} else {
			.save
		}, op.push_to_history, mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		op.dependencies = [child]
		op.stage = 'local'
		store.pending_requests[id] = op
		return Pending[ProjectTransaction]{}
	}
	if op.stage == 'local' {
		ready := store.resume_format_locally(op.dependencies[0], mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		op.transaction = ready.value or { return Pending[ProjectTransaction]{} }
	} else {
		ready := store.poll_request_operation(id, mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		result := ready.value or { return Pending[ProjectTransaction]{} }
		if result.children.len == 0 || result.children[0].result == 'null' {
			store.last_formatting_failure = 'missing transaction'
			return error('missing transaction')
		}
		op.transaction = json2.decode[ProjectTransaction](result.children[0].result) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		imported := store.import_project_transaction(id, op.transaction.clone(), op.push_to_history, mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		op.transaction = imported.value or { return Pending[ProjectTransaction]{} }
	}
	store.last_formatting_failure = none
	op.done = true
	op.stage = 'applied'
	transaction := op.transaction.clone()
	store.pending_requests[id] = op
	return Pending[ProjectTransaction]{ value: transaction }
}

pub fn (mut store LspStore) apply_code_action_kind(buffer_ids []u64, kind string, push_to_history bool, mut cx LspContext) !u64 {
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'code_action_kind', buffer_ids: buffer_ids.clone(), query: kind.clone(), push_to_history: push_to_history }
	if store.mode == .local {
		child := store.local.execute_code_action_kind_locally(buffer_ids, kind, push_to_history, mut cx)!
		op.dependencies = [child]
		op.stage = 'local'
	} else if store.remote.upstream_client {
		op.remote = true
		request_id := cx.begin_request(0, 'proto.ApplyCodeActionKind', json2.encode(CodeActionKindRequest{ buffer_ids: buffer_ids.clone(), kind: kind.clone() }))
		op.children << RequestChild{ request_id: request_id }
		op.stage = 'remote'
	} else {
		op.done = true
		op.stage = 'applied'
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

pub struct CodeActionKindRequest implements IClone {
pub mut:
	buffer_ids []u64
	kind       string
}

pub fn (mut store LspStore) finish_apply_code_action_kind(id u64, mut cx LspContext) !Pending[ProjectTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown code action kind operation') }
	if op.stage == 'applied' { return Pending[ProjectTransaction]{ value: op.transaction } }
	if op.stage == 'local' {
		ready := store.resume_execute_code_action_kind_locally(op.dependencies[0], mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		op.transaction = ready.value or { return Pending[ProjectTransaction]{} }
	} else {
		ready := store.poll_request_operation(id, mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		result := ready.value or { return Pending[ProjectTransaction]{} }
		if result.children.len == 0 { return error('missing transaction') }
		op.transaction = json2.decode[ProjectTransaction](result.children[0].result) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		imported := store.import_project_transaction(id, op.transaction.clone(), op.push_to_history, mut cx) or {
			store.last_formatting_failure = err.msg()
			return err
		}
		op.transaction = imported.value or { return Pending[ProjectTransaction]{} }
	}
	store.last_formatting_failure = none
	op.done = true
	op.stage = 'applied'
	transaction := op.transaction.clone()
	store.pending_requests[id] = op
	return Pending[ProjectTransaction]{ value: transaction }
}

pub fn (mut store LspStore) apply_on_type_formatting(buffer_id u64, position PointUtf16, trigger string, mut cx LspContext) !u64 {
	if store.mode == .remote {
		if !store.remote.upstream_client {
			return error('No upstream client or local language server')
		}
		if !store.supports_on_type_trigger(buffer_id, trigger, cx) {
			return store.ready_request('on_type_formatting', buffer_id, mut cx)
		}
		buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
		request_id := cx.begin_request(0, 'proto.OnTypeFormatting', json2.encode(RpcEnvelope{ project_id: store.remote.upstream_project_id, buffer_id: buffer_id, position: position, version: buffer.version, version_vector: buffer.version_vector.clone(), payload: trigger.clone() }))
		id := cx.allocate_id()
		store.pending_requests[id] = RequestOperation{ id: id, kind: 'on_type_formatting', buffer_id: buffer_id, remote: true, children: [RequestChild{ request_id: request_id }] }
		return id
	}
	store.local.buffers_being_formatted[buffer_id] = true
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	wait_id := cx.begin_request(0, 'buffer.wait_for_anchor_edits', json2.encode(RpcEnvelope{ buffer_id: buffer_id, position: position, version: buffer.version, version_vector: buffer.version_vector.clone() }))
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: 'on_type_formatting', buffer_id: buffer_id, position: position, trigger: trigger.clone(), stage: 'waiting_anchor', children: [RequestChild{ request_id: wait_id }] }
	return id
}

pub fn (mut store LspStore) on_type_format(buffer_id u64, position PointUtf16, trigger string, push_to_history bool, mut cx LspContext) !Pending[u64] {
	if !store.supports_on_type_trigger(buffer_id, trigger, cx) { return Pending[u64]{} }
	return Pending[u64]{ value: store.on_type_format_impl(buffer_id, position, trigger, push_to_history, mut cx)! }
}

fn (store &LspStore) supports_on_type_trigger(buffer_id u64, trigger string, cx &LspContext) bool {
	for server_id in store.language_server_ids_for_request(buffer_id, 'textDocument/onTypeFormatting', cx) {
		for capabilities in store.request_capability_variants(buffer_id, server_id, 'textDocument/onTypeFormatting', cx) {
			if trigger in capabilities.on_type_trigger_characters { return true }
		}
	}
	return false
}

pub fn (mut store LspStore) on_type_format_impl(buffer_id u64, position PointUtf16, trigger string, push_to_history bool, mut cx LspContext) !u64 {
	buffer := cx.buffers[buffer_id] or { return error('buffer is not open') }
	mut op := RequestOperation{ id: cx.allocate_id(), kind: 'on_type_formatting', buffer_id: buffer_id, position: position, trigger: trigger.clone(), push_to_history: push_to_history, buffer_version: buffer.version }
	if buffer.autoindent_pending {
		op.stage = 'autoindent'
		op.children << RequestChild{ request_id: buffer.autoindent_request }
	} else {
		request := store.begin_on_type_request(&op, mut cx)!
		op.children << RequestChild{ request_id: request }
		op.stage = 'formatting'
	}
	id := op.id
	store.pending_requests[id] = op
	return id
}

fn (mut store LspStore) begin_on_type_request(op &RequestOperation, mut cx LspContext) !u64 {
	buffer := cx.buffers[op.buffer_id] or { return error('buffer is not open') }
	mut payload := json2.decode[json2.Any](position_request_payload(op.buffer_id, op.position, cx))!.as_map()
	payload['ch'] = op.trigger.clone()
	payload['options'] = json2.Any({
		'tabSize':      json2.Any(buffer.tab_size)
		'insertSpaces': json2.Any(buffer.insert_spaces)
	})
	return store.request_lsp(op.buffer_id, 0, 'textDocument/onTypeFormatting', json2.encode(payload.clone()), mut cx)
}

pub fn (mut store LspStore) finish_on_type_formatting(id u64, mut cx LspContext) !Pending[OptionalTransaction] {
	mut op := store.pending_requests[id] or { return error('unknown on type formatting operation') }
	if op.stage == 'applied' {
		return Pending[OptionalTransaction]{ value: optional_transaction_from_operation(&op) }
	}
	if op.stage == 'delegated_on_type' {
		ready := store.finish_on_type_formatting(op.dependencies[0], mut cx)!
		result := ready.value or { return Pending[OptionalTransaction]{} }
		if transaction := result.transaction {
			op.transaction.transactions[op.buffer_id] = transaction.clone()
		}
		op.done = true
		op.stage = 'applied'
		store.pending_requests[id] = op
		return Pending[OptionalTransaction]{ value: result }
	}
	if op.children.len == 0 {
		store.local.buffers_being_formatted.delete(op.buffer_id)
		op.stage = 'applied'
		op.done = true
		store.pending_requests[id] = op
		return Pending[OptionalTransaction]{ value: OptionalTransaction{} }
	}
	request := cx.requests[op.children[0].request_id] or { return Pending[OptionalTransaction]{} }
	if !request.complete && !request.cancelled { return Pending[OptionalTransaction]{} }
	if request.error != '' || request.cancelled {
		store.local.buffers_being_formatted.delete(op.buffer_id)
		return error(request.error)
	}
	if op.stage == 'waiting_anchor' {
		if position := json2.decode[PointUtf16](request.result) { op.position = position }
		if !store.supports_on_type_trigger(op.buffer_id, op.trigger.clone(), cx) {
			store.local.buffers_being_formatted.delete(op.buffer_id)
			op.done = true
			op.stage = 'applied'
			store.pending_requests[id] = op
			return Pending[OptionalTransaction]{ value: OptionalTransaction{} }
		}
		op.dependencies = [store.on_type_format_impl(op.buffer_id, op.position, op.trigger.clone(), false, mut cx)!]
		op.stage = 'delegated_on_type'
		store.pending_requests[id] = op
		return Pending[OptionalTransaction]{}
	}
	if op.stage == 'autoindent' {
		// The external anchor mapper supplies the transformed position after applying
		// autoindent, choosing the edited range end for an edit beginning at it.
		if position := json2.decode[PointUtf16](request.result) { op.position = position }
		request_id := store.begin_on_type_request(&op, mut cx)!
		op.children = [RequestChild{ request_id: request_id }]
		op.stage = 'formatting'
		store.pending_requests[id] = op
		return Pending[OptionalTransaction]{}
	}
	if request.result != 'null' && request.result != '' && request.result != '[]' {
		transaction := if op.remote {
			json2.decode[Transaction](request.result)!
		} else {
			apply_text_edits(op.buffer_id, json2.decode[[]TextEdit](request.result)!, mut cx)!
		}
		op.transaction.transactions[op.buffer_id] = transaction.clone()
		mut buffer := cx.buffers[op.buffer_id].clone()
		if !op.push_to_history {
			buffer.undo_transactions = buffer.undo_transactions.filter(it.id != transaction.id)
		} else if op.remote && !buffer.undo_transactions.any(it.id == transaction.id) {
			buffer.undo_transactions << transaction.clone()
		}
		cx.buffers[op.buffer_id] = buffer
	}
	op.done = true
	op.stage = 'applied'
	store.local.buffers_being_formatted.delete(op.buffer_id)
	result := optional_transaction_from_operation(&op)
	store.pending_requests[id] = op
	return Pending[OptionalTransaction]{ value: result }
}
