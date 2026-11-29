module lspstore

import json2

pub fn (mut store LspStore) open_buffer_for_symbol(symbol &Symbol, mut cx LspContext) !u64 {
	if store.mode == .remote {
		if !store.remote.upstream_client { return error('no upstream client or local store') }
		request_id := cx.begin_request(0, 'proto.OpenBufferForSymbol', json2.encode(serialize_symbol(symbol)))
		id := cx.allocate_id()
		store.pending_requests[id] = RequestOperation{ id: id, kind: 'open_symbol', remote: true, stage: 'remote', children: [RequestChild{ request_id: request_id }] }
		return id
	}
	mut valid := false
	for key, state in store.local.language_server_ids {
		seed := store.local.language_server_seeds[key] or { continue }
		if seed.worktree_id == symbol.source_worktree_id && state.id == symbol.source_language_server_id && seed.name == symbol.language_server_name {
			valid = true
			break
		}
	}
	if !valid { return error('language server for worktree and language not found') }
	path := if symbol.path.kind == .in_project {
		worktree := cx.worktrees[symbol.path.worktree_id] or { return error('no such worktree') }
		worktree.abs_path.trim_right('/') + '/' + symbol.path.path
	} else {
		symbol.path.path.clone()
	}
	uri := file_path_to_lsp_url(path)!
	return store.open_local_buffer_via_lsp(uri, symbol.source_language_server_id, mut cx)
}

pub fn (mut store LspStore) open_local_buffer_via_lsp(uri string, server_id u64, mut cx LspContext) !u64 {
	// URI schemes remain immutable. Decode percent escapes before Yarn's
	// zip-aware resolver chooses a root and an optional relative path.
	path := request_uri_path(uri)!
	request_id := cx.begin_request(0, 'yarn.process_path', json2.encode({
		'path':   path.clone()
		'scheme': uri.all_before(':')
	}))
	id := cx.allocate_id()
	store.pending_requests[id] = RequestOperation{ id: id, kind: 'open_local_buffer', server_id: server_id, path: path.clone(), stage: 'yarn', children: [RequestChild{ request_id: request_id }] }
	return id
}

pub struct YarnPathResult implements IClone {
pub mut:
	zip_root      string
	relative_path string
}

pub fn (mut store LspStore) finish_open_local_buffer(id u64, mut cx LspContext) !Pending[u64] {
	mut op := store.pending_requests[id] or { return error('unknown open buffer operation') }
	if op.stage == 'opened' { return Pending[u64]{ value: op.buffer_id } }
	if op.children.len == 0 { return error('missing open buffer request') }
	request := cx.requests[op.children[0].request_id] or { return Pending[u64]{} }
	if !request.complete { return Pending[u64]{} }
	if request.error != '' { return error(request.error) }
	if op.stage == 'remote' {
		op.buffer_id = request.result.u64()
		if op.buffer_id == 0 { return error('invalid buffer id') }
		if op.buffer_id !in cx.buffers {
			wait_id := cx.begin_request(0, 'buffer_store.wait_for_remote_buffer', op.buffer_id.str())
			op.children = [RequestChild{ request_id: wait_id }]
			op.stage = 'waiting_buffer'
			store.pending_requests[id] = op
			return Pending[u64]{}
		}
	} else if op.stage == 'yarn' {
		mut target := op.path.clone()
		if request.result != '' && request.result != 'null' {
			resolved := json2.decode[YarnPathResult](request.result)!
			if resolved.zip_root != '' {
				target = resolved.zip_root.clone()
				op.query = resolved.relative_path.clone()
			}
		}
		mut found := false
		for worktree_id, worktree in cx.worktrees {
			root := worktree.abs_path.trim_right('/')
			if target == root || target.starts_with(root + '/') {
				op.worktree_id = worktree_id
				if op.query == '' { op.query = target[root.len..].trim_left('/') }
				found = true
				break
			}
		}
		if !found {
			canonical_id := find_worktree_for_lsp_path(op.path.clone(), mut cx)!
			op.dependencies = [canonical_id]
			op.stage = 'find_worktree'
			op.previous_path = target
			store.pending_requests[id] = op
			return Pending[u64]{}
		}
		open_id := cx.begin_request(0, 'buffer_store.open_buffer', json2.encode(ProjectPath{ worktree_id: op.worktree_id, path: op.query.clone() }))
		op.children = [RequestChild{ request_id: open_id }]
		op.stage = 'open'
		store.pending_requests[id] = op
		return Pending[u64]{}
	} else if op.stage == 'find_worktree' {
		found := resume_find_worktree_for_lsp_path(op.dependencies[0], mut cx)!
		resolved := found.value or { return Pending[u64]{} }
		if path := resolved.path {
			op.worktree_id = path.worktree_id
			if op.query == '' { op.query = path.path.clone() }
			open_id := cx.begin_request(0, 'buffer_store.open_buffer', json2.encode(ProjectPath{ worktree_id: op.worktree_id, path: op.query.clone() }))
			op.children = [RequestChild{ request_id: open_id }]
			op.stage = 'open'
		} else {
			create_id := cx.begin_request(0, 'worktree_store.create_worktree', json2.encode({
				'root':    op.previous_path.clone()
				'visible': 'false'
			}))
			op.children = [RequestChild{ request_id: create_id }]
			op.stage = 'create_worktree'
		}
		store.pending_requests[id] = op
		return Pending[u64]{}
	} else if op.stage == 'create_worktree' {
		worktree := json2.decode[Worktree](request.result)!
		op.worktree_id = worktree.id
		cx.worktrees[worktree.id] = worktree.clone()
		if worktree.is_local {
			store.local.register_language_server_for_invisible_worktree(worktree.id, op.server_id, cx)
			if status := store.language_server_statuses[op.server_id] {
				if source := status.worktree { op.sender_id = source }
			}
		}
		if op.query == '' { op.query = op.path[worktree.abs_path.len..].trim_left('/') }
		open_id := cx.begin_request(0, 'buffer_store.open_buffer', json2.encode(ProjectPath{ worktree_id: op.worktree_id, path: op.query.clone() }))
		op.children = [RequestChild{ request_id: open_id }]
		op.stage = 'open'
		store.pending_requests[id] = op
		return Pending[u64]{}
	} else if op.stage == 'open' {
		buffer := json2.decode[Buffer](request.result)!
		op.buffer_id = buffer.id
		cx.buffers[buffer.id] = buffer.clone()
		if op.sender_id != 0 {
			// An invisible worktree inherits the source worktree's standard-path
			// read-only setting. The settings module supplies that decision.
			settings_id := cx.begin_request(0, 'worktree_settings.is_std_path_read_only', json2.encode({
				'worktree_id': op.sender_id.str()
				'path':        cx.worktrees[op.worktree_id].abs_path.clone()
			}))
			op.children = [RequestChild{ request_id: settings_id }]
			op.stage = 'read_only_settings'
			store.pending_requests[id] = op
			return Pending[u64]{}
		}
	} else if op.stage == 'read_only_settings' {
		if request.result == 'true' {
			mut buffer := cx.buffers[op.buffer_id].clone()
			buffer.read_only = true
			cx.buffers[op.buffer_id] = buffer
		}
	}
	if op.buffer_id !in cx.buffers { return Pending[u64]{} }
	op.done = true
	op.stage = 'opened'
	buffer_id := op.buffer_id
	store.pending_requests[id] = op
	return Pending[u64]{ value: buffer_id }
}
