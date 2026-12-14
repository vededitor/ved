// SPDX-License-Identifier: GPL-3.0-or-later
module gitstore

import json2

struct GitInitInput {
	abs_path             string
	fallback_branch_name string
}

struct GitCloneInput {
	abs_path    string
	remote_repo string
}

struct GitConfigInput {
	abs_path string
	args     []string
}

struct GitCloneReply {
	success bool
}

struct BlameInput implements IClone {
	path        string
	content     string
	line_ending string
	buffer_id   u64
	version     map[u64]u64
}

struct PermalinkInput implements IClone {
pub mut:
	repo_path       string
	target          PermalinkTarget
	remote          string
	sha             string
	provider_id     u64
	provider_remote string
}

pub fn (mut store GitStore) git_init(path string, fallback_branch_name string, mut cx GitContext) !Pending[CoreResult] {
	id := cx.request(HostRequest{
		kind:       if store.is_local() {
			'fs.git_init'
		} else {
			'rpc.git_init'
		}
		fs_id:      store.state.fs_id
		project_id: store.state.upstream_project_id
		peer_id:    store.state.upstream_client
		client_id:  store.state.upstream_client
		payload:    json2.encode(GitInitInput{ abs_path: path, fallback_branch_name: fallback_branch_name })
	})
	store.core_operations[id] = CoreOperation{ id: id, kind: 'git_init', request_id: id }
	return Pending[CoreResult]{ request_id: id }
}

pub fn (mut store GitStore) git_clone(repo string, path string, mut cx GitContext) !Pending[CoreResult] {
	if !store.is_local() && store.state.upstream_is_collab {
		return error("Git Clone isn't supported for project guests")
	}
	id := cx.request(HostRequest{
		kind:       if store.is_local() {
			'fs.git_clone'
		} else {
			'rpc.git_clone'
		}
		fs_id:      store.state.fs_id
		project_id: store.state.upstream_project_id
		peer_id:    store.state.upstream_client
		client_id:  store.state.upstream_client
		payload:    json2.encode(GitCloneInput{ abs_path: path, remote_repo: repo })
	})
	store.core_operations[id] = CoreOperation{
		id:         id
		kind:       if store.is_local() {
			'git_clone'
		} else {
			'remote_git_clone'
		}
		request_id: id
	}
	return Pending[CoreResult]{ request_id: id }
}

pub fn (mut store GitStore) git_config(path string, args []string, mut cx GitContext) !Pending[CoreResult] {
	if !store.is_local() {
		if store.state.upstream_is_collab {
			return error("Git Config isn't support for project guests")
		}
		return error("Git Config isn't yet supported for remote projects")
	}
	id := cx.request(HostRequest{ kind: 'fs.git_config', fs_id: store.state.fs_id, payload: json2.encode(GitConfigInput{ abs_path: path, args: args.clone() }) })
	store.core_operations[id] = CoreOperation{ id: id, kind: 'git_config', request_id: id }
	return Pending[CoreResult]{ request_id: id }
}

pub fn (mut store GitStore) blame_buffer(buffer_id u64, version ?map[u64]u64, mut cx GitContext) !Pending[CoreResult] {
	buffer := cx.buffer(buffer_id) or { return error('missing buffer') }
	mapping := store.repository_and_path_for_buffer_id(buffer_id, cx) or { return error('failed to find a git repository for buffer') }
	repository := store.repository(mapping.repository_id) or { return error('failed to find a git repository for buffer') }
	id := cx.allocate_id()
	mut operation := CoreOperation{
		id:            id
		kind:          'blame'
		phase:         'state'
		repository_id: mapping.repository_id
		path:          mapping.repo_path.clone()
		buffer_id:     buffer_id
		buffer:        buffer.clone()
		state_key:     repository.state_key()
		version:       if requested := version {
			requested.clone()
		} else {
			buffer.version.clone()
		}
	}
	if requested := version {
		operation.phase = 'version_text'
		operation.request_id = cx.request(HostRequest{ kind: 'buffer.rope_for_version', buffer_id: buffer_id, payload: json2.encode(requested) })
	}
	store.core_operations[id] = operation.clone()
	return store.finish_core_operation(id, mut cx)
}

pub fn (mut store GitStore) get_permalink_to_line(buffer_id u64, selection LineRange, mut cx GitContext) !Pending[CoreResult] {
	buffer := cx.buffer(buffer_id) or { return error('missing buffer') }
	file := buffer.file_snapshot() or { return error('buffer has no file') }
	project_path := ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }
	if mapping := store.repository_and_path_for_project_path(project_path.clone(), cx) {
		return store.build_permalink(mapping.repository_id, mapping.repo_path, PermalinkTarget{ kind: .buffer, buffer_id: buffer_id, range: selection }, mut cx)
	}
	if buffer.language != ?string('Rust') || !store.is_local() {
		return error('no permalink available')
	}
	abs_path := store_absolutize(project_path, cx) or { return error('no permalink available') }
	id := cx.allocate_id()
	store.core_operations[id] = CoreOperation{ id: id, kind: 'cargo_permalink', path: abs_path, target: PermalinkTarget{ kind: .buffer, range: selection } }
	return store.finish_core_operation(id, mut cx)
}

pub fn (mut store GitStore) get_file_permalink(path ProjectPath, mut cx GitContext) !Pending[CoreResult] {
	mapping := store.repository_and_path_for_project_path(path.clone(), cx) or { return error('no permalink available') }
	return store.build_permalink(mapping.repository_id, mapping.repo_path, PermalinkTarget{ kind: .file, project_path: path }, mut cx)
}

pub fn (mut store GitStore) build_permalink(repository_id u64, repo_path string, target PermalinkTarget, mut cx GitContext) !Pending[CoreResult] {
	mut repository := store.repository(repository_id) or { return error('missing repository handle') }
	mut remote := 'origin'
	if branch := (&repository.snapshot_data).branch {
		if upstream := branch.upstream { remote = upstream.remote_name() or { 'origin' } }
	}
	request := RepositoryRequest{ path: repo_path.clone(), remote: remote.clone(), payload: json2.encode(PermalinkInput{ repo_path: repo_path, target: target.clone(), remote: remote }) }
	pending := repository.send_job('get_permalink', none, 'store_permalink', request, mut cx)
	store.repositories[repository_id] = repository.clone()
	id := cx.allocate_id()
	store.core_operations[id] = CoreOperation{ id: id, kind: 'permalink', repository_id: repository_id, child_id: pending.request_id }
	return Pending[CoreResult]{ request_id: id }
}

fn (store &GitStore) core_operation(id u64) ?CoreOperation {
	if operation := store.core_operations[id] { return operation.clone() }
	return none
}

fn core_reply(reply HostReply) !CoreResult {
	if reply.cancelled { return error('operation canceled') }
	if failure := reply.failure { return error(failure) }
	if reply.payload.len == 0 { return CoreResult{} }
	return json2.decode[CoreResult](reply.payload)!
}

fn (mut store GitStore) save_core_result(mut operation CoreOperation, result CoreResult, mut cx GitContext) {
	operation.result = result.clone()
	operation.complete = true
	if bridge_id := operation.bridge_id {
		cx.complete(bridge_id, HostReply{ payload: json2.encode(RepositoryResult{ text: result.text.clone(), payload: result.payload.clone() }) })
	}
	store.core_operations[operation.id] = operation.clone()
}

pub fn (mut store GitStore) finish_core_operation(id u64, mut cx GitContext) !Pending[CoreResult] {
	mut operation := store.core_operation(id) or { return error('store operation no longer exists') }
	if !operation.complete {
		store.advance_core_operation(mut operation, mut cx) or {
			operation.complete = true
			operation.failure = err.msg()
			if operation.detached { cx.emit(HostEffect{ kind: 'log.error', message: err.msg() }) }
			if bridge_id := operation.bridge_id {
				cx.complete(bridge_id, HostReply{ failure: err.msg() })
			}
			store.core_operations[id] = operation.clone()
		}
	}
	final := store.core_operation(id) or { return error('store operation no longer exists') }
	if failure := final.failure { return error(failure) }
	if result := final.result {
		return Pending[CoreResult]{ request_id: id, value: result.clone() }
	}
	return Pending[CoreResult]{ request_id: id }
}

pub fn (mut store GitStore) advance_core_operations(mut cx GitContext) {
	for id in store.core_operations.keys() {
		store.finish_core_operation(id, mut cx) or { continue }
	}
}

// Rust repository futures share an Arc to the backend. Keep all translated
// snapshots of that same native backend in agreement after its setter returns;
// a replacement worker with a different backend retains its own trust state.
fn (mut store GitStore) apply_backend_trust(backend_id u64, trusted bool, mut cx GitContext) {
	for id in store.repositories.keys() {
		mut repository := store.repository(id) or { continue }
		if repository.state.kind != .local || repository.state.local.backend_id != backend_id {
			continue
		}
		repository.state.local.trusted = trusted
		store.repositories[id] = repository.clone()
	}
	for key in cx.repository_states.keys() {
		if original := (&cx).repository_states[key] {
			if original.kind != .local || original.local.backend_id != backend_id { continue }
			mut state := original.clone()
			state.local.trusted = trusted
			cx.repository_states[key] = state.clone()
		}
	}
	for key in cx.repository_initializations.keys() {
		if original := (&cx).repository_initializations[key] {
			if original.state.kind != .local || original.state.local.backend_id != backend_id {
				continue
			}
			mut initialization := original.clone()
			initialization.state.local.trusted = trusted
			cx.repository_initializations[key] = initialization.clone()
		}
	}
}

fn (mut store GitStore) advance_core_operation(mut operation CoreOperation, mut cx GitContext) ! {
	if operation.complete { return }
	match operation.kind {
		'forward', 'git_init', 'git_clone', 'git_config' {
			reply := cx.take_reply(operation.request_id) or { return }
			result := core_reply(reply)!
			store.save_core_result(mut operation, result, mut cx)
		}
		'remote_git_clone' {
			reply := cx.take_reply(operation.request_id) or { return }
			if reply.cancelled { return error('operation canceled') }
			if failure := reply.failure { return error(failure) }
			response := json2.decode[GitCloneReply](reply.payload)!
			if !response.success { return error('Git Clone failed') }
			store.save_core_result(mut operation, CoreResult{}, mut cx)
		}
		'set_trusted' {
			if operation.phase == '' {
				state := advance_repository_initialization(operation.state_key, mut cx) or {
					// The source's detached task ignores a failed repository future.
					store.save_core_result(mut operation, CoreResult{}, mut cx)
					return
				}
				if native := state.value {
					if native.kind != .local || native.failure != none {
						store.save_core_result(mut operation, CoreResult{}, mut cx)
						return
					}
					operation.repository_state = native.clone()
					operation.request_id = cx.request(HostRequest{ kind: 'git.set_trusted', repository_id: operation.repository_id, backend_id: native.local.backend_id, payload: json2.encode(operation.flag) })
					operation.phase = 'written'
				}
			} else if reply := cx.take_reply(operation.request_id) {
				_ := core_reply(reply)!
				native := (&operation).repository_state or { return error('missing captured repository state') }
				store.apply_backend_trust(native.local.backend_id, operation.flag, mut cx)
				store.save_core_result(mut operation, CoreResult{}, mut cx)
				return
			}
			store.core_operations[operation.id] = operation.clone()
		}
		'buffer_repath', 'permalink' {
			mut result := RepositoryResult{}
			if operation.payload.len > 0 {
				result = json2.decode[RepositoryResult](operation.payload)!
			} else {
				mut repository := store.repository(operation.repository_id) or { return error('repository was released') }
				pending := repository.finish_operation(operation.child_id, mut cx) or {
					store.repositories[operation.repository_id] = repository.clone()
					return err
				}
				store.repositories[operation.repository_id] = repository.clone()
				result = pending.value or { return }
			}
			if operation.kind == 'buffer_repath' {
				buffer := cx.buffer(operation.buffer_id) or { return error('buffer was released') }
				mut state := store.buffer_git_state(operation.buffer_id) or { return error('diff state was released') }
				change := (&result).diff_bases or { return error('missing loaded diff bases') }
				state.diff_bases_changed(buffer, change, mut cx)
				store.diffs[operation.buffer_id] = state.clone()
				store.save_core_result(mut operation, CoreResult{}, mut cx)
			} else {
				store.save_core_result(mut operation, CoreResult{ text: result.text or { '' } }, mut cx)
			}
		}
		'cargo_permalink' {
			query := get_permalink_in_rust_registry_src(operation.path, operation.target.range.start, operation.target.range.end, cx.provider_registry_id, mut cx.paths)
			if !query.ready { return }
			if failure := query.failure { return error('no permalink available: ${failure}') }
			url := query.value or { return error('no permalink available') }
			store.save_core_result(mut operation, CoreResult{ text: url }, mut cx)
		}
		'blame' { store.advance_blame(mut operation, mut cx)! }
		'permalink_inner' { store.advance_permalink(mut operation, mut cx)! }
		else { return error('unknown store operation ${operation.kind}') }
	}
}

fn (mut store GitStore) advance_blame(mut operation CoreOperation, mut cx GitContext) ! {
	if operation.phase == 'version_text' {
		reply := cx.take_reply(operation.request_id) or { return }
		operation.buffer.text = core_reply(reply)!.text
		operation.phase = 'state'
	}
	if operation.phase == 'state' {
		pending := advance_repository_initialization(operation.state_key, mut cx)!
		state := pending.value or {
			store.core_operations[operation.id] = operation.clone()
			return
		}
		if failure := state.failure { return error(failure) }
		operation.repository_state = state.clone()
		operation.request_id = cx.request(HostRequest{
			kind:          if state.kind == .local {
				'git.blame'
			} else {
				'rpc.blame_buffer'
			}
			repository_id: operation.repository_id
			backend_id:    state.local.backend_id
			project_id:    state.remote.project_id
			peer_id:       state.remote.client_id
			client_id:     state.remote.client_id
			buffer_id:     operation.buffer_id
			payload:       json2.encode(BlameInput{ path: operation.path.clone(), content: operation.buffer.text.clone(), line_ending: operation.buffer.line_ending.clone(), buffer_id: operation.buffer_id, version: operation.version.clone() })
		})
		operation.phase = 'blame'
		store.core_operations[operation.id] = operation.clone()
		return
	}
	if operation.phase == 'blame' {
		reply := cx.take_reply(operation.request_id) or { return }
		state := (&operation).repository_state or { return error('missing captured repository state') }
		if state.kind == .remote {
			if reply.cancelled { return error('operation canceled') }
			if failure := reply.failure { return error(failure) }
			response := json2.decode[BlameBufferResponse](reply.payload)!
			store.save_core_result(mut operation, CoreResult{ blame: deserialize_blame_buffer_response(response) }, mut cx)
		} else {
			result := core_reply(reply) or { return error('Failed to blame "${operation.path}": ${err.msg()}') }
			store.save_core_result(mut operation, result, mut cx)
		}
	}
}

fn (mut store GitStore) begin_permalink_bridge(repository Repository, bridge StoreContinuation, mut cx GitContext) ! {
	request := json2.decode[RepositoryRequest](bridge.payload)!
	input := json2.decode[PermalinkInput](request.payload)!
	job := repository.operation_snapshot(bridge.operation_id) or { return error('permalink repository job was released') }
	state := repository_captured_state(job.state_key, &repository.state, mut cx) or { return error('permalink repository state is not ready') }
	id := cx.allocate_id()
	store.core_operations[id] = CoreOperation{ id: id, kind: 'permalink_inner', phase: 'start', repository_id: repository.snapshot_data.id, repository_state: state, target: input.target.clone(), path: input.repo_path.clone(), remote: input.remote.clone(), payload: json2.encode(input), bridge_id: bridge.id }
	store.finish_core_operation(id, mut cx)!
}

fn (mut store GitStore) advance_permalink(mut operation CoreOperation, mut cx GitContext) ! {
	state := (&operation).repository_state or { return error('missing captured repository state') }
	if operation.phase == 'start' {
		if state.kind == .local {
			operation.request_id = cx.request(HostRequest{ kind: 'git.remote_url', repository_id: operation.repository_id, backend_id: state.local.backend_id, payload: operation.remote.clone() })
			operation.phase = 'remote_url'
		} else {
			operation.request_id = cx.request(HostRequest{
				kind:          if operation.target.kind == .buffer {
					'rpc.get_permalink_to_line'
				} else {
					'rpc.get_file_permalink'
				}
				repository_id: operation.repository_id
				project_id:    state.remote.project_id
				peer_id:       state.remote.client_id
				client_id:     state.remote.client_id
				buffer_id:     operation.target.buffer_id
				payload:       json2.encode(operation.target)
			})
			operation.phase = 'remote_permalink'
		}
		store.core_operations[operation.id] = operation.clone()
		return
	}
	reply := cx.take_reply(operation.request_id) or { return }
	mut input := json2.decode[PermalinkInput](operation.payload)!
	match operation.phase {
		'remote_url' {
			result := core_reply(reply) or { return error('remote "${operation.remote}" not found: ${err.msg()}') }
			input.provider_remote = result.text.clone()
			operation.request_id = cx.request(HostRequest{ kind: 'git.head_sha', repository_id: operation.repository_id, backend_id: state.local.backend_id })
			operation.phase = 'head_sha'
		}
		'head_sha' {
			result := repo_reply_result(reply) or { return error('reading HEAD SHA: ${err.msg()}') }
			input.sha = result.text or { return error('reading HEAD SHA') }
			operation.request_id = cx.request(HostRequest{ kind: 'git.parse_remote_url', payload: input.provider_remote.clone(), project_id: cx.provider_registry_id })
			operation.phase = 'parse_remote'
		}
		'parse_remote' {
			result := core_reply(reply) or { return error('parsing Git remote URL: ${err.msg()}') }
			input.provider_id = result.id
			input.provider_remote = result.text.clone()
			operation.request_id = cx.request(HostRequest{ kind: 'git_provider.build_permalink', payload: json2.encode(input.clone()) })
			operation.phase = 'built'
		}
		'remote_permalink' {
			if reply.cancelled { return error('operation canceled') }
			if failure := reply.failure { return error(failure) }
			result := json2.decode[RpcPermalinkResponse](reply.payload)!
			operation.request_id = cx.request(HostRequest{ kind: 'url.parse', payload: result.permalink.clone() })
			operation.phase = 'parsed_remote'
		}
		'built', 'parsed_remote' {
			result := core_reply(reply) or { return error('failed to parse permalink: ${err.msg()}') }
			store.save_core_result(mut operation, result, mut cx)
			return
		}
		else { return error('invalid permalink phase') }
	}
	operation.payload = json2.encode(input)
	store.core_operations[operation.id] = operation.clone()
}
