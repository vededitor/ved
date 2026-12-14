// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

struct FixtureFuture implements Owned {
	id      u64
	request arc.Arc[bufferstore.NativeRequest]
}

struct FixtureBuffer implements Owned {
	native_id u64
	id        u64
	remote    bool
mut:
	text       string
	files      []arc.Arc[bufferstore.File]
	version    Version
	saved      Version
	mtime      ?Timestamp
	ending     LineEnding
	encoding   string = 'UTF-8'
	bom        bool
	capability Capability
	language   string
}

__global (
	f_next                   u64
	f_ids                    []u64
	f_releases               map[u64]int
	f_jobs                   []Job
	f_job_ids                []u64
	f_detached               []Task
	f_specs                  []SubscriptionSpec
	f_spec_ids               []u64
	f_subscriptions          []Resource
	f_futures                []FixtureFuture
	f_buffers                []FixtureBuffer
	f_trees                  []arc.Arc[bufferstore.Resource]
	f_targets                []arc.Weak[bufferstore.StoreCell]
	f_actions                []string
	f_messages               []Message
	f_events                 []Event
	f_not_found              bool
	f_load_error             bool
	f_writable               bool
	f_read_only              bool
	f_setting                LineEndingSetting
	f_collab                 bool
	f_next_remote            u64
	f_rpc_version            Version
	f_snapshot_entries       []Entry
	f_snapshot_id            u64
	f_rpc_fail               bool
	f_send_fail              bool
	f_op_invalid             bool
	f_reload_has_transaction bool
	f_wait_disconnect        bool
	f_cancel_on_poll         bool
)

fn fixture_release(id u64) {
	f_releases[id] = (f_releases[id] or { 0 }) + 1
	mut jobs := []Job{}
	mut ids := []u64{}
	for f_jobs.len > 0 {
		job := f_jobs.pop()
		job_id := f_job_ids.pop()
		if job_id == id {
			drop_owned(job)
		} else {
			jobs << job
			ids << job_id
		}
	}
	for jobs.len > 0 {
		f_jobs << jobs.pop()
		f_job_ids << ids.pop()
	}
	mut specs := []SubscriptionSpec{}
	mut spec_ids := []u64{}
	for f_specs.len > 0 {
		spec := f_specs.pop()
		spec_id := f_spec_ids.pop()
		if spec_id == id {
			drop_owned(spec)
		} else {
			specs << spec
			spec_ids << spec_id
		}
	}
	for specs.len > 0 {
		f_specs << specs.pop()
		f_spec_ids << spec_ids.pop()
	}
	mut futures := []FixtureFuture{}
	for f_futures.len > 0 {
		future := f_futures.pop()
		if future.id == id { drop_owned(future) } else { futures << future }
	}
	for futures.len > 0 { f_futures << futures.pop() }
	mut records := []FixtureBuffer{}
	mut removed_id := u64(0)
	for f_buffers.len > 0 {
		record := f_buffers.pop()
		if record.native_id == id {
			removed_id = record.id
			drop_owned(record)
		} else {
			records << record
		}
	}
	for records.len > 0 { f_buffers << records.pop() }
	if removed_id != 0 {
		for i := 0; i < f_specs.len; i++ {
			if f_specs[i].kind == .buffer_release && f_specs[i].source_id == removed_id {
				target := f_specs[i].target.clone()
				on_buffer_release(&target, removed_id)
				drop_owned(target)
			}
		}
	}
}

fn fixture_resource() Resource {
	f_next++
	f_ids << f_next
	return Resource{ id: f_next, release: fixture_release }
}

fn fixture_arc() arc.Arc[bufferstore.Resource] { return arc.new(fixture_resource()) }

fn fixture_reset() {
	fixture_cleanup()
	f_next = 1000
	f_ids = []u64{}
	f_releases = map[u64]int{}
	f_actions = []string{}
	f_job_ids = []u64{}
	f_spec_ids = []u64{}
	f_not_found = false
	f_load_error = false
	f_writable = true
	f_read_only = false
	f_setting = .detect
	f_collab = true
	f_next_remote = 400
	f_rpc_version = Version{ entries: [VersionEntry{ replica: 2, counter: 7 }] }
	f_snapshot_id = 10
	f_rpc_fail = false
	f_send_fail = false
	f_op_invalid = false
	f_reload_has_transaction = true
	f_wait_disconnect = false
	f_cancel_on_poll = false
}

fn fixture_cleanup() {
	for f_events.len > 0 {
		event := f_events.pop()
		drop_owned(event)
	}
	for f_messages.len > 0 {
		message := f_messages.pop()
		drop_owned(message)
	}
	for f_detached.len > 0 {
		task := f_detached.pop()
		drop_owned(task)
	}
	for f_subscriptions.len > 0 {
		subscription := f_subscriptions.pop()
		drop_owned(subscription)
	}
	for f_jobs.len > 0 {
		job := f_jobs.pop()
		f_job_ids.pop()
		drop_owned(job)
	}
	for f_specs.len > 0 {
		spec := f_specs.pop()
		f_spec_ids.pop()
		drop_owned(spec)
	}
	for f_targets.len > 0 {
		target := f_targets.pop()
		drop_owned(target)
	}
	for f_trees.len > 0 {
		tree := f_trees.pop()
		drop_owned(tree)
	}
	for f_snapshot_entries.len > 0 {
		entry := f_snapshot_entries.pop()
		drop_owned(entry)
	}
}

fn fixture_assert_released() {
	fixture_cleanup()
	for id in f_ids {
		assert (f_releases[id] or { 0 }) == 1, 'native ${id} release count ${(f_releases[id] or { 0 })}, actions ${f_actions}'
	}
	assert f_futures.len == 0
	assert f_buffers.len == 0
}

fn fixture_enqueue(job Job) !Resource {
	resource := fixture_resource()
	f_jobs << job
	f_job_ids << resource.id
	return resource
}

fn fixture_detach(task Task) { f_detached << task }

fn fixture_next_job() ! {
	if f_jobs.len == 0 { return error('fixture has no queued job') }
	f_jobs.reverse_in_place()
	f_job_ids.reverse_in_place()
	job := f_jobs.pop()
	f_job_ids.pop()
	f_jobs.reverse_in_place()
	f_job_ids.reverse_in_place()
	run_job(job)
}

fn fixture_wait() ! {
	if f_wait_disconnect {
		f_wait_disconnect = false
		owner := f_targets[0].upgrade() or { return error('fixture store gone') }
		disconnected_from_host(&owner)
		drop_owned(owner)
		return
	}
	fixture_next_job()!
}

fn fixture_begin(request NativeRequest) !Resource {
	f_actions << 'begin:${request.kind}'
	resource := fixture_resource()
	f_futures << FixtureFuture{ id: resource.id, request: arc.new(request) }
	return resource
}

fn fixture_poll(resource &Resource) !NativePoll {
	mut index := -1
	for i := 0; i < f_futures.len; i++ {
		if f_futures[i].id == resource.id {
			index = i
			break
		}
	}
	assert index >= 0
	request_owner := f_futures[index].request.clone()
	defer { drop_owned(request_owner) }
	request := request_owner.get()
	match request.kind {
		.load_file {
			if f_not_found { return BufferError{ message: 'not found', not_found: true } }
			if f_load_error {
				return BufferError{ message: 'denied details', rpc_code: 19, rpc_internal: false, rpc_name: 'PermissionDenied' }
			}
			file := fixture_file(&request.owners[0], 10, request.paths[0].get().value.clone(), 7, .present)
			return NativePoll{ ready: true, loaded: [LoadedFile{ text: 'loaded', is_writable: f_writable, line_ending: .unix, encoding: 'UTF-16', has_bom: true, file: file }] }
		}
		.write_file {
			return NativePoll{ ready: true, files: [fixture_file(&request.owners[0], 10, request.saves[0].path.get().value.clone(), 8, .present)] }
		}
		.refresh_entries { return NativePoll{ ready: true } }
		.serialize_operations {
			return NativePoll{ ready: true, operations: [
				WireOperation{ wire: [u8(1)] },
				WireOperation{ wire: [u8(2)] },
			] }
		}
		.reload {
			if f_reload_has_transaction {
				return NativePoll{ ready: true, transactions: [Transaction{ id: 77, edit_ids: [
					u64(2),
					3,
				], wire: [u8(77)] }] }
			}
			return NativePoll{ ready: true }
		}
		.wait_version, .wait_edits {
			f_actions << '${request.kind}'
			return NativePoll{ ready: true }
		}
		.rpc {
			if f_rpc_fail { return error('rpc failure') }
			match request.rpc.kind {
				.open_path, .open_new {
					id := f_next_remote
					owner := f_targets[0].upgrade() or { return error('fixture store gone') }
					state := CreateForPeer{ variant: .state, state: BufferWireState{ id: id } }
					handle_create_buffer_for_peer(&owner, &state, 3, .read_write)!
					chunk := CreateForPeer{ variant: .chunk, buffer_id: id, operations: [WireOperation{ wire: [u8(1)] }], is_last: true }
					handle_create_buffer_for_peer(&owner, &chunk, 3, .read_write)!
					drop_owned(owner)
					return NativePoll{ ready: true, response: RpcResponse{ buffer_id: id } }
				}
				.save {
					return NativePoll{ ready: true, response: RpcResponse{ buffer_id: request.rpc.buffer_id, version: f_rpc_version.clone(), mtime: Timestamp{ seconds: 11 } } }
				}
				.reload {
					return NativePoll{ ready: true, response: RpcResponse{ transactions: [WireProjectTransaction{ buffer_ids: request.rpc.buffer_ids.clone(), transactions: [WireTransaction{ wire: [u8(77)] }] }] } }
				}
				.update { return NativePoll{ ready: true } }
			}
		}
	}
}

fn fixture_send(_ &arc.Arc[bufferstore.Resource], message &Message) ! {
	f_messages << message.clone()
	f_actions << 'send:${message.kind}'
	if f_send_fail { return error('send failure') }
}

fn fixture_register(kind HandlerKind) { f_actions << 'register:${kind}' }

fn fixture_find(_ &arc.Arc[bufferstore.Resource], id u64) ?arc.Arc[bufferstore.Resource] {
	if id != 10 || f_trees.len == 0 { return none }
	return f_trees[0].clone()
}

fn fixture_is_local(_ &arc.Arc[bufferstore.Resource]) bool { return true }

fn fixture_snapshot(_ &arc.Arc[bufferstore.Resource]) Snapshot {
	mut entries := []Entry{}
	for i := 0; i < f_snapshot_entries.len; i++ { entries << f_snapshot_entries[i].clone() }
	return Snapshot{ native: fixture_arc(), worktree_id: f_snapshot_id, entries: entries }
}

fn fixture_file(worktree &arc.Arc[bufferstore.Resource], worktree_id u64, path string, entry_id u64, disk DiskKind) arc.Arc[bufferstore.File] {
	return arc.new(File{ worktree: worktree.clone(), worktree_id: worktree_id, path: arc.new(Path{ value: path }), entry_id: if entry_id > 0 {
		?u64(entry_id)
	} else {
		?u64(none)
	}, disk: DiskState{ kind: disk, mtime: if disk == .present {
		?Timestamp(Timestamp{ seconds: 9 })
	} else {
		?Timestamp(none)
	}, size: 6 }, is_local: true })
}

fn fixture_from_file(proto &FileProto, worktree arc.Arc[bufferstore.Resource]) !arc.Arc[bufferstore.File] {
	defer { drop_owned(worktree) }
	if proto.path == 'invalid' { return error('invalid file path') }
	return arc.new(File{ worktree: worktree.clone(), worktree_id: proto.worktree_id, path: arc.new(Path{ value: proto.path.clone() }), entry_id: proto.entry_id, disk: proto.disk, is_local: false, is_private: proto.is_private })
}

fn fixture_file_proto(file &File) FileProto {
	return FileProto{ worktree_id: file.worktree_id, path: file.path.get().value.clone(), entry_id: file.entry_id, disk: file.disk, is_private: file.is_private }
}

fn fixture_full(file &File) string { return '/root/${file.path.get().value}' }

fn fixture_buffer_index(buffer &arc.Arc[bufferstore.Resource]) int {
	for i := 0; i < f_buffers.len; i++ { if f_buffers[i].native_id == buffer.get().id { return i } }
	panic('fixture missing buffer')
}

fn fixture_info(buffer &arc.Arc[bufferstore.Resource]) BufferInfo {
	index := fixture_buffer_index(buffer)
	mut files := []arc.Arc[bufferstore.File]{}
	for i := 0; i < f_buffers[index].files.len; i++ { files << f_buffers[index].files[i].clone() }
	return BufferInfo{ buffer_id: f_buffers[index].id, replica_id: if f_buffers[index].remote {
		u32(3)
	} else {
		u32(0)
	}, remote_replica: f_buffers[index].remote, version: f_buffers[index].version.clone(), saved_version: f_buffers[index].saved.clone(), saved_mtime: f_buffers[index].mtime, line_ending: f_buffers[index].ending, encoding: f_buffers[index].encoding.clone(), has_bom: f_buffers[index].bom, max_row: u32(f_buffers[index].text.count('\n')), text: f_buffers[index].text.clone(), files: files, language_name: if f_buffers[index].language.len > 0 {
		?string(f_buffers[index].language.clone())
	} else {
		?string(none)
	} }
}

fn fixture_make_buffer(id u64, text string, files []arc.Arc[bufferstore.File], remote bool, capability Capability) arc.Arc[bufferstore.Resource] {
	buffer := fixture_arc()
	f_buffers << FixtureBuffer{ native_id: buffer.get().id, id: id, text: text, files: files, remote: remote, capability: capability, version: Version{ entries: [VersionEntry{ replica: 1, counter: 4 }] }, saved: Version{ entries: [VersionEntry{ replica: 1, counter: 2 }] } }
	return buffer
}

fn fixture_from_buffer(state &BufferWireState, files []arc.Arc[bufferstore.File], _ u32, capability Capability) !arc.Arc[bufferstore.Resource] {
	assert state.files.len == 0
	return fixture_make_buffer(state.id, 'remote', files, true, capability)
}

fn fixture_to_buffer(buffer &arc.Arc[bufferstore.Resource]) BufferWireState {
	info := fixture_info(buffer)
	f_actions << 'serialize_state'
	return BufferWireState{ id: info.buffer_id }
}

fn fixture_reserve() Reservation {
	resource := fixture_resource()
	return Reservation{ id: resource.id, resources: [resource] }
}

fn fixture_text(spec &TextBuild) Resource {
	f_actions << 'text:${spec.normalize}:${spec.text}'
	return fixture_resource()
}

fn fixture_build(build BufferBuild) arc.Arc[bufferstore.Resource] {
	result := fixture_make_buffer(build.buffer_id, if build.files[0].get().disk.kind == .new_file {
		''
	} else {
		'loaded'
	}, clone_files(&build.files), false, build.capability)
	drop_owned(build)
	return result
}

fn fixture_local(text &string) arc.Arc[bufferstore.Resource] {
	f_next_remote++
	return fixture_make_buffer(f_next_remote, text.clone(), [], false, .read_write)
}

fn fixture_language(buffer &arc.Arc[bufferstore.Resource], _ &arc.Arc[bufferstore.Resource]) {
	index := fixture_buffer_index(buffer)
	f_buffers[index].language = 'Rust'
	f_actions << 'language'
}

fn fixture_plain() arc.Arc[bufferstore.Resource] { return fixture_arc() }

fn fixture_encoding(buffer &arc.Arc[bufferstore.Resource], encoding &string, bom bool) {
	index := fixture_buffer_index(buffer)
	f_buffers[index].encoding = encoding.clone()
	f_buffers[index].bom = bom
}

fn fixture_capability(buffer &arc.Arc[bufferstore.Resource], capability Capability) {
	index := fixture_buffer_index(buffer)
	f_buffers[index].capability = capability
	f_actions << 'capability:${capability}'
}

fn fixture_ending(buffer &arc.Arc[bufferstore.Resource], ending LineEnding) {
	index := fixture_buffer_index(buffer)
	f_buffers[index].ending = ending
	f_actions << 'ending:${ending}'
}

fn fixture_updated(buffer &arc.Arc[bufferstore.Resource], file arc.Arc[bufferstore.File]) {
	index := fixture_buffer_index(buffer)
	for f_buffers[index].files.len > 0 {
		old := f_buffers[index].files.pop()
		drop_owned(old)
	}
	f_actions << 'file:${file.get().path.get().value}'
	f_buffers[index].files << file
	fixture_dispatch_event(buffer, .file_handle_changed)
}

fn fixture_saved(buffer &arc.Arc[bufferstore.Resource], version &Version, mtime ?Timestamp) {
	index := fixture_buffer_index(buffer)
	f_buffers[index].saved = version.clone()
	f_buffers[index].mtime = mtime
	f_actions << 'saved:${f_buffers[index].id}'
}

fn fixture_reloaded(buffer &arc.Arc[bufferstore.Resource], version &Version, ending LineEnding, mtime ?Timestamp) {
	fixture_saved(buffer, version, mtime)
	fixture_ending(buffer, ending)
	fixture_dispatch_event(buffer, .reloaded)
}

fn fixture_apply(buffer &arc.Arc[bufferstore.Resource], operations []Operation) {
	info := fixture_info(buffer)
	f_actions << 'ops:${info.buffer_id}:${operations.len}'
	drop_owned(operations)
}

fn fixture_give_up(buffer &arc.Arc[bufferstore.Resource]) {
	info := fixture_info(buffer)
	f_actions << 'give_up:${info.buffer_id}'
}

fn fixture_push(_ &arc.Arc[bufferstore.Resource], transaction Transaction) {
	f_actions << 'push:${transaction.id}'
	drop_owned(transaction)
}

fn fixture_finalize(_ &arc.Arc[bufferstore.Resource]) { f_actions << 'finalize' }

fn fixture_forget(_ &arc.Arc[bufferstore.Resource], id u64) { f_actions << 'forget:${id}' }

fn fixture_operation(wire &WireOperation) !Operation {
	if f_op_invalid || wire.wire.len == 0 { return error('invalid operation') }
	return Operation{ wire: wire.wire.clone() }
}

fn fixture_transaction(wire &WireTransaction) !Transaction {
	if wire.wire.len == 0 { return error('invalid transaction') }
	return Transaction{ id: wire.wire[0], edit_ids: [u64(2)], wire: wire.wire.clone() }
}

fn fixture_transaction_proto(transaction &Transaction) WireTransaction {
	return WireTransaction{ wire: transaction.wire.clone() }
}

fn fixture_split(operations &[]WireOperation) [][]WireOperation {
	mut result := [][]WireOperation{}
	if operations.len == 0 { result << []WireOperation{} }
	for i := 0; i < operations.len; i++ { result << [operations[i].clone()] }
	return result
}

fn fixture_setting(query &LineEndingQuery) LineEndingSetting {
	f_actions << 'setting:${query.locations.len}:${query.language_name or { '' }}'
	return f_setting
}

fn fixture_read_only(query &ReadOnlyQuery) bool {
	f_actions << 'readonly:${query.absolute}:${query.path}'
	return f_read_only
}

fn fixture_collab(_ &arc.Arc[bufferstore.Resource]) bool { return f_collab }

fn fixture_subscribe(spec SubscriptionSpec) Resource {
	resource := fixture_resource()
	f_specs << spec
	f_spec_ids << resource.id
	return resource
}

fn fixture_detach_subscription(subscription Resource) { f_subscriptions << subscription }

fn fixture_emit(_ u64, event Event) {
	f_actions << 'event:${event.kind}:${event.buffer_id}'
	f_events << event
	consumed := f_events.pop()
	drop_owned(consumed)
}

fn fixture_log(message &string) { f_actions << 'log:${*message}' }

fn fixture_debug(message &string) { f_actions << 'debug:${*message}' }

fn fixture_dispatch_event(buffer &arc.Arc[bufferstore.Resource], event BufferEvent) {
	for i := 0; i < f_specs.len; i++ {
		if f_specs[i].kind == .buffer_events && f_specs[i].source_id == buffer.get().id {
			target := f_specs[i].target.clone()
			if owner := target.upgrade() {
				on_buffer_event(&owner, buffer, event)
				drop_owned(owner)
			}
			drop_owned(target)
		}
	}
}

fn fixture_host() Host {
	return Host{ enqueue: fixture_enqueue, detach: fixture_detach, wait_io: fixture_wait, begin: fixture_begin, poll: fixture_poll, send: fixture_send, register_handler: fixture_register, find_worktree: fixture_find, worktree_is_local: fixture_is_local, worktree_snapshot: fixture_snapshot, file_from_proto: fixture_from_file, file_to_proto: fixture_file_proto, file_full_path: fixture_full, buffer_info: fixture_info, buffer_from_proto: fixture_from_buffer, buffer_to_proto: fixture_to_buffer, reserve_buffer: fixture_reserve, text_buffer: fixture_text, build_buffer: fixture_build, local_buffer: fixture_local, set_language: fixture_language, plain_text: fixture_plain, set_encoding: fixture_encoding, set_capability: fixture_capability, set_line_ending: fixture_ending, file_updated: fixture_updated, did_save: fixture_saved, did_reload: fixture_reloaded, apply_ops: fixture_apply, give_up_waiting: fixture_give_up, push_transaction: fixture_push, finalize_transaction: fixture_finalize, forget_transaction: fixture_forget, operation_from_proto: fixture_operation, transaction_from_proto: fixture_transaction, transaction_to_proto: fixture_transaction_proto, split_operations: fixture_split, line_ending_setting: fixture_setting, path_read_only: fixture_read_only, upstream_via_collab: fixture_collab, subscribe: fixture_subscribe, detach_subscription: fixture_detach_subscription, emit: fixture_emit, log: fixture_log, debug_panic: fixture_debug }
}

fn fixture_store(kind StoreKind) arc.Arc[bufferstore.StoreCell] {
	f_trees << fixture_arc()
	owner := if kind == .local {
		local(42, fixture_arc(), fixture_host())
	} else {
		remote(42, fixture_arc(), fixture_arc(), 99, fixture_host())
	}
	f_targets << owner.downgrade()
	return owner
}

fn await_ok(task &Task) TaskResult {
	host := fixture_host()
	return task.await_result(&host) or { panic(err) }
}

fn assert_task_error(task &Task, expected string) {
	host := fixture_host()
	if _ := task.await_result(&host) {
		assert false
	} else {
		assert err.msg().contains(expected), err.msg()
	}
}

fn test_local_load_dedup_readonly_and_owner_lifetime() {
	fixture_reset()
	local_load_scope()
	fixture_assert_released()
}

fn local_load_scope() {
	owner := fixture_store(.local)
	weak := owner.downgrade()
	f_read_only = true
	first := open_buffer(&owner, project_path(10, 'a.rs'))
	second := open_buffer(&owner, project_path(10, 'a.rs'))
	snapshot := view(&owner)
	assert snapshot.loading_count() == 1
	assert snapshot.loading_path(0) or { panic('no path') }.path.get().value == 'a.rs'
	drop_owned(snapshot)
	result := await_ok(&first)
	again := await_ok(&second)
	assert result.buffers[0].get().id == again.buffers[0].get().id
	info := fixture_info(&result.buffers[0])
	assert info.encoding == 'UTF-16' && info.has_bom
	assert f_buffers[fixture_buffer_index(&result.buffers[0])].capability == .read
	assert f_actions.filter(it == 'begin:load_file').len == 1
	assert 'readonly:false:a.rs' in f_actions
	drop_owned(info)
	drop_owned(again)
	drop_owned(result)
	drop_owned(second)
	drop_owned(first)
	drop_owned(owner)
	assert weak.upgrade() == none
	drop_owned(weak)
}

fn test_missing_file_initial_ending_save_as_order_and_version_snapshot() {
	fixture_reset()
	save_scope()
	fixture_assert_released()
}

fn save_scope() {
	owner := fixture_store(.local)
	shared(&owner, fixture_arc(), 88)
	f_not_found = true
	f_setting = .enforce_crlf
	load := open_buffer(&owner, project_path(10, ''))
	result := await_ok(&load)
	buffer := result.buffers[0].clone()
	initial := fixture_info(&buffer)
	assert initial.line_ending == .windows && initial.files[0].get().disk.kind == .new_file
	assert 'readonly:true:/root/' in f_actions
	drop_owned(initial)
	save := save_buffer_as(&owner, &buffer, project_path(10, 'saved.rs'))
	index := fixture_buffer_index(&buffer)
	f_buffers[index].version = Version{ entries: [VersionEntry{ replica: 1, counter: 99 }] }
	saved := await_ok(&save)
	after := fixture_info(&buffer)
	assert after.saved_version.entries[0].counter == 4
	assert after.files[0].get().path.get().value == 'saved.rs'
	file_at := f_actions.index('file:saved.rs')
	event_at := f_actions.index('event:buffer_changed_file_path:${after.buffer_id}')
	save_at := f_actions.index('saved:${after.buffer_id}')
	assert file_at < event_at && event_at < save_at
	assert f_messages.len == 2 && f_messages[0].kind == .update_file && f_messages[1].kind == .saved
	assert fixture_path(&owner, '') == none
	drop_owned(after)
	drop_owned(saved)
	drop_owned(save)
	drop_owned(buffer)
	drop_owned(result)
	drop_owned(load)
	drop_owned(owner)
}

fn test_load_errors_retry_and_shared_caller_cancellation() {
	fixture_reset()
	load_error_scope()
	fixture_assert_released()
}

fn load_error_scope() {
	owner := fixture_store(.local)
	f_load_error = true
	failed := open_buffer(&owner, project_path(10, 'denied'))
	assert_task_error(&failed, 'PermissionDenied')
	snapshot := view(&owner)
	assert snapshot.loading_count() == 0
	drop_owned(snapshot)
	drop_owned(failed)
	f_load_error = false
	cancelled := open_buffer(&owner, project_path(10, 'retry'))
	survivor := open_buffer(&owner, project_path(10, 'retry'))
	drop_owned(cancelled)
	completed := await_ok(&survivor)
	assert completed.buffers.len == 1
	drop_owned(completed)
	drop_owned(survivor)
	drop_owned(owner)
}

fn test_remote_chunks_listener_errors_and_disconnect() {
	fixture_reset()
	assembly_scope()
	fixture_assert_released()
}

fn assembly_scope() {
	owner := fixture_store(.remote)
	f_collab = false
	invalid_wait := wait_for_remote_buffer(&owner, 50)
	invalid_state := CreateForPeer{ variant: .state, state: BufferWireState{ id: 50, files: [FileProto{ worktree_id: 999, path: 'x' }] } }
	handle_create_buffer_for_peer(&owner, &invalid_state, 3, .read_write) or { panic(err) }
	assert_task_error(&invalid_wait, 'no worktree found')
	drop_owned(invalid_wait)
	waiter := wait_for_remote_buffer(&owner, 51)
	state := CreateForPeer{ variant: .state, state: BufferWireState{ id: 51, files: [FileProto{ worktree_id: 10, path: 'remote.rs', entry_id: 7, disk: DiskState{ kind: .present } }] } }
	handle_create_buffer_for_peer(&owner, &state, 3, .read_write) or { panic(err) }
	assert get(&owner, 51) == none
	assert incomplete_buffer_ids(&owner) == [u64(51)]
	handle_buffer_saved(&owner, &Message{ buffer_id: 51, version: Version{ entries: [VersionEntry{ replica: 5, counter: 6 }] }, mtime: Timestamp{ seconds: 9 } }) or { panic(err) }
	chunk := CreateForPeer{ variant: .chunk, buffer_id: 51, operations: [WireOperation{ wire: [u8(1)] }], is_last: true }
	handle_create_buffer_for_peer(&owner, &chunk, 3, .read_write) or { panic(err) }
	result := await_ok(&waiter)
	assert result.buffers.len == 1 && incomplete_buffer_ids(&owner).len == 0
	info := fixture_info(&result.buffers[0])
	assert info.saved_version.entries[0].counter == 6
	drop_owned(info)
	add_buffer(&owner, result.buffers[0].clone()) or { panic(err) }
	assert f_actions.filter(it == 'event:buffer_added:51').len == 1
	drop_owned(result)
	drop_owned(waiter)
	assert get(&owner, 51) == none
	pending := wait_for_remote_buffer(&owner, 52)
	f_wait_disconnect = true
	assert_task_error(&pending, 'oneshot sender dropped')
	drop_owned(pending)
	drop_owned(owner)
}

fn test_pending_operations_invalid_chunks_and_remote_creation() {
	fixture_reset()
	pending_scope()
	fixture_assert_released()
}

fn pending_scope() {
	owner := fixture_store(.remote)
	handle_update_buffer(&owner, &RpcRequest{ buffer_id: 60, operations: [WireOperation{ wire: [u8(1)] }] }) or { panic(err) }
	buffer := fixture_make_buffer(60, 'x', [], true, .read_write)
	add_buffer(&owner, buffer.clone()) or { panic(err) }
	assert 'ops:60:1' in f_actions
	pending := wait_for_remote_buffer(&owner, 61)
	handle_create_buffer_for_peer(&owner, &CreateForPeer{ variant: .state, state: BufferWireState{ id: 61 } }, 3, .read_write) or { panic(err) }
	f_op_invalid = true
	handle_create_buffer_for_peer(&owner, &CreateForPeer{ variant: .chunk, buffer_id: 61, operations: [WireOperation{ wire: [u8(1)] }], is_last: true }, 3, .read_write) or { panic(err) }
	assert_task_error(&pending, 'invalid operation')
	assert incomplete_buffer_ids(&owner).len == 0
	f_op_invalid = false
	language := fixture_arc()
	created := create_buffer(&owner, [language.clone()], false)
	assert f_actions.last() == 'begin:rpc'
	result := await_ok(&created)
	info := fixture_info(&result.buffers[0])
	assert !is_searchable(&owner, info.buffer_id) && is_shared(&owner, info.buffer_id)
	assert info.language_name or { '' } == 'Rust'
	drop_owned(info)
	drop_owned(result)
	drop_owned(created)
	drop_owned(language)
	drop_owned(pending)
	drop_owned(buffer)
	drop_owned(owner)
}

fn test_peer_transfer_order_reuse_close_and_cancelled_sender() {
	fixture_reset()
	share_scope()
	fixture_assert_released()
	fixture_reset()
	cancelled_share_scope()
	fixture_assert_released()
}

fn share_scope() {
	owner := fixture_store(.local)
	buffer := create_local_buffer(&owner, 'text', [], true)
	shared(&owner, fixture_arc(), 90)
	transfer := create_buffer_for_peer(&owner, &buffer, 7)
	result := await_ok(&transfer)
	assert f_messages.len == 3
	assert f_messages[0].create.variant == .state
	assert !f_messages[1].create.is_last && f_messages[2].create.is_last
	assert f_actions.index('begin:serialize_operations') < f_actions.index('serialize_state')
	duplicate := create_buffer_for_peer(&owner, &buffer, 7)
	duplicate_result := await_ok(&duplicate)
	assert f_messages.len == 3
	id := buffer_remote_id(&buffer, &owner.get().host)
	register_shared_lsp_handle(&owner, 7, id, fixture_arc())
	assert is_shared(&owner, id)
	handle_close_buffer(&owner, &Envelope{ sender_id: 7, request: RpcRequest{ buffer_id: id } }) or { panic(err) }
	assert !has_shared_buffers(&owner)
	drop_owned(duplicate_result)
	drop_owned(duplicate)
	drop_owned(result)
	drop_owned(transfer)
	drop_owned(buffer)
	drop_owned(owner)
}

fn cancelled_share_scope() {
	owner := fixture_store(.local)
	buffer := create_local_buffer(&owner, 'text', [], true)
	shared(&owner, fixture_arc(), 90)
	receiver := create_buffer_for_peer(&owner, &buffer, 7)
	weak := owner.downgrade()
	drop_owned(owner)
	assert weak.upgrade() == none
	assert_task_error(&receiver, 'oneshot sender dropped')
	drop_owned(receiver)
	drop_owned(buffer)
	drop_owned(weak)
}

fn test_search_channel_done_receiver_close_and_search_cancellation() {
	fixture_reset()
	search_scope()
	fixture_assert_released()
}

fn search_scope() {
	owner := fixture_store(.local)
	mut registration := register_project_search_result_handle(&owner)
	receiver := take_search_receiver(mut registration)
	matches := handle_find_search_candidates_chunk(&owner, &SearchChunk{ handle: registration.handle, variant: .matches, buffer_ids: [
		u64(1),
		0,
		2,
	] })
	sent := await_ok(&matches)
	chunk := receiver.poll()
	assert chunk.ids == [u64(1), 2] && !chunk.closed
	done := handle_find_search_candidates_chunk(&owner, &SearchChunk{ handle: registration.handle, variant: .done })
	finished := await_ok(&done)
	drop_owned(matches)
	assert receiver.poll().closed
	task_resource := fixture_resource()
	task_id := task_resource.id
	register_ongoing_project_search(&owner, 5, 8, task_resource)
	handle_find_search_candidates_cancel(&owner, 99, 5, 8)
	assert f_releases[task_id] == 1
	mut abandoned := register_project_search_result_handle(&owner)
	closed_receiver := take_search_receiver(mut abandoned)
	drop_owned(closed_receiver)
	discarded := handle_find_search_candidates_chunk(&owner, &SearchChunk{ handle: abandoned.handle, variant: .matches, buffer_ids: [u64(3)] })
	discarded_result := await_ok(&discarded)
	snapshot := owner.get().borrow_mut()
	assert snapshot.data.search_chunks.len == 0
	drop_owned(snapshot)
	drop_owned(discarded_result)
	drop_owned(discarded)
	drop_owned(finished)
	drop_owned(done)
	drop_owned(sent)
	drop_owned(receiver)
	drop_owned(owner)
}

fn test_local_rename_nearest_unloaded_ancestor_and_project_transaction_equality() {
	fixture_reset()
	rename_scope()
	fixture_assert_released()
}

fn rename_scope() {
	owner := fixture_store(.local)
	load := open_buffer(&owner, project_path(10, 'a.rs'))
	result := await_ok(&load)
	worktree := f_trees[0].clone()
	snapshot := Snapshot{ native: fixture_arc(), worktree_id: 10, entries: [Entry{ id: 7, path: arc.new(Path{ value: 'b.rs' }), mtime: Timestamp{ seconds: 10 }, size: 30, is_private: true }] }
	changed_path := arc.new(Path{ value: 'a.rs' })
	local_worktree_entry_changed(&owner, 7, &changed_path, &worktree, &snapshot)
	drop_owned(changed_path)
	assert fixture_path(&owner, 'a.rs') == none
	moved := fixture_path(&owner, 'b.rs') or { panic('renamed buffer missing') }
	assert moved.get().id == result.buffers[0].get().id
	nearest := Snapshot{ native: fixture_arc(), worktree_id: 10, entries: [
		Entry{ id: 1, path: arc.new(Path{ value: '' }), kind: .unloaded_dir },
		Entry{ id: 2, path: arc.new(Path{ value: 'a' }), kind: .directory },
	] }
	assert !unloaded_ancestor_hides_path(&nearest, &Path{ value: 'a/b' })
	assert unloaded_ancestor_hides_path(&nearest, &Path{ value: 'other/b' })
	left := ProjectTransaction{ entries: [TransactionEntry{ buffer: moved.clone(), transaction: Transaction{ id: 7, wire: [u8(1)] } }] }
	equal := ProjectTransaction{ entries: [TransactionEntry{ buffer: moved.clone(), transaction: Transaction{ id: 7, wire: [u8(2)] } }] }
	different := ProjectTransaction{ entries: [TransactionEntry{ buffer: moved.clone(), transaction: Transaction{ id: 8 } }] }
	assert left.equals(&equal) && !left.equals(&different)
	drop_owned(different)
	drop_owned(equal)
	drop_owned(left)
	drop_owned(nearest)
	drop_owned(moved)
	drop_owned(snapshot)
	drop_owned(worktree)
	drop_owned(result)
	drop_owned(load)
	drop_owned(owner)
}

fn fixture_path(owner &arc.Arc[bufferstore.StoreCell], text string) ?arc.Arc[bufferstore.Resource] {
	location := project_path(10, text)
	defer { drop_owned(location) }
	return get_by_path(owner, &location)
}

fn test_transactions_synchronization_and_save_request_routing() {
	fixture_reset()
	transaction_scope()
	fixture_assert_released()
}

fn transaction_scope() {
	owner := fixture_store(.remote)
	buffer := fixture_make_buffer(85, 'text', [], true, .read_write)
	second := fixture_make_buffer(86, 'text', [], true, .read_write)
	add_buffer(&owner, buffer.clone()) or { panic(err) }
	add_buffer(&owner, second.clone()) or { panic(err) }
	decoded := deserialize_project_transaction(&owner, WireProjectTransaction{ buffer_ids: [
		u64(85),
		85,
		86,
	], transactions: [WireTransaction{ wire: [u8(77)] }, WireTransaction{ wire: [u8(78)] }] }, true)
	transaction := await_ok(&decoded)
	assert transaction.transaction.entries.len == 1
	assert transaction.transaction.entries[0].transaction.id == 78
	assert 'push:78' in f_actions && 'finalize' in f_actions
	assert f_actions.filter(it == 'wait_edits').len == 1
	malformed := deserialize_project_transaction(&owner, WireProjectTransaction{ buffer_ids: [u64(86)], transactions: [WireTransaction{}] }, false)
	assert_task_error(&malformed, 'invalid transaction')
	client := fixture_arc()
	sync_versions := handle_synchronize_buffers(&owner, &Envelope{ original_sender_id: 7, request: RpcRequest{ project_id: 99 }, buffer_versions: [
		BufferVersion{ id: 85, version: Version{ entries: [VersionEntry{ replica: 1, counter: 1 }] } },
		BufferVersion{ id: 999 },
	] }, &client) or { panic(err) }
	assert sync_versions.len == 1 && sync_versions[0].version.entries[0].counter == 4
	assert f_messages.last().kind == .reloaded && f_messages.last().version.entries[0].counter == 2
	for f_jobs.len > 0 { fixture_next_job() or { panic(err) } }
	assert f_actions.filter(it == 'begin:rpc').len == 2
	shared(&owner, client.clone(), 111)
	save := handle_save_buffer(&owner, &Envelope{ request: RpcRequest{ buffer_id: 85, version: Version{ entries: [VersionEntry{ replica: 1, counter: 4 }] }, new_path: [PathProto{ worktree_id: 10, path: 'invalid\x00path' }] } })
	saved := await_ok(&save)
	assert saved.response.project_id == 111 && saved.response.buffer_id == 85
	assert saved.response.version.entries[0].counter == 7
	assert f_actions.index('wait_version') < f_actions.index('saved:85')
	if _ := handle_buffer_reloaded(&owner, &Message{ buffer_id: 85, line_ending: 99 }) {
		assert false
	} else {
		assert err.msg() == 'missing line ending'
	}
	handle_buffer_saved(&owner, &Message{ buffer_id: 900, version: Version{ entries: [VersionEntry{ replica: 9, counter: 10 }] } }) or { panic(err) }
	assert f_messages.last().project_id == 111 && f_messages.last().buffer_id == 900
	forget_shared_buffers_for(&owner, 7)
	assert !has_shared_buffers(&owner)
	drop_owned(saved)
	drop_owned(save)
	drop_owned(client)
	drop_owned(malformed)
	drop_owned(transaction)
	drop_owned(decoded)
	drop_owned(second)
	drop_owned(buffer)
	drop_owned(owner)
}
