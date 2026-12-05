// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

import sync.arc

struct FailureData {
	problem IError
}

pub struct SharedFailure implements Owned, IClone, Drop {
	owner arc.Arc[FailureData] @[required]
}

pub fn shared_failure(problem IError) SharedFailure {
	return SharedFailure{ owner: arc.new(FailureData{ problem: problem }) }
}

pub fn (value &SharedFailure) clone() SharedFailure {
	return SharedFailure{ owner: value.owner.clone() }
}

pub fn (mut value SharedFailure) drop() { value.owner.drop() }

pub fn (value &SharedFailure) msg() string { return value.owner.get().problem.msg() }

pub struct TaskPoll implements Owned, IClone {
pub:
	status  PollStatus
	value   BufferSemanticTokens
	failure []SharedFailure
}

pub fn (value &TaskPoll) clone() TaskPoll {
	mut failures := []SharedFailure{}
	for failure in &value.failure { failures << failure.clone() }
	return TaskPoll{ status: value.status, value: value.value.clone(), failure: failures }
}

struct TaskState implements Owned {
mut:
	job     []QueryJob
	outcome TaskPoll
}

pub struct SemanticTokensTask implements Owned, IClone, Drop {
	state SharedCell[TaskState] @[required]
}

pub fn (value &SemanticTokensTask) clone() SemanticTokensTask {
	return SemanticTokensTask{ state: value.state.clone() }
}

pub fn (mut value SemanticTokensTask) drop() { value.state.drop() }

pub fn (value &SemanticTokensTask) strong_count() u64 { return value.state.strong_count() }

pub fn (value &SemanticTokensTask) poll() TaskPoll {
	mut guard := write_recover(&value.state)
	mut state := unsafe { guard.get() }
	if state.outcome.status == .pending {
		outcome := state.job[0].poll()
		if outcome.status != .pending {
			state.outcome = outcome.clone()
			state.job.clear()
		}
		drop_owned(outcome)
	}
	result := state.outcome.clone()
	guard.drop()
	return result
}

struct QueryJob implements Owned {
	store                   WeakCell[LspStore]
	services                arc.Arc[ServiceBox] @[required]
	buffer                  NativeOwner         @[required]
	version                 Global
	generation              u64
	for_server              ?u64
	rebuild_from_cache_only bool
mut:
	fetch      []FetchTask
	conversion []ConversionFuture
}

fn (mut job QueryJob) poll() TaskPoll {
	if job.fetch.len > 0 {
		result := job.fetch[0].poll()
		if !result.ready { return TaskPoll{} }
		job.fetch.clear()
		mut store := job.store.upgrade() or { return TaskPoll{ status: .failure, failure: [shared_failure(error('LSP store has been released'))] } }
		defer { store.drop() }
		mut guard := write_recover(&store)
		mut state := unsafe { guard.get() }
		state.services.get().api.context_update() or {
			guard.drop()
			return TaskPoll{ status: .failure, failure: [shared_failure(err)] }
		}
		if result.result.present {
			index := state.latest_index(&job.buffer)
			if state.buffers[index].semantic.len == 0 {
				state.buffers[index].semantic << SemanticTokensData{}
			}
			mut data := &state.buffers[index].semantic[0]
			if job.version == state.buffers[index].version && data.generation == job.generation {
				for server in &result.result.responses {
					if server.response.kind == .full {
						data.raw_tokens.insert(server.server_id, server_tokens(from_full(server.response.data.clone(), clone_optional(server.response.result_id))))
					} else if i := data.raw_tokens.find(server.server_id) {
						data.raw_tokens.servers[i].tokens.apply_delta(&server.response.edits, clone_optional(server.response.result_id))
					}
				}
			}
			snapshot := state.services.get().api.buffer_snapshot(&job.buffer)
			job.conversion << state.services.get().api.background_spawn(raw_to_buffer_semantic_tokens(data.raw_tokens.clone(), snapshot))
		} else {
			id := state.services.get().api.buffer_id(&job.buffer)
			if i := state.current_index(id) {
				if state.buffers[i].version == job.version && state.buffers[i].semantic.len > 0 && state.buffers[i].semantic[0].generation == job.generation {
					mut data := &state.buffers[i].semantic[0]
					if job.rebuild_from_cache_only {
						snapshot := state.services.get().api.buffer_snapshot(&job.buffer)
						job.conversion << state.services.get().api.background_spawn(raw_to_buffer_semantic_tokens(data.raw_tokens.clone(), snapshot))
					} else if job.for_server == none || data.raw_tokens.servers.len == 0 {
						data.evict_all()
					} else {
						// A targeted fetch with no requests must keep other servers' tokens.
						snapshot := state.services.get().api.buffer_snapshot(&job.buffer)
						job.conversion << state.services.get().api.background_spawn(raw_to_buffer_semantic_tokens(data.raw_tokens.clone(), snapshot))
					}
				}
			}
		}
		guard.drop()
		if job.conversion.len == 0 { return TaskPoll{ status: .success } }
	}
	conversion_result := job.conversion[0].poll()
	if !conversion_result.ready { return TaskPoll{} }
	result := conversion_result.value.clone()
	drop_owned(conversion_result)
	job.conversion.clear()
	return TaskPoll{ status: .success, value: result }
}

fn clone_optional(value ?string) ?string {
	if text := value { return text.clone() }
	return none
}

// This imported LspStore helper is small enough to preserve directly: an empty
// non-authoritative server set leaves prior cache entries untouched.
fn (mut data SemanticTokensData) missing_servers_to_query(current &[]u64) []u64 {
	if current.len == 0 { return []u64{} }
	mut i := data.raw_tokens.servers.len - 1
	for i >= 0 {
		if data.raw_tokens.servers[i].id !in current { data.raw_tokens.servers.delete(i) }
		i--
	}
	mut j := data.fetched_servers.len - 1
	for j >= 0 {
		if data.fetched_servers[j] !in current { data.fetched_servers.delete(j) }
		j--
	}
	mut missing := []u64{}
	for id in current { if id !in data.fetched_servers { insert_id(mut missing, id) } }
	return missing
}

pub fn semantic_tokens(store &SharedCell[LspStore], buffer NativeOwner) SemanticTokensTask {
	mut guard := write_recover(store)
	mut state := unsafe { guard.get() }
	version := state.services.get().api.buffer_version(&buffer)
	current := state.services.get().api.full_server_ids(&buffer)
	authoritative := current.len > 0 || state.services.get().api.is_local()
	index := state.latest_index(&buffer)
	if state.buffers[index].semantic.len == 0 {
		state.buffers[index].semantic << SemanticTokensData{}
	}
	mut data := &state.buffers[index].semantic[0]
	pending := data.pending_refreshes.clone()
	data.pending_refreshes.clear()
	mut shrank := false
	if authoritative {
		for server in &data.raw_tokens.servers {
			if server.id !in current {
				shrank = true
				break
			}
		}
		for id in data.fetched_servers {
			if id !in current {
				shrank = true
				break
			}
		}
	}
	invalidated := pending.len > 0 || shrank
	if invalidated {
		data.update.clear()
		data.generation++
	}
	for id in pending {
		data.raw_tokens.remove(id)
		data.remove_fetched(id)
	}
	mut to_fetch := []u64{}
	for id in pending { if id in current { insert_id(mut to_fetch, id) } }
	mut missing := []u64{}
	if current.len == 0 && authoritative {
		data.raw_tokens.servers.clear()
		data.fetched_servers.clear()
	} else {
		missing = data.missing_servers_to_query(&current)
	}
	if missing.len > 0 { data.update.clear() }
	generation := data.generation
	if data.update.len > 0 && !version.changed_since(&data.update[0].version) {
		task := data.update[0].task.clone()
		guard.drop()
		return task
	}
	for id in missing { insert_id(mut to_fetch, id) }
	rebuild := invalidated && to_fetch.len == 0
	for_server := if to_fetch.len == 1 { ?u64(to_fetch[0]) } else { none }
	if !rebuild {
		if id := for_server {
			data.add_fetched(id)
		} else {
			for id in current { data.add_fetched(id) }
		}
	}
	services := state.services.clone()
	guard.drop()
	fetch := if rebuild {
		ready_fetch(services.clone(), store.downgrade(), buffer.clone())
	} else {
		fetch_semantic_tokens_for_buffer(store, &buffer, for_server)
	}
	job := QueryJob{ store: store.downgrade(), services: services.clone(), buffer: buffer, version: version.clone(), generation: generation, for_server: for_server, rebuild_from_cache_only: rebuild, fetch: [fetch] }
	task := SemanticTokensTask{ state: shared_cell(TaskState{ job: [job] }) }
	mut update_guard := write_recover(store)
	mut updated := unsafe { update_guard.get() }
	updated.buffers[index].semantic[0].update = [CachedUpdate{ version: version, task: task.clone() }]
	update_guard.drop()
	services.get().api.schedule(task.clone())
	return task
}

pub fn refresh_semantic_tokens(store &SharedCell[LspStore], server_id u64) {
	mut guard := write_recover(store)
	mut state := unsafe { guard.get() }
	for i in 0 .. state.buffers.len {
		if state.buffers[i].semantic.len > 0 {
			insert_id(mut state.buffers[i].semantic[0].pending_refreshes, server_id)
		}
	}
	services := state.services.clone()
	guard.drop()
	services.get().api.emit_refresh(server_id)
	clients := services.get().api.downstream_client()
	defer { drop_owned(clients) }
	if clients.len > 0 {
		id := services.get().api.next_wire_refresh_request_id()
		services.get().api.send_refresh(&clients[0].owner, clients[0].project_id, server_id, id) or {
			message := err.msg()
			services.get().api.log_error(&message)
		}
	}
}

pub struct Ack implements Copy {}

pub fn handle_refresh_semantic_tokens(store &SharedCell[LspStore], server_id u64) Ack {
	refresh_semantic_tokens(store, server_id)
	return Ack{}
}
