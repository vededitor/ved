// SPDX-License-Identifier: GPL-3.0-or-later
module projectcore

pub fn (project &Project) buffer_for_id(id u64) ?Buffer {
	reply := project.call(.buffer, .get, NativeRequest{ id: id }) or { panic(err.msg()) }
	return if reply.buffer.len > 0 { reply.buffer[0].clone() } else { none }
}

pub fn (project &Project) get_open_buffer(path &ProjectPath) ?Buffer {
	reply := project.call(.buffer, .get_by_path, NativeRequest{ path: path.clone() }) or { panic(err.msg()) }
	return if reply.buffer.len > 0 { reply.buffer[0].clone() } else { none }
}

fn require_buffer(reply &NativeReply) !Buffer {
	if reply.buffer.len == 0 { return error('buffer store returned no buffer') }
	return reply.buffer[0].clone()
}

pub fn (project &Project) create_buffer(language []Native, project_searchable bool) !Buffer {
	reply := project.call(.buffer, .create_buffer, NativeRequest{ handles: language, flag: project_searchable })!
	return require_buffer(&reply)
}

pub fn (project &Project) create_local_buffer(text &string, language []Native, project_searchable bool) !Buffer {
	if project.is_remote() { panic('called create_local_buffer on a remote project') }
	reply := project.call(.buffer, .create_local_buffer, NativeRequest{ text: text.clone(), handles: language, flag: project_searchable })!
	return require_buffer(&reply)
}

pub fn (project &Project) open_buffer(path &ProjectPath) !Buffer {
	if project.is_disconnected() { return error('Disconnected') }
	reply := project.call(.buffer, .open_buffer, NativeRequest{ path: path.clone() })!
	return require_buffer(&reply)
}

pub fn (project &Project) open_path(path ProjectPath) !(Number, Buffer) {
	buffer := project.open_buffer(&path)!
	return buffer.entry_id(), buffer
}

pub fn (project &Project) open_local_buffer(path &string) !Buffer {
	tree, relative := project.find_or_create_worktree(path, false)!
	return project.open_buffer(&ProjectPath{ worktree_id: tree.id, path: relative })
}

pub fn (project &Project) open_buffer_by_id(id u64) !Buffer {
	if buffer := project.buffer_for_id(id) { return buffer }
	if project.is_local() || project.is_via_remote_server() {
		return error('buffer ${id} does not exist')
	}
	remote := project.remote_id()
	if remote.present {
		reply := project.call(.client, .open_buffer_by_id, NativeRequest{ id: remote.value, id2: id })!
		if reply.id == 0 { return error('invalid buffer id') }
		waiting := project.call(.buffer, .wait_for_remote_buffer, NativeRequest{ id: reply.id })!
		return require_buffer(&waiting)
	}
	return error('cannot open buffer while disconnected')
}

pub fn (project &Project) register_buffer_with_language_servers(buffer &Buffer) !Native {
	reply := project.call(.lsp, .register_buffer_with_language_servers, NativeRequest{ buffer: buffer.clone(), ids: []u64{} })!
	return project.host_api.native(reply.id)
}

pub fn (project &Project) open_unstaged_diff(buffer Buffer) !NativeReply {
	if project.is_disconnected() { return error('Disconnected') }
	return project.call(.git, .open_unstaged_diff, NativeRequest{ buffer: buffer })
}

// project.rs adapted L3414:C123
// Opens the staged (HEAD-vs-index) diff for the given buffer, along with
// end project.rs adapted L3414:C123
// project.rs adapted L3415:C124
// the index text buffer that is the diff's main buffer.
// end project.rs adapted L3415:C124
pub fn (project &Project) open_staged_diff(buffer Buffer) !NativeReply {
	if project.is_disconnected() { return error('Disconnected') }
	return project.call(.git, .open_staged_diff, NativeRequest{ buffer: buffer })
}

pub fn (project &Project) open_uncommitted_diff(buffer Buffer) !NativeReply {
	if project.is_disconnected() { return error('Disconnected') }
	return project.call(.git, .open_uncommitted_diff, NativeRequest{ buffer: buffer })
}

// project.rs adapted L3443:C125
// Stages the worktree changes covered by `worktree_ranges` (in the worktree
// end project.rs adapted L3443:C125
// project.rs adapted L3444:C126
// buffer's coordinates), acting on the given unstaged diff. Used by both the
// end project.rs adapted L3444:C126
// project.rs adapted L3445:C127
// unstaged-changes view and the uncommitted (gutter) controls.
// end project.rs adapted L3445:C127
pub fn (project &Project) stage_hunks(buffer Buffer, diff Native, ranges []Span) ! {
	if project.is_disconnected() { return error('Disconnected') }
	project.call(.git, .stage_hunks, NativeRequest{ buffer: buffer, handles: [diff], ranges: ranges })!
}

// project.rs adapted L3461:C128
// Unstages the worktree changes covered by `worktree_ranges` (in the worktree
// end project.rs adapted L3461:C128
// project.rs adapted L3462:C129
// buffer's coordinates), acting on the given uncommitted diff. Used by the
// end project.rs adapted L3462:C129
// project.rs adapted L3463:C130
// uncommitted (gutter) controls.
// end project.rs adapted L3463:C130
pub fn (project &Project) unstage_uncommitted_hunks(buffer Buffer, diff Native, ranges []Span) ! {
	if project.is_disconnected() { return error('Disconnected') }
	project.call(.git, .unstage_uncommitted_hunks, NativeRequest{ buffer: buffer, handles: [diff], ranges: ranges })!
}

// project.rs adapted L3479:C131
// Unstages the staged changes covered by `index_ranges` (in the index
// end project.rs adapted L3479:C131
// project.rs adapted L3480:C132
// buffer's coordinates), acting on the given staged diff. Used by the
// end project.rs adapted L3480:C132
// project.rs adapted L3481:C133
// staged-changes view.
// end project.rs adapted L3481:C133
pub fn (project &Project) unstage_staged_hunks(diff Native, ranges []Span) ! {
	if project.is_disconnected() { return error('Disconnected') }
	project.call(.git, .unstage_staged_hunks, NativeRequest{ handles: [diff], ranges: ranges })!
}

pub fn (project &Project) save_buffers(buffers []Buffer) ! {
	mut tasks := []Native{}
	for buffer in buffers {
		reply := project.call(.buffer, .begin_save_buffer, NativeRequest{ buffer: buffer.clone() })!
		tasks << project.host_api.native(reply.id)
	}
	project.call(.project, .try_join_all, NativeRequest{ handles: tasks })!
}

pub fn (mut project Project) register_buffer(buffer &Buffer) ! {
	for native in buffer.native { project.retained_models.retain_buffer(&native) }
	project.request_buffer_diff_recalculation(buffer)!
	project.call(.buffer, .subscribe_buffer_events, NativeRequest{ buffer: buffer.clone(), handles: project.dependencies([.project]) })!
}

// project.rs adapted L3595:C134
// Check if metadata already exists (e.g., for remote images)
// end project.rs adapted L3595:C134
pub fn (project &Project) open_image(path ProjectPath) !NativeReply {
	if project.is_disconnected() { return error('Disconnected') }
	image := project.call(.image, .open_image, NativeRequest{ path: path })!
	if !image.flag {
		metadata := project.call(.image, .load_image_metadata, NativeRequest{ id: image.id, handles: project.dependencies([.project]) })!
		project.call(.image, .set_image_metadata, NativeRequest{ id: image.id, payload: metadata.payload.clone() })!
		project.call(.image, .emit_metadata_updated, NativeRequest{ id: image.id })!
	}
	return image
}

pub fn (mut project Project) enqueue_buffer_ordered_message(message BufferOrderedMessage) ! {
	project.ordered_messages << message
	project.call(.project, .wake_ordered_messages, NativeRequest{})!
}

pub fn (mut project Project) flush_operations(mut operations map[u64][]Operation, is_local bool) ! {
	pending := operations.clone()
	operations.clear()
	for id, values in pending {
		remote := project.remote_id()
		if !remote.present { continue }
		project.call(.client, .update_buffer, NativeRequest{ id: remote.value, id2: id, operations: values.clone() }) or {
			if !is_local {
				project.needs_resync_with_host = true
				break
			}
			continue
		}
	}
}

// The native executor invokes this pump for ready messages. Operations remain
// ordered relative to language-server updates; a batch never exceeds 128 items.
// project.rs adapted L299:C008
// Message ordered with respect to buffer operations
// end project.rs adapted L299:C008
// project.rs adapted L316:C009
// Single-player mode.
// end project.rs adapted L316:C009
// project.rs adapted L318:C010
// Multi-player mode but still a local project.
// end project.rs adapted L318:C010
// project.rs adapted L320:C011
// Multi-player mode but working on a remote project.
// end project.rs adapted L320:C011
// project.rs adapted L330:C012
// A link to display in a toast notification, useful to point to documentation.
// end project.rs adapted L330:C012
pub fn (mut project Project) send_buffer_ordered_messages() ! {
	mut operations := map[u64][]Operation{}
	for project.ordered_messages.len > 0 {
		count := if project.ordered_messages.len > 128 { 128 } else { project.ordered_messages.len }
		changes := project.ordered_messages[..count].clone()
		project.ordered_messages.delete_many(0, count)
		local := project.is_local()
		for change in changes {
			match change.kind {
				.operation {
					if project.needs_resync_with_host { continue }
					mut items := operations[change.buffer_id].clone()
					items << change.operation.clone()
					operations[change.buffer_id] = items
				}
				.resync {
					operations.clear()
					project.synchronize_remote_buffers() or { continue }
					project.needs_resync_with_host = false
				}
				.language_server_update {
					project.flush_operations(mut operations, local)!
					remote := project.remote_id()
					if remote.present {
						project.call(.client, .update_language_server, NativeRequest{ id: remote.value, id2: change.language_server_id, flag: change.name.present, text: change.name.value.clone(), payload: change.message.clone() }) or { project.log(err.msg()) }
					}
				}
			}
		}
		project.flush_operations(mut operations, local)!
	}
}

pub fn (mut project Project) request_buffer_diff_recalculation(buffer &Buffer) ! {
	if buffer.id !in project.diff_buffer_ids {
		for native in buffer.native { project.buffers_needing_diff << native.downgrade() }
		project.diff_buffer_ids << buffer.id
	}
	first := project.diff_buffer_ids.len == 1
	settings := project.call(.settings, .gutter_debounce, NativeRequest{})!
	if settings.number == 0 {
		if first {
			project.call(.project, .defer_diff_recalculation, NativeRequest{ handles: project.dependencies([.project]) })!
		}
		return
	}
	delay := if settings.number < 50 { 50 } else { settings.number }
	project.call(.project, .debounce_diff_recalculation, NativeRequest{ number: delay, handles: project.dependencies([.project]) })!
}

pub fn (mut project Project) recalculate_buffer_diffs() ! {
	for {
		mut buffers := []Native{}
		for weak in project.buffers_needing_diff {
			if buffer := weak.upgrade() { buffers << buffer }
		}
		project.buffers_needing_diff.clear()
		project.diff_buffer_ids.clear()
		if buffers.len == 0 { break }
		project.call(.git, .recalculate_buffer_diffs, NativeRequest{ handles: buffers })!
	}
}

pub fn (project &Project) set_language_for_buffer(buffer &Buffer, language Native) ! {
	project.call(.buffer, .set_content_language_detection_enabled, NativeRequest{ id: buffer.id, flag: false })!
	project.call(.lsp, .set_language_for_buffer, NativeRequest{ buffer: buffer.clone(), handles: [language] })!
}

pub fn (project &Project) retain_remotely_created_models() !RemotelyCreatedModelGuard {
	return Project.retain_remotely_created_models_impl(&project.retained_models, project)
}

pub fn Project.retain_remotely_created_models_impl(models &Models, project &Project) !RemotelyCreatedModelGuard {
	mut buffers := []Native{}
	mut worktrees := []Native{}
	if models.retained_count() == 0 {
		for buffer in project.opened_buffers()! {
			for native in buffer.native { buffers << native.clone() }
		}
		for worktree in project.worktrees() {
			for native in worktree.native { worktrees << native.clone() }
		}
	}
	return models.retain(buffers, worktrees)
}

// project.rs adapted L6606:C216
// Any incomplete buffers have open requests waiting. Request that the host sends
// end project.rs adapted L6606:C216
// project.rs adapted L6607:C217
// creates these buffers for us again to unblock any waiting futures.
// end project.rs adapted L6607:C217
pub fn (mut project Project) synchronize_remote_buffers() ! {
	if project.client_state.kind != .collab {
		return error("can't synchronize remote buffers on a local project")
	}
	if project.client_state.sharing_has_stopped {
		return error("can't synchronize remote buffers on a readonly project")
	}
	project_id := project.client_state.remote_id
	versions := project.call(.buffer, .buffer_version_info, NativeRequest{})!
	response := project.call(.client, .synchronize_buffers, NativeRequest{ id: project_id, versions: versions.versions.clone() })!
	results := chan BufferSyncResult{cap: response.versions.len}
	for index, info in response.versions {
		if info.id == 0 {
			results <- BufferSyncResult{ index: index, outcome: TaskOutcome{ error_text: 'invalid buffer id' } }
			continue
		}
		if buffer := project.buffer_for_id(info.id) {
			// Each worker owns its buffer and client leases. Buffers progress in
			// parallel, while a worker awaits one chunk before sending its successor.
			spawn run_buffer_operations(project.host_api.clone(), project.dependencies([.buffer]), project.dependencies([.client]), project_id, buffer, info.version.clone(), results, index)
		} else {
			results <- BufferSyncResult{ index: index, outcome: TaskOutcome{} }
		}
	}
	// Incomplete open requests must be reissued before awaiting all update jobs.
	for id in versions.ids {
		project.call(.client, .detach_open_buffer_by_id, NativeRequest{ id: project_id, id2: id }) or {}
	}
	mut failure := ''
	mut failed_index := response.versions.len
	for _ in 0 .. response.versions.len {
		result := <-results
		if result.index < failed_index && result.outcome.error_text.len > 0 {
			failed_index = result.index
			failure = result.outcome.error_text.clone()
		}
	}
	results.close()
	if failure.len > 0 { return error(failure) }
}

struct BufferSyncResult implements Owned {
	index   int
	outcome TaskOutcome
}

fn run_buffer_operations(host Host, buffer_store []Native, client []Native, project_id u64, buffer Buffer, version string, results chan BufferSyncResult, index int) {
	outcome := send_buffer_operations(host, buffer_store, client, project_id, buffer, version)
	results <- BufferSyncResult{ index: index, outcome: outcome }
}

fn send_buffer_operations(host Host, buffer_store []Native, client []Native, project_id u64, buffer Buffer, version string) TaskOutcome {
	mut retained_buffer_store := buffer_store
	mut retained_client := client
	defer {
		retained_buffer_store = []Native{}
		retained_client = []Native{}
	}
	decoded := host.request(NativeRequest{ service: .buffer, op: .deserialize_version, text: version }) or { return TaskOutcome{ error_text: err.msg() } }
	operations := host.request(NativeRequest{ service: .buffer, op: .serialize_ops, buffer: buffer.clone(), payload: decoded.payload.clone(), handles: retained_buffer_store.clone() }) or { return TaskOutcome{ error_text: err.msg() } }
	chunks := host.request(NativeRequest{ service: .buffer, op: .split_operations, operations: operations.operations.clone() }) or { return TaskOutcome{ error_text: err.msg() } }
	for chunk in chunks.operation_chunks {
		host.request(NativeRequest{ service: .client, op: .update_buffer, id: project_id, id2: buffer.id, operations: chunk.operations.clone(), handles: retained_client.clone() }) or { return TaskOutcome{ error_text: err.msg() } }
	}
	return TaskOutcome{}
}
