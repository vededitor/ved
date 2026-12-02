// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

pub struct RpcEnvelope implements Owned, IClone {
pub:
	message_id         u32
	sender_id          u64
	original_sender_id Number
	payload            NativeRequest
}

fn (envelope &RpcEnvelope) original_sender() !u64 {
	if !envelope.original_sender_id.present { return error('missing original sender') }
	return envelope.original_sender_id.value
}

// project.rs adapted L5695:C196
// RPC message handlers
// end project.rs adapted L5695:C196
pub fn (mut project Project) handle_unshare_project() ! {
	if project.is_local() || project.is_via_remote_server() {
		project.unshare()!
	} else {
		project.disconnected_from_host()
	}
}

pub fn (mut project Project) handle_add_collaborator(collaborators []Collaborator) ! {
	if collaborators.len == 0 { return error('empty collaborator') }
	collaborator := collaborators[0]
	if !collaborator.valid { return error('invalid collaborator') }
	project.call(.buffer, .forget_shared_buffers_for, NativeRequest{ id: collaborator.peer_id })!
	project.call(.breakpoint, .broadcast, NativeRequest{})!
	project.emit(Event{ kind: .collaborator_joined, id: collaborator.peer_id })
	for i, previous in project.collaborator_list {
		if previous.peer_id == collaborator.peer_id {
			project.collaborator_list[i] = collaborator
			return
		}
	}
	project.collaborator_list << collaborator
}

pub fn (mut project Project) handle_update_project_collaborator(old_peer_id Number, new_peer_id Number) ! {
	if !old_peer_id.present { return error('missing old peer id') }
	if !new_peer_id.present { return error('missing new peer id') }
	mut index := -1
	for i, value in project.collaborator_list {
		if value.peer_id == old_peer_id.value {
			index = i
			break
		}
	}
	if index < 0 { return error('received UpdateProjectCollaborator for unknown peer') }
	collaborator := project.collaborator_list[index]
	project.collaborator_list.delete(index)
	project.collaborator_list << Collaborator{ ...collaborator, peer_id: new_peer_id.value }
	project.call(.buffer, .update_peer_id, NativeRequest{ id: old_peer_id.value, id2: new_peer_id.value })!
	if collaborator.is_host {
		if project.client_state.kind == .collab { project.client_state.host_reconnected = true }
		project.call(.buffer, .discard_incomplete, NativeRequest{})!
		project.enqueue_buffer_ordered_message(BufferOrderedMessage{ kind: .resync })!
		project.emit(Event{ kind: .host_reshared })
	}
	project.emit(Event{ kind: .collaborator_updated, id: old_peer_id.value, id2: new_peer_id.value })
}

pub fn (mut project Project) handle_remove_collaborator(peer_id Number) ! {
	if !peer_id.present { return error('invalid peer id') }
	mut index := -1
	for i, value in project.collaborator_list {
		if value.peer_id == peer_id.value {
			index = i
			break
		}
	}
	if index < 0 { return error('unknown peer ${peer_id.value}') }
	replica_id := project.collaborator_list[index].replica_id
	project.collaborator_list.delete(index)
	project.call(.buffer, .forget_shared_buffers_for, NativeRequest{ id: peer_id.value })!
	for buffer in project.opened_buffers()! {
		project.call(.buffer, .remove_peer, NativeRequest{ id: buffer.id, id2: u64(replica_id) })!
	}
	project.call(.git, .forget_shared_diffs_for, NativeRequest{ id: peer_id.value })!
	project.emit(Event{ kind: .collaborator_left, id: peer_id.value })
}

// project.rs adapted L5818:C197
// Don't handle messages that were sent before the response to us joining the project
// end project.rs adapted L5818:C197
pub fn (mut project Project) handle_update_project(message_id u32, worktrees []Worktree) ! {
	// Messages sent before the join response cannot overwrite its newer snapshot.
	if message_id <= project.join_project_response_message_id { return }
	host_reconnected := project.client_state.kind == .collab && project.client_state.host_reconnected
	if project.client_state.kind == .collab { project.client_state.host_reconnected = false }
	for tree in worktrees {
		exists := if _ := project.worktree_for_id(tree.id) { true } else { false }
		if host_reconnected || !exists {
			project.call(.settings, .clear_local_settings, NativeRequest{ id: tree.id }) or { project.log(err.msg()) }
		}
	}
	project.set_worktrees_from_proto(worktrees)!
}

pub fn (mut project Project) handle_toast(notification_id string, message string) {
	project.emit(Event{ kind: .toast, text: notification_id, text2: message })
}

pub fn (mut project Project) handle_global_skills_changed() {
	project.emit(Event{ kind: .global_skills_changed })
}

// project.rs adapted L5872:C198
// The remote connection type, OS, version, and architecture are all
// end project.rs adapted L5872:C198
// project.rs adapted L5873:C199
// already known from connection setup, so they don't need to be sent
// end project.rs adapted L5873:C199
// project.rs adapted L5874:C200
// with each event.
// end project.rs adapted L5874:C200
pub fn (project &Project) handle_telemetry_event(event_json string) ! {
	if project.remote_options.len == 0 { return }
	remote := &project.remote_options[0]
	// Connection metadata is known locally and deliberately absent from the RPC.
	project.call(.client, .report_remote_event, NativeRequest{
		payload: event_json
		texts:   [
			remote.connection_type.clone(),
			remote.platform.clone(),
			remote.os_version.clone(),
			remote.architecture.clone(),
		]
	}) or { project.log(err.msg()) }
}

pub struct PromptPending implements Owned {
	host    Host
	channel Native
	actions []string
}

// project.rs adapted L5930:C201
// We drop `this` to avoid holding a reference in this future for too
// end project.rs adapted L5930:C201
// project.rs adapted L5931:C202
// long.
// end project.rs adapted L5931:C202
// project.rs adapted L5932:C203
// If we keep the reference, we might not drop the Project early
// end project.rs adapted L5932:C203
// project.rs adapted L5933:C204
// enough when closing a window and it will only get releases on the
// end project.rs adapted L5933:C204
// project.rs adapted L5934:C205
// next `flush_effects()` call.
// end project.rs adapted L5934:C205
pub fn (mut project Project) handle_language_server_prompt_request(level Number, message string, actions []string, lsp_name string) !PromptPending {
	if !level.present || level.value > 2 { return error('Invalid prompt level') }
	channel := project.call(.project, .bounded_response_channel, NativeRequest{ number: 1 })!
	project.emit(Event{ kind: .language_server_prompt, id: channel.id, id2: level.value, text: message, text2: lsp_name, data: actions.join('\n') })
	project.call(.project, .publish_prompt, NativeRequest{ id: channel.id, id2: level.value, texts: actions.clone() })!
	// Only this response channel and immutable action values escape the method.
	// There is no Project lease in the waiting future, so closing a window can
	// release the project before GPUI's next flush_effects call.
	return PromptPending{ host: project.host_api.clone(), channel: project.host_api.native(channel.id), actions: actions }
}

pub fn (pending &PromptPending) finish() !Number {
	answer := pending.host.request(NativeRequest{ service: .project, op: .receive_prompt_response, id: pending.channel.id })!
	if !answer.present { return Number{} }
	for i, action in pending.actions { if action == answer.text { return some_number(u64(i)) } }
	return Number{}
}

pub struct ShowDocumentPending implements Owned {
	host    Host
	channel Native
	uri     string
}

pub fn (mut project Project) handle_language_server_show_document_request(uri string, external bool, take_focus bool, selection_start []Point, selection_end []Point) !ShowDocumentPending {
	parsed := project.call(.lsp, .parse_uri, NativeRequest{ text: uri.clone() }) or { return error('parsing show document uri ${uri}: ${err}') }
	channel := project.call(.project, .bounded_response_channel, NativeRequest{ number: 1 })!
	selected := selection_start.len > 0 && selection_end.len > 0
	range := if selected { PointRange{selection_start[0], selection_end[0]} } else { PointRange{} }
	project.emit(Event{ kind: .language_server_show_document, id: channel.id, text: parsed.text.clone() })
	project.call(.project, .publish_show_document, NativeRequest{ id: channel.id, text: parsed.text.clone(), flag: external, flag2: take_focus, flag3: selected, point_range: range })!
	return ShowDocumentPending{ host: project.host_api.clone(), channel: project.host_api.native(channel.id), uri: uri }
}

pub fn (pending &ShowDocumentPending) finish() ! {
	answer := pending.host.request(NativeRequest{ service: .project, op: .receive_show_document_response, id: pending.channel.id }) or { return error('show document request for ${pending.uri} was not handled successfully') }
	if !answer.flag {
		return error('show document request for ${pending.uri} was not handled successfully')
	}
}

pub fn (mut project Project) handle_hide_toast(notification_id string) {
	project.emit(Event{ kind: .hide_toast, text: notification_id })
}

// project.rs adapted L6006:C206
// Collab sends UpdateWorktree protos as messages
// end project.rs adapted L6006:C206
pub fn (project &Project) handle_update_worktree(request NativeRequest) ! {
	tree := project.worktree_for_id(request.id) or { return }
	if tree.local { return error('UpdateWorktree requires a remote worktree') }
	project.call(.worktree, .update_from_remote, request)!
}

pub fn (project &Project) handle_update_buffer_from_remote_server(envelope RpcEnvelope) ! {
	remote := project.remote_id()
	if remote.present {
		mut forwarded := envelope.payload.clone()
		forwarded.id = remote.value
		project.call(.client, .detach_update_buffer, forwarded) or { project.log(err.msg()) }
	}
	project.call(.buffer, .handle_update_buffer, envelope.payload.clone())!
}

pub fn (project &Project) handle_update_buffer(envelope RpcEnvelope) ! {
	if project.is_via_remote_server() {
		mut forwarded := envelope.payload.clone()
		forwarded.id = remote_server_project_id
		project.call(.remote, .detach_update_buffer, forwarded) or { project.log(err.msg()) }
	}
	project.call(.buffer, .handle_update_buffer, envelope.payload.clone())!
}

pub fn (project &Project) handle_trust_worktrees(paths []string) ! {
	if project.is_via_collab() { return }
	trusted := project.call(.trusted_worktrees, .try_get_global, NativeRequest{})!
	if !trusted.present { return error('missing trusted worktrees') }
	mut valid := []string{}
	for path in paths {
		parsed := project.call(.trusted_worktrees, .path_trust_from_proto, NativeRequest{ text: path.clone() }) or { continue }
		if parsed.present { valid << parsed.text.clone() }
	}
	project.call(.trusted_worktrees, .trust, NativeRequest{ id: trusted.id, texts: valid, handles: project.dependencies([.worktree]) })!
}

pub fn (project &Project) handle_restrict_worktrees(worktree_ids []u64) ! {
	if project.is_via_collab() { return }
	trusted := project.call(.trusted_worktrees, .try_get_global, NativeRequest{})!
	if !trusted.present { return error('missing trusted worktrees') }
	mut ids := []u64{}
	for id in worktree_ids { if id !in ids { ids << id } }
	project.call(.trusted_worktrees, .restrict, NativeRequest{ id: trusted.id, ids: ids, handles: project.dependencies([.worktree]) })!
}

// project.rs adapted L6094:C207
// Goes from host to client.
// end project.rs adapted L6094:C207
pub fn (project &Project) handle_find_search_candidates_chunk(envelope RpcEnvelope) ! {
	project.call(.buffer, .handle_find_search_candidates_chunk, envelope.payload.clone())!
}

// project.rs adapted L6104:C208
// Goes from client to host.
// end project.rs adapted L6104:C208
pub fn (project &Project) handle_find_search_candidates_cancel(envelope RpcEnvelope) ! {
	project.call(.buffer, .handle_find_search_candidates_cancel, envelope.payload.clone())!
}

pub fn (project &Project) handle_create_buffer_for_peer(envelope RpcEnvelope) ! {
	mut request := envelope.payload.clone()
	request.id3 = project.replica_id()
	request.capability = project.capability()
	project.call(.buffer, .handle_create_buffer_for_peer, request)!
}

pub fn (mut project Project) handle_toggle_lsp_logs(envelope RpcEnvelope) ! {
	peer := envelope.original_sender()!
	if envelope.payload.number < 0 || envelope.payload.number > 2 {
		return error('invalid log type')
	}
	kind := ['logs', 'trace', 'rpc'][envelope.payload.number]
	project.emit(Event{ kind: .toggle_lsp_logs, id: peer, id2: envelope.payload.id, bool_value: envelope.payload.flag, text: kind })
}

pub fn (project &Project) handle_synchronize_buffers(envelope RpcEnvelope) !NativeReply {
	mut request := envelope.payload.clone()
	request.handles << project.dependencies([.client])
	return project.call(.buffer, .handle_synchronize_buffers, request)
}

// project.rs adapted L6220:C209
// Goes from client to host.
// end project.rs adapted L6220:C209
pub fn (project &Project) handle_search_candidate_buffers(envelope RpcEnvelope) ! {
	peer := if envelope.original_sender_id.present {
		envelope.original_sender_id.value
	} else {
		envelope.sender_id
	}
	request := &envelope.payload
	if !request.flag { return error('missing query field') }
	query := project.call(.search, .query_from_proto, NativeRequest{ payload: request.payload.clone(), style: project.path_style() })!
	search := project.search_impl(SearchQuery{ payload: query.payload.clone(), opened_only: query.flag })!
	mut dependencies := []ServiceHandle{}
	for service in [Service.project, .buffer, .client] {
		if service.str() in project.services {
			dependencies << ServiceHandle{ service: service, native: project.services[service.str()].clone() }
		}
	}
	// The GPUI dependency schedules this concrete V continuation and returns its
	// cancellation lease. Registering that lease acknowledges the request before
	// the search completes; all search/share/send logic remains below in V.
	task := project.host_api.schedule_candidate_search(CandidateSearchTask{ host: project.host_api.clone(), search: project.host_api.native(search.id), services: dependencies, project_id: request.id, peer_id: peer, handle: request.id2 })!
	project.call(.buffer, .register_ongoing_project_search, NativeRequest{ id: peer, id2: request.id2, handles: [task] })!
}

pub struct CandidateSearchTask implements Owned {
	host       Host
	search     Native
	services   []ServiceHandle
	project_id u64
	peer_id    u64
	handle     u64
}

fn (task &CandidateSearchTask) call(service Service, op NativeOp, arguments NativeRequest) !NativeReply {
	mut request := arguments
	request.service = service
	request.op = op
	for index in 0 .. task.services.len {
		item := &task.services[index]
		if item.service == service { request.handles << item.native.clone() }
	}
	return task.host.request(request)
}

fn (task &CandidateSearchTask) log(message string) {
	task.call(.project, .log, NativeRequest{ text: message }) or {}
}

// The executor must own this continuation until run returns or cancellation has
// unblocked its external channel primitives. No borrowed Project enters it.
pub fn (task &CandidateSearchTask) run() ! {
	reply := task.call(.search, .new_adaptive_batcher, NativeRequest{})!
	mut batcher := task.host.native(reply.id)
	defer { batcher.drop() }
	// Producer and receiver are distinct owning leases. Dropping a failed sender
	// releases the receiver even while the producer is still alive.
	receiver := task.host.native(reply.id2)
	mut clients := []Native{}
	for index in 0 .. task.services.len {
		item := &task.services[index]
		if item.service == .client { clients << item.native.clone() }
	}
	sender := spawn send_search_candidate_batches(task.host.clone(), receiver, clients, task.project_id, task.peer_id, task.handle)
	mut failure := ''
	for {
		next := task.call(.search, .matching_buffers_next, NativeRequest{ id: task.search.id, handles: [task.search.clone()] }) or {
			failure = err.msg()
			break
		}
		if !next.present { break }
		for buffer in next.buffers {
			if buffer.file.len > 0 && buffer.file[0].private { continue }
			task.call(.buffer, .create_buffer_for_peer, NativeRequest{ buffer: buffer.clone(), id: task.peer_id }) or {
				task.log(err.msg())
			}
			task.call(.search, .batcher_push, NativeRequest{ id: batcher.id, id2: buffer.id, handles: [batcher.clone()] }) or {
				failure = err.msg()
				break
			}
		}
		if failure.len > 0 { break }
	}
	if failure.len == 0 {
		task.call(.search, .batcher_flush, NativeRequest{ id: batcher.id, handles: [batcher.clone()] }) or { failure = err.msg() }
	}
	// Closing the producer is the Drop boundary that makes batches.next return
	// None. It also unblocks the sender when an earlier await failed.
	task.call(.search, .batcher_close, NativeRequest{ id: batcher.id, handles: [batcher.clone()] }) or {
		if failure.len == 0 {
			failure = err.msg()
		}
	}
	outcome := sender.wait()
	if failure.len > 0 { return error(failure) }
	if outcome.error_text.len > 0 { return error(outcome.error_text) }
	task.call(.client, .find_search_candidates_done, NativeRequest{ id: task.project_id, id2: task.peer_id, id3: task.handle })!
}

fn send_search_candidate_batches(host Host, batcher Native, clients []Native, project_id u64, peer_id u64, handle u64) TaskOutcome {
	for {
		batch := host.request(NativeRequest{ service: .search, op: .batcher_next, id: batcher.id, handles: [batcher.clone()] }) or { return TaskOutcome{ error_text: err.msg() } }
		if !batch.present { break }
		host.request(NativeRequest{ service: .client, op: .find_search_candidates_chunk, id: project_id, id2: peer_id, id3: handle, ids: batch.ids.clone(), handles: clients.clone() }) or { return TaskOutcome{ error_text: err.msg() } }
	}
	return TaskOutcome{}
}

pub fn (project &Project) handle_open_buffer_by_id(envelope RpcEnvelope) !u64 {
	peer := envelope.original_sender()!
	if envelope.payload.id == 0 { return error('invalid buffer id') }
	buffer := project.open_buffer_by_id(envelope.payload.id)!
	return project.respond_to_open_buffer_request(buffer, peer)
}

pub fn (project &Project) handle_open_buffer_by_path(envelope RpcEnvelope) !u64 {
	peer := envelope.original_sender()!
	path := from_unix_path(&envelope.payload.path.path) or { return error('invalid relative path') }
	buffer := project.open_buffer(&ProjectPath{ worktree_id: envelope.payload.path.worktree_id, path: path })!
	return project.respond_to_open_buffer_request(buffer, peer)
}

pub fn (project &Project) handle_open_new_buffer(envelope RpcEnvelope) !u64 {
	buffer := project.create_buffer([]Native{}, true)!
	peer := envelope.original_sender()!
	return project.respond_to_open_buffer_request(buffer, peer)
}

pub fn (project &Project) respond_to_open_buffer_request(buffer Buffer, peer_id u64) !u64 {
	if buffer.file.len > 0 && buffer.file[0].private { return error('UnsharedItem') }
	return project.create_buffer_for_peer(&buffer, peer_id)
}

pub fn (project &Project) create_buffer_for_peer(buffer &Buffer, peer_id u64) !u64 {
	project.call(.buffer, .create_buffer_for_peer, NativeRequest{ buffer: buffer.clone(), id: peer_id }) or { project.log(err.msg()) }
	return buffer.id
}

pub fn (project &Project) handle_create_image_for_peer(envelope RpcEnvelope) ! {
	project.call(.image, .handle_create_image_for_peer, envelope.payload.clone())!
}
