// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub fn handle_update_buffer(owner &arc.Arc[bufferstore.StoreCell], request &RpcRequest) ! {
	id := checked_buffer_id(request.buffer_id)!
	operations := decode_operations(&request.operations, &owner.get().host)!
	mut guard := owner.get().borrow_mut()
	index := opened_index(guard.data, id)
	if index < 0 {
		guard.data.opened << OpenBuffer{ id: id, operations: operations }
		drop_owned(guard)
		return
	}
	if !guard.data.opened[index].complete {
		for i := 0; i < operations.len; i++ {
			guard.data.opened[index].operations << operations[i].clone()
		}
		drop_owned(guard)
		return
	}
	buffer := guard.data.opened[index].upgrade()
	drop_owned(guard)
	if active := buffer {
		owner.get().host.apply_ops(&active, operations)
		drop_owned(active)
	}
}

pub fn handle_update_buffer_file(owner &arc.Arc[bufferstore.StoreCell], message &Message) ! {
	id := checked_buffer_id(message.buffer_id)!
	if buffer := get_possibly_incomplete(owner, id) {
		defer { drop_owned(buffer) }
		if message.files.len == 0 { return error('invalid file') }
		worktree := worktree_for(owner, message.files[0].worktree_id) or { return error('no such worktree') }
		file := owner.get().host.file_from_proto(&message.files[0], worktree)!
		defer { drop_owned(file) }
		old_owner := arc.new(owner.get().host.buffer_info(&buffer))
		defer { drop_owned(old_owner) }
		old := old_owner.get()
		changed := old.files.len == 0 || old.files[0].get().path.get().value != file.get().path.get().value
		owner.get().host.file_updated(&buffer, file.clone())
		if changed {
			if old.files.len > 0 {
				previous := old.files[0].get()
				path := ProjectPath{ worktree_id: previous.worktree_id, path: previous.path.clone() }
				remove_path(owner, &path, id)
			}
			owner.get().host.emit(owner.get().id, Event{ kind: .buffer_changed_file_path, buffer_id: id, buffers: [buffer.clone()], old_files: clone_files(&old.files) })
		}
	}
	if downstream := downstream_for(owner) {
		update := Message{ kind: .update_file, project_id: downstream.project_id, buffer_id: id, files: message.files.clone() }
		owner.get().host.send(&downstream.client, &update) or { owner.get().host.log_message(err.msg()) }
		drop_owned(downstream)
	}
}

pub fn handle_buffer_saved(owner &arc.Arc[bufferstore.StoreCell], message &Message) ! {
	id := checked_buffer_id(message.buffer_id)!
	if buffer := get_possibly_incomplete(owner, id) {
		owner.get().host.did_save(&buffer, &message.version, message.mtime)
		drop_owned(buffer)
	}
	if downstream := downstream_for(owner) {
		saved := Message{ kind: .saved, project_id: downstream.project_id, buffer_id: id, version: message.version.clone(), mtime: message.mtime }
		owner.get().host.send(&downstream.client, &saved) or { owner.get().host.log_message(err.msg()) }
		drop_owned(downstream)
	}
}

pub fn handle_buffer_reloaded(owner &arc.Arc[bufferstore.StoreCell], message &Message) ! {
	id := checked_buffer_id(message.buffer_id)!
	if message.line_ending !in [0, 1] { return error('missing line ending') }
	ending := if message.line_ending == 0 { LineEnding.unix } else { LineEnding.windows }
	if buffer := get_possibly_incomplete(owner, id) {
		owner.get().host.did_reload(&buffer, &message.version, ending, message.mtime)
		drop_owned(buffer)
	}
	if downstream := downstream_for(owner) {
		reloaded := Message{ kind: .reloaded, project_id: downstream.project_id, buffer_id: id, version: message.version.clone(), mtime: message.mtime, line_ending: message.line_ending }
		owner.get().host.send(&downstream.client, &reloaded) or { owner.get().host.log_message(err.msg()) }
		drop_owned(downstream)
	}
}

pub fn handle_save_buffer(owner &arc.Arc[bufferstore.StoreCell], envelope &Envelope) Task {
	id := checked_buffer_id(envelope.request.buffer_id) or { return ready_task(failed_result(err)) }
	buffer := get_existing(owner, id) or { return ready_task(failed_result(err)) }
	downstream := downstream_for(owner) or { return failed_task('project is not shared') }
	project_id := downstream.project_id
	drop_owned(downstream)
	return schedule(owner, JobData{ kind: .save_request, retained_stores: [owner.clone()], project_id: project_id, buffers: [buffer], requests: [envelope.request.clone()] })
}

fn (job &Job) finish_save_request() !TaskResult {
	waited := job.begin(NativeRequest{ kind: .wait_version, owners: [job.data.get().buffers[0].clone()], versions: [job.data.get().requests[0].version.clone()] })!
	drop_owned(waited)
	info_before_owner := arc.new(job.host.buffer_info(&job.data.get().buffers[0]))
	defer { drop_owned(info_before_owner) }
	info_before := info_before_owner.get()
	id := info_before.buffer_id
	owner := job.target_owner()!
	task := save_requested(&owner, &job.data.get().buffers[0], &job.data.get().requests[0])
	drop_owned(owner)
	defer { drop_owned(task) }
	result := job.child(&task)!
	drop_owned(result)
	info_owner := arc.new(job.host.buffer_info(&job.data.get().buffers[0]))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	return TaskResult{ done: true, response: RpcResponse{ project_id: job.data.get().project_id, buffer_id: id, version: info.saved_version.clone(), mtime: copied_mtime(info) } }
}

fn save_requested(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], request &RpcRequest) Task {
	if request.new_path.len > 0 {
		if path := owner.get().host.project_path_from_proto(&request.new_path[0]) {
			return save_buffer_as(owner, buffer, path)
		}
	}
	return save_buffer(owner, buffer)
}

pub fn handle_reload_buffers(owner &arc.Arc[bufferstore.StoreCell], envelope &Envelope) Task {
	active := requested_buffers(owner, &envelope.request.buffer_ids) or { return ready_task(failed_result(err)) }
	task := reload_buffers(owner, active, false)
	return schedule(owner, JobData{ kind: .reload_request, retained_stores: [owner.clone()], children: [task], peer_id: envelope.original_sender_id or { u64(0) } })
}

fn requested_buffers(owner &arc.Arc[bufferstore.StoreCell], ids &[]u64) ![]arc.Arc[bufferstore.Resource] {
	mut requested_owners := []arc.Arc[bufferstore.Resource]{}
	for i := 0; i < ids.len; i++ {
		id := checked_buffer_id(ids[i])!
		buffer := get_existing(owner, id)!
		mut found := false
		for j := 0; j < requested_owners.len; j++ {
			if requested_owners[j].get().id == buffer.get().id {
				found = true
				break
			}
		}
		if !found { requested_owners << buffer }
	}
	return requested_owners
}

pub fn handle_close_buffer(owner &arc.Arc[bufferstore.StoreCell], envelope &Envelope) ! {
	id := checked_buffer_id(envelope.request.buffer_id)!
	peer := envelope.sender_id
	mut guard := owner.get().borrow_mut()
	index := peer_index(guard.data, peer)
	if index >= 0 {
		buffer_index := shared_index(&guard.data.peers[index], id)
		if closed := take_shared(mut guard.data.peers[index], buffer_index) {
			empty := guard.data.peers[index].buffers.len == 0
			previous := if empty { take_peer(mut guard.data, index) } else { ?PeerBuffers(none) }
			drop_owned(guard)
			owner.get().host.emit(owner.get().id, Event{ kind: .shared_buffer_closed, buffer_id: id, peer_id: peer })
			drop_owned(closed)
			drop_owned(previous)
			return
		}
	}
	drop_owned(guard)
	owner.get().host.debug('received CloseBuffer for buffer not shared with peer')
}

fn take_shared(mut peer PeerBuffers, index int) ?SharedBuffer {
	mut found := []SharedBuffer{}
	mut retained := []SharedBuffer{}
	for peer.buffers.len > 0 {
		position := peer.buffers.len - 1
		item := peer.buffers.pop()
		if position == index { found << item } else { retained << item }
	}
	retained.reverse_in_place()
	peer.buffers = retained
	if found.len == 0 { return none }
	return found.pop()
}

fn ensure_peer(mut data StoreData, peer u64) int {
	index := peer_index(&data, peer)
	if index >= 0 { return index }
	data.peers << PeerBuffers{ peer_id: peer }
	return data.peers.len - 1
}

fn retain_shared(owner &arc.Arc[bufferstore.StoreCell], peer u64, id u64, buffer &arc.Arc[bufferstore.Resource]) bool {
	mut guard := owner.get().borrow_mut()
	p := ensure_peer(mut guard.data, peer)
	if shared_index(&guard.data.peers[p], id) >= 0 {
		drop_owned(guard)
		return false
	}
	guard.data.peers[p].buffers << SharedBuffer{ id: id, buffer: buffer.clone() }
	drop_owned(guard)
	return true
}

pub fn create_buffer_for_peer(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], peer u64) Task {
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if !retain_shared(owner, peer, info.buffer_id, buffer) {
		return ready_task(TaskResult{ done: true })
	}
	downstream := downstream_for(owner) or { return ready_task(TaskResult{ done: true }) }
	defer { drop_owned(downstream) }
	mut guard := owner.get().borrow_mut()
	share_id := guard.data.next_share_id
	guard.data.next_share_id++
	drop_owned(guard)
	mut pair := channel()
	sender := pair.senders.pop()
	receiver := pair.receivers.pop()
	transfer := schedule(owner, JobData{ kind: .share_buffer, id: info.buffer_id, entry_id: share_id, project_id: downstream.project_id, peer_id: peer, buffers: [buffer.clone()], clients: [downstream.client.clone()], senders: [sender] })
	{
		mut locked := owner.get().borrow_mut()
		locked.data.pending_shares << PendingShare{ id: share_id, task: transfer }
		drop_owned(locked)
	}
	return schedule(owner, JobData{ kind: .await_signal, receivers: [receiver] })
}

fn (job &Job) finish_share() ! {
	poll := job.begin(NativeRequest{ kind: .serialize_operations, owners: [job.data.get().buffers[0].clone()] })!
	state := job.host.buffer_to_proto(&job.data.get().buffers[0])
	initial := Message{ kind: .create_for_peer, create: CreateForPeer{ project_id: job.data.get().project_id, peer_id: job.data.get().peer_id, variant: .state, state: state } }
	if _ := job.host.send(&job.data.get().clients[0], &initial) {
		job.send_share_chunks(&poll.operations) or { job.host.log_message(err.msg()) }
	} else {
		job.host.log_message(err.msg())
	}
	job.data.get().senders[0].send(TaskResult{ done: true })
	job.control.get().finishing()
	if owner := job.target.upgrade() {
		mut guard := owner.get().borrow_mut()
		mut index := -1
		for i := 0; i < guard.data.pending_shares.len; i++ {
			if guard.data.pending_shares[i].id == job.data.get().entry_id {
				index = i
				break
			}
		}
		removed := take_pending(mut guard.data, index)
		drop_owned(guard)
		drop_owned(removed)
		drop_owned(owner)
	}
}

fn (job &Job) send_share_chunks(operations &[]WireOperation) ! {
	chunks := job.host.split_operations(operations)
	for i := 0; i < chunks.len; i++ {
		job.checkpoint()!
		message := Message{ kind: .create_for_peer, create: CreateForPeer{ project_id: job.data.get().project_id, peer_id: job.data.get().peer_id, variant: .chunk, buffer_id: job.data.get().id, operations: chunks[i].clone(), is_last: i + 1 == chunks.len } }
		job.host.send(&job.data.get().clients[0], &message)!
		drop_owned(message)
	}
}

pub fn serialize_project_transaction_for_peer(owner &arc.Arc[bufferstore.StoreCell], transaction ProjectTransaction, peer u64) WireProjectTransaction {
	mut ids := []u64{}
	mut parts := []WireTransaction{}
	for i := 0; i < transaction.entries.len; i++ {
		entry := &transaction.entries[i]
		task := create_buffer_for_peer(owner, &entry.buffer, peer)
		owner.get().host.detach(task)
		info := owner.get().host.buffer_info(&entry.buffer)
		ids << info.buffer_id
		parts << owner.get().host.transaction_to_proto(&entry.transaction)
		drop_owned(info)
	}
	return WireProjectTransaction{ buffer_ids: ids, transactions: parts }
}

pub fn handle_synchronize_buffers(owner &arc.Arc[bufferstore.StoreCell], envelope &Envelope, client &arc.Arc[bufferstore.Resource]) ![]BufferVersion {
	peer := envelope.original_sender_id or { return error('missing original_sender_id on SynchronizeBuffers request') }
	mut old := []SharedBuffer{}
	{
		mut guard := owner.get().borrow_mut()
		index := ensure_peer(mut guard.data, peer)
		for guard.data.peers[index].buffers.len > 0 { old << guard.data.peers[index].buffers.pop() }
		drop_owned(guard)
	}
	drop_owned(old)
	mut versions := []BufferVersion{}
	synchronize_into(owner, envelope, client, peer, mut versions)!
	return versions
}

fn synchronize_into(owner &arc.Arc[bufferstore.StoreCell], envelope &Envelope, client &arc.Arc[bufferstore.Resource], peer u64, mut versions []BufferVersion) ! {
	for i := 0; i < envelope.buffer_versions.len; i++ {
		id := checked_buffer_id(envelope.buffer_versions[i].id)!
		if buffer := get(owner, id) {
			defer { drop_owned(buffer) }
			retain_shared(owner, peer, id, &buffer)
			info := owner.get().host.buffer_info(&buffer)
			versions << BufferVersion{ id: id, version: info.version.clone() }
			future := owner.get().host.begin(NativeRequest{ kind: .serialize_operations, owners: [buffer.clone()], versions: [envelope.buffer_versions[i].version.clone()] })!
			if info.files.len > 0 {
				update := Message{ kind: .update_file, project_id: envelope.request.project_id, buffer_id: id, files: [owner.get().host.file_to_proto(info.files[0].get())] }
				owner.get().host.send(client, &update) or { owner.get().host.log_message(err.msg()) }
			}
			// TODO(max): do something
			// client
			//     .send(proto::UpdateStagedText {
			//         project_id,
			//         buffer_id: buffer_id.into(),
			//         diff_base: buffer.diff_base().map(ToString::to_string),
			//     })
			//     .log_err();
			message := Message{ kind: .reloaded, project_id: envelope.request.project_id, buffer_id: id, version: info.saved_version.clone(), mtime: info.saved_mtime, line_ending: int(info.line_ending) }
			owner.get().host.send(client, &message) or { owner.get().host.log_message(err.msg()) }
			task := schedule(owner, JobData{ kind: .synchronize_ops, id: id, project_id: envelope.request.project_id, clients: [client.clone()], native: [future] })
			owner.get().host.detach(task)
			drop_owned(info)
			drop_owned(message)
		}
	}
}

fn (job &Job) finish_synchronize_ops() ! {
	poll := job.native(&job.data.get().native[0])!
	chunks := job.host.split_operations(&poll.operations)
	for i := 0; i < chunks.len; i++ {
		response := job.begin(NativeRequest{ kind: .rpc, owners: [job.data.get().clients[0].clone()], rpc: RpcRequest{ kind: .update, project_id: job.data.get().project_id, buffer_id: job.data.get().id, operations: chunks[i].clone() } })!
		drop_owned(response)
	}
}

fn copied_mtime(info &BufferInfo) ?Timestamp {
	if stamp := info.saved_mtime {
		return Timestamp{ seconds: stamp.seconds, nanoseconds: stamp.nanoseconds }
	}
	return none
}
