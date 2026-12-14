// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub fn wait_for_remote_buffer(owner &arc.Arc[bufferstore.StoreCell], id u64) Task {
	if store_kind(owner) != .remote {
		owner.get().host.debug('not a remote buffer store')
		return failed_task('not a remote buffer store')
	}
	mut pair := channel()
	sender := pair.senders.pop()
	receiver := pair.receivers.pop()
	{
		mut guard := owner.get().borrow_mut()
		index := listener_index(guard.data, id)
		if index >= 0 {
			guard.data.listeners[index].senders << sender
		} else {
			guard.data.listeners << ListenerEntry{ id: id, senders: [sender] }
		}
		drop_owned(guard)
	}
	return schedule(owner, JobData{ kind: .wait_remote, id: id, receivers: [receiver] })
}

fn save_remote_buffer(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], paths []PathProto) Task {
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	upstream := upstream_for(owner) or { return ready_task(failed_result(err)) }
	defer { drop_owned(upstream) }
	request := RpcRequest{ kind: .save, project_id: upstream.project_id, buffer_id: info.buffer_id, version: info.version.clone(), new_path: paths }
	return schedule(owner, JobData{ kind: .save_remote, buffers: [buffer.clone()], clients: [upstream.client.clone()], requests: [request] })
}

fn remote_open_buffer(owner &arc.Arc[bufferstore.StoreCell], path &ProjectPath, worktree arc.Arc[bufferstore.Resource]) Task {
	defer { drop_owned(worktree) }
	upstream := upstream_for(owner) or { return ready_task(failed_result(err)) }
	defer { drop_owned(upstream) }
	request := RpcRequest{ kind: .open_path, project_id: upstream.project_id, worktree_id: path.worktree_id, path: path.path.get().value.clone() }
	return schedule(owner, JobData{ kind: .open_remote, clients: [upstream.client.clone()], requests: [request] })
}

fn remote_create_buffer(owner &arc.Arc[bufferstore.StoreCell], languages []arc.Arc[bufferstore.Resource], searchable bool) Task {
	upstream := upstream_for(owner) or { return ready_task(failed_result(err)) }
	defer { drop_owned(upstream) }
	future := owner.get().host.begin(NativeRequest{ kind: .rpc, owners: [upstream.client.clone()], rpc: RpcRequest{ kind: .open_new, project_id: upstream.project_id } }) or { return ready_task(failed_result(err)) }
	return schedule(owner, JobData{ kind: .create_remote, native: [future], languages: languages, searchable: searchable })
}

fn remote_reload_buffers(owner &arc.Arc[bufferstore.StoreCell], active []arc.Arc[bufferstore.Resource], push_history bool) Task {
	defer { drop_owned(active) }
	mut ids := []u64{}
	for i := 0; i < active.len; i++ {
		info := owner.get().host.buffer_info(&active[i])
		ids << info.buffer_id
		drop_owned(info)
	}
	upstream := upstream_for(owner) or { return ready_task(failed_result(err)) }
	defer { drop_owned(upstream) }
	future := owner.get().host.begin(NativeRequest{ kind: .rpc, owners: [upstream.client.clone()], rpc: RpcRequest{ kind: .reload, project_id: upstream.project_id, buffer_ids: ids } }) or { return ready_task(failed_result(err)) }
	return schedule(owner, JobData{ kind: .reload_remote, native: [future], push_history: push_history })
}

pub fn deserialize_project_transaction(owner &arc.Arc[bufferstore.StoreCell], wire WireProjectTransaction, push_history bool) Task {
	if store_kind(owner) != .remote {
		owner.get().host.debug('not a remote buffer store')
		return failed_task('not a remote buffer store')
	}
	return schedule(owner, JobData{ kind: .deserialize_transaction, wire_transactions: [wire], push_history: push_history })
}

pub fn handle_create_buffer_for_peer(owner &arc.Arc[bufferstore.StoreCell], message &CreateForPeer, replica_id u32, capability Capability) ! {
	if store_kind(owner) != .remote { return error('not a remote buffer store') }
	completed := assemble_remote_buffer(owner, message, replica_id, capability)!
	defer { drop_owned(completed) }
	if completed.len > 0 { add_buffer(owner, completed[0].clone())! }
}

fn assemble_remote_buffer(owner &arc.Arc[bufferstore.StoreCell], message &CreateForPeer, replica_id u32, capability Capability) ![]arc.Arc[bufferstore.Resource] {
	mut completed := []arc.Arc[bufferstore.Resource]{}
	assemble_remote_into(owner, message, replica_id, capability, mut completed)!
	return completed
}

fn assemble_remote_into(owner &arc.Arc[bufferstore.StoreCell], message &CreateForPeer, replica_id u32, capability Capability, mut completed []arc.Arc[bufferstore.Resource]) ! {
	match message.variant {
		.absent { return error('missing variant') }
		.state {
			id := checked_buffer_id(message.state.id)!
			files := decode_state_file(owner, &message.state) or {
				notify_listeners(owner, id, failed_result(err))
				return
			}
			decoded_state := BufferWireState{ id: message.state.id, wire: message.state.wire.clone() }
			buffer := owner.get().host.buffer_from_proto(&decoded_state, files, replica_id, capability) or { panic('buffer_id was validated above: ${err}') }
			mut guard := owner.get().borrow_mut()
			previous := take_incomplete(mut guard.data, incomplete_index(guard.data, id))
			guard.data.incomplete << BufferEntry{ id: id, buffer: buffer }
			drop_owned(guard)
			drop_owned(previous)
		}
		.chunk {
			id := checked_buffer_id(message.buffer_id)!
			buffer := incomplete_buffer(owner, id) or { return error('received chunk for buffer ${id} without initial state') }
			defer { drop_owned(buffer) }
			operations := decode_operations(&message.operations, &owner.get().host) or {
				remove_incomplete(owner, id)
				notify_listeners(owner, id, failed_result(err))
				return
			}
			owner.get().host.apply_ops(&buffer, operations)
			if message.is_last {
				remove_incomplete(owner, id)
				upstream := upstream_for(owner)!
				retain := owner.get().host.upstream_via_collab(&upstream.client)
				drop_owned(upstream)
				if retain {
					// retain buffers sent by peers to avoid races.
					mut guard := owner.get().borrow_mut()
					mut exists := false
					for i := 0; i < guard.data.shared_with_me.len; i++ {
						if guard.data.shared_with_me[i].get().id == buffer.get().id {
							exists = true
							break
						}
					}
					if !exists { guard.data.shared_with_me << buffer.clone() }
					drop_owned(guard)
				}
				notify_listeners(owner, id, TaskResult{ done: true, buffers: [buffer.clone()] })
				completed << buffer.clone()
			}
		}
	}
}

fn decode_state_file(owner &arc.Arc[bufferstore.StoreCell], state &BufferWireState) ![]arc.Arc[bufferstore.File] {
	mut files := []arc.Arc[bufferstore.File]{}
	if state.files.len > 0 {
		file := &state.files[0]
		worktree := worktree_for(owner, file.worktree_id) or { return error('no worktree found for id ${file.worktree_id}') }
		files << owner.get().host.file_from_proto(file, worktree)!
	}
	return files
}

fn decode_operations(wire &[]WireOperation, host &Host) ![]Operation {
	mut operations := []Operation{}
	for i := 0; i < wire.len; i++ {
		encoded := wire[i].clone()
		operations << host.operation_from_proto(&encoded)!
		drop_owned(encoded)
	}
	return operations
}

fn incomplete_buffer(owner &arc.Arc[bufferstore.StoreCell], id u64) ?arc.Arc[bufferstore.Resource] {
	guard := owner.get().borrow_mut()
	index := incomplete_index(guard.data, id)
	if index < 0 {
		drop_owned(guard)
		return none
	}
	buffer := guard.data.incomplete[index].buffer.clone()
	drop_owned(guard)
	return buffer
}

fn remove_incomplete(owner &arc.Arc[bufferstore.StoreCell], id u64) {
	mut guard := owner.get().borrow_mut()
	previous := take_incomplete(mut guard.data, incomplete_index(guard.data, id))
	drop_owned(guard)
	drop_owned(previous)
}

fn notify_listeners(owner &arc.Arc[bufferstore.StoreCell], id u64, result TaskResult) {
	defer { drop_owned(result) }
	mut guard := owner.get().borrow_mut()
	listeners := take_listeners(mut guard.data, listener_index(guard.data, id))
	drop_owned(guard)
	if entry := listeners {
		for i := 0; i < entry.senders.len; i++ { entry.senders[i].send(result.clone()) }
		drop_owned(entry)
	}
}

pub fn open_buffer(owner &arc.Arc[bufferstore.StoreCell], path ProjectPath) Task {
	if buffer := get_by_path(owner, &path) {
		return ready_task(TaskResult{ done: true, buffers: [buffer] })
	}
	guard := owner.get().borrow_mut()
	index := loading_index(guard.data, &path)
	if index >= 0 {
		shared_task := guard.data.loading[index].task.clone()
		drop_owned(guard)
		return schedule(owner, JobData{ kind: .shared_result, shared_tasks: [shared_task] })
	}
	drop_owned(guard)
	worktree := worktree_for(owner, path.worktree_id) or { return failed_task('no such worktree') }
	load := if store_kind(owner) == .local {
		local_open_buffer(owner, &path, worktree)
	} else {
		remote_open_buffer(owner, &path, worktree)
	}
	wrapper := schedule(owner, JobData{ kind: .open_load, paths: [path.clone()], children: [load] })
	defer { drop_owned(wrapper) }
	task := wrapper.shared()
	{
		mut locked := owner.get().borrow_mut()
		locked.data.loading << LoadingEntry{ path: path, task: task.clone() }
		drop_owned(locked)
	}
	return schedule(owner, JobData{ kind: .shared_result, shared_tasks: [task] })
}

pub fn create_buffer(owner &arc.Arc[bufferstore.StoreCell], languages []arc.Arc[bufferstore.Resource], searchable bool) Task {
	if store_kind(owner) == .local { return local_create_buffer(owner, languages, searchable) }
	return remote_create_buffer(owner, languages, searchable)
}

pub fn save_buffer(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource]) Task {
	if store_kind(owner) == .local { return local_save_buffer(owner, buffer) }
	return save_remote_buffer(owner, buffer, [])
}

pub fn save_buffer_as(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], path ProjectPath) Task {
	if store_kind(owner) == .local { return local_save_buffer_as(owner, buffer, path) }
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	child := save_remote_buffer(owner, buffer, [PathProto{ worktree_id: path.worktree_id, path: path.path.get().value.clone() }])
	return schedule(owner, JobData{ kind: .save_remote_as, children: [child], buffers: [buffer.clone()], old_files: clone_files(&info.files) })
}

pub fn reload_buffers(owner &arc.Arc[bufferstore.StoreCell], active []arc.Arc[bufferstore.Resource], push_history bool) Task {
	if active.len == 0 { return ready_task(TaskResult{ done: true }) }
	if store_kind(owner) == .local { return local_reload_buffers(owner, active, push_history) }
	return remote_reload_buffers(owner, active, push_history)
}
