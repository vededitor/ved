// SPDX-License-Identifier: GPL-3.0-or-later
module projectsemantics

import sync.arc

struct PendingResponse implements Owned {
	server_id u64
mut:
	future   []ResponseFuture
	finished bool
	response []SemanticTokensResponse
}

pub struct FetchResult implements Owned, IClone {
pub:
	present   bool
	responses []ServerResponse
}

pub struct FetchPoll implements Owned {
pub:
	ready  bool
	result FetchResult
}

pub struct FetchTask implements Owned {
	services arc.Arc[ServiceBox] @[required]
	store    WeakCell[LspStore]
	buffer   NativeOwner @[required]
mut:
	remote    bool
	started   bool
	request   []RemoteFuture
	keepalive []SharedCell[LspStore]
	responses []PendingResponse
	finished  bool
	result    FetchResult
}

pub fn fetch_semantic_tokens_for_buffer(store &SharedCell[LspStore], buffer &NativeOwner, for_server ?u64) FetchTask {
	mut guard := write_recover(store)
	mut state := unsafe { guard.get() }
	services := state.services.clone()
	mut task := FetchTask{ services: services, store: store.downgrade(), buffer: buffer.clone() }
	clients := state.services.get().api.upstream_client()
	defer { drop_owned(clients) }
	if clients.len > 0 {
		task.remote = true
		if !state.services.get().api.is_capable_for_proto_request(buffer, for_server) {
			task.finished = true
			guard.drop()
			return task
		}
		timeout := state.services.get().api.request_timeout()
		task.request << state.services.get().api.request_upstream(&clients[0].owner, clients[0].project_id, timeout, buffer, for_server)
	} else {
		servers := state.services.get().api.full_server_ids(buffer)
		for server_id in servers {
			if filter := for_server {
				if filter != server_id { continue }
			}
			mut request := Request{ kind: .full, for_server: server_id }
			if result_id := state.semantic_tokens_result_id(server_id, buffer) {
				if server_id in state.services.get().api.delta_server_ids(buffer, &result_id) {
					request = Request{ kind: .delta, previous_result_id: result_id.clone() }
				}
			}
			future := state.services.get().api.request_lsp(buffer.clone(), server_id, request)
			task.responses << PendingResponse{ server_id: server_id, future: [future] }
		}
		if task.responses.len == 0 { task.finished = true }
	}
	guard.drop()
	return task
}

fn ready_fetch(services arc.Arc[ServiceBox], store WeakCell[LspStore], buffer NativeOwner) FetchTask {
	return FetchTask{ services: services, store: store, buffer: buffer, finished: true }
}

pub fn (mut task FetchTask) poll() FetchPoll {
	if task.finished { return FetchPoll{ ready: true, result: task.result.clone() } }
	if task.remote && !task.started {
		task.started = true
		if owner := task.store.upgrade() {
			task.keepalive << owner
		} else {
			task.request.clear()
			task.finished = true
			return FetchPoll{ ready: true }
		}
	}
	if task.request.len > 0 {
		result := task.request[0].poll()
		if result.status == .pending { return FetchPoll{} }
		task.request.clear()
		task.process_remote_result(&result)
		drop_owned(result)
	}
	mut all_ready := true
	for i in 0 .. task.responses.len {
		if task.responses[i].finished { continue }
		result := task.responses[i].future[0].poll()
		if result.status == .pending {
			all_ready = false
			continue
		}
		task.responses[i].finished = true
		task.responses[i].future.clear()
		if result.status == .success {
			task.responses[i].response << result.response.clone()
		} else {
			message := 'Failed to query remote semantic tokens for server ${task.responses[i].server_id}: ${result.problem}'
			task.services.get().api.log_error(&message)
		}
	}
	if !all_ready { return FetchPoll{} }
	mut responses := []ServerResponse{}
	for j in 0 .. task.responses.len {
		item := &task.responses[j]
		if item.response.len > 0 {
			// Responses form a HashMap in Rust: the last response for an id wins.
			mut found := -1
			for i in 0 .. responses.len {
				if responses[i].server_id == item.server_id {
					found = i
					break
				}
			}
			value := ServerResponse{ server_id: item.server_id, response: item.response[0].clone() }
			if found < 0 { responses << value } else { responses[found] = value }
		}
	}
	task.keepalive.clear()
	task.responses.clear()
	task.result = FetchResult{ present: true, responses: responses }
	task.finished = true
	return FetchPoll{ ready: true, result: task.result.clone() }
}

fn (mut task FetchTask) process_remote_result(result &RemotePoll) {
	if result.status == .failure { task.services.get().api.log_error(&result.problem) }
	if result.status == .success && result.present {
		for response in &result.responses {
			future := task.services.get().api.response_from_proto(response.server_id, response.payload.clone(), task.keepalive[0].clone(), task.buffer.clone())
			task.responses << PendingResponse{ server_id: response.server_id, future: [future] }
		}
	}
}
