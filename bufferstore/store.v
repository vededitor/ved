// SPDX-License-Identifier: GPL-3.0-or-later
module bufferstore

import sync.arc

pub fn init(host &Host) {
	for kind in [HandlerKind.buffer_reloaded, .buffer_saved, .update_buffer_file, .save_buffer,
		.reload_buffers] {
		host.register_handler(kind)
	}
}

/// Creates a buffer store, optionally retaining its buffers.
pub fn local(id u64, worktrees arc.Arc[bufferstore.Resource], host Host) arc.Arc[bufferstore.StoreCell] {
	owner := arc.new(StoreCell{ id: id, host: host, data: StoreData{ kind: .local, worktrees: worktrees.clone(), mode_worktrees: worktrees } })
	initialize_store(&owner)
	subscription := host.subscribe(SubscriptionSpec{ kind: .worktree_store, target: owner.downgrade(), source_id: owner.get().data.worktrees.get().id })
	{
		mut guard := owner.get().borrow_mut()
		guard.data.subscriptions << subscription
		drop_owned(guard)
	}
	return owner
}

pub fn remote(id u64, worktrees arc.Arc[bufferstore.Resource], client arc.Arc[bufferstore.Resource], project_id u64, host Host) arc.Arc[bufferstore.StoreCell] {
	owner := arc.new(StoreCell{ id: id, host: host, data: StoreData{ kind: .remote, worktrees: worktrees.clone(), mode_worktrees: worktrees, upstream: [client], project_id: project_id } })
	initialize_store(&owner)
	return owner
}

fn initialize_store(owner &arc.Arc[bufferstore.StoreCell]) {
	mut cell := unsafe { owner.get() }
	cell.mutex.value.init()
	cell.mutex.initialized = true
}

fn store_kind(owner &arc.Arc[bufferstore.StoreCell]) StoreKind {
	guard := owner.get().borrow_mut()
	kind := guard.data.kind
	drop_owned(guard)
	return kind
}

fn worktree_for(owner &arc.Arc[bufferstore.StoreCell], id u64) ?arc.Arc[bufferstore.Resource] {
	guard := owner.get().borrow_mut()
	store := guard.data.worktrees.clone()
	drop_owned(guard)
	defer { drop_owned(store) }
	return owner.get().host.find_worktree(&store, id)
}

fn downstream_for(owner &arc.Arc[bufferstore.StoreCell]) ?Downstream {
	guard := owner.get().borrow_mut()
	if guard.data.downstream.len == 0 {
		drop_owned(guard)
		return none
	}
	result := Downstream{ client: guard.data.downstream[0].client.clone(), project_id: guard.data.downstream[0].project_id }
	drop_owned(guard)
	return result
}

fn upstream_for(owner &arc.Arc[bufferstore.StoreCell]) !Downstream {
	guard := owner.get().borrow_mut()
	if guard.data.kind != .remote {
		drop_owned(guard)
		return error('not a remote buffer store')
	}
	result := Downstream{ client: guard.data.upstream[0].clone(), project_id: guard.data.project_id }
	drop_owned(guard)
	return result
}

pub fn get(owner &arc.Arc[bufferstore.StoreCell], id u64) ?arc.Arc[bufferstore.Resource] {
	guard := owner.get().borrow_mut()
	index := opened_index(guard.data, id)
	if index >= 0 {
		result := guard.data.opened[index].upgrade()
		drop_owned(guard)
		return result
	}
	drop_owned(guard)
	return none
}

pub fn get_by_path(owner &arc.Arc[bufferstore.StoreCell], path &ProjectPath) ?arc.Arc[bufferstore.Resource] {
	guard := owner.get().borrow_mut()
	index := path_index(guard.data, path)
	if index < 0 {
		drop_owned(guard)
		return none
	}
	id := guard.data.paths[index].buffer_id
	drop_owned(guard)
	return get(owner, id)
}

pub fn get_existing(owner &arc.Arc[bufferstore.StoreCell], id u64) !arc.Arc[bufferstore.Resource] {
	return get(owner, id) or { return error('unknown buffer ${id}') }
}

pub fn get_possibly_incomplete(owner &arc.Arc[bufferstore.StoreCell], id u64) ?arc.Arc[bufferstore.Resource] {
	if buffer := get(owner, id) { return buffer }
	guard := owner.get().borrow_mut()
	index := incomplete_index(guard.data, id)
	if guard.data.kind == .remote && index >= 0 {
		result := guard.data.incomplete[index].buffer.clone()
		drop_owned(guard)
		return result
	}
	drop_owned(guard)
	return none
}

pub fn buffers(owner &arc.Arc[bufferstore.StoreCell]) []arc.Arc[bufferstore.Resource] {
	mut result := []arc.Arc[bufferstore.Resource]{}
	append_buffers(owner, mut result)
	return result
}

fn append_buffers(owner &arc.Arc[bufferstore.StoreCell], mut result []arc.Arc[bufferstore.Resource]) {
	guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.opened.len; i++ {
		if buffer := guard.data.opened[i].upgrade() { result << buffer }
	}
	drop_owned(guard)
}

pub fn is_searchable(owner &arc.Arc[bufferstore.StoreCell], id u64) bool {
	guard := owner.get().borrow_mut()
	result := id !in guard.data.non_searchable
	drop_owned(guard)
	return result
}

pub fn incomplete_buffer_ids(owner &arc.Arc[bufferstore.StoreCell]) []u64 {
	mut ids := []u64{}
	guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.incomplete.len; i++ { ids << guard.data.incomplete[i].id }
	drop_owned(guard)
	return ids
}

pub struct VersionInfo implements IClone {
pub:
	versions   []BufferVersion
	incomplete []u64
}

pub fn buffer_version_info(owner &arc.Arc[bufferstore.StoreCell]) VersionInfo {
	mut versions := []BufferVersion{}
	active := buffers(owner)
	defer { drop_owned(active) }
	for i := 0; i < active.len; i++ {
		info := owner.get().host.buffer_info(&active[i])
		versions << BufferVersion{ id: info.buffer_id, version: info.version.clone() }
		drop_owned(info)
	}
	return VersionInfo{ versions: versions, incomplete: incomplete_buffer_ids(owner) }
}

pub fn add_buffer(owner &arc.Arc[bufferstore.StoreCell], buffer arc.Arc[bufferstore.Resource]) ! {
	defer { drop_owned(buffer) }
	host := owner.get().host
	info_owner := arc.new(host.buffer_info(&buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	id := info.buffer_id
	release := host.subscribe(SubscriptionSpec{ kind: .buffer_release, target: owner.downgrade(), source_id: id })
	host.detach_subscription(release)
	mut pending := []Operation{}
	mut guard := owner.get().borrow_mut()
	index := opened_index(guard.data, id)
	if index >= 0 && guard.data.opened[index].complete {
		if old := guard.data.opened[index].upgrade() {
			drop_owned(old)
			drop_owned(guard)
			if info.remote_replica { return }
			host.debug('duplicate buffer ${id}')
			return error('duplicate buffer ${id}')
		}
	}
	if index >= 0 {
		mut previous := take_opened(mut guard.data, index) or { panic('opened index disappeared') }
		for previous.operations.len > 0 { pending << previous.operations.pop() }
		pending.reverse_in_place()
		drop_owned(previous)
	}
	guard.data.opened << OpenBuffer{ id: id, complete: true, weak: [buffer.downgrade()] }
	if info.files.len > 0 && info.files[0].get().is_project_file {
		file := info.files[0].get()
		set_path(mut guard.data, ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, id)
	}
	drop_owned(guard)
	if pending.len > 0 { host.apply_ops(&buffer, pending) }
	subscription := host.subscribe(SubscriptionSpec{ kind: .buffer_events, target: owner.downgrade(), source_id: buffer.get().id })
	host.detach_subscription(subscription)
	host.emit(owner.get().id, Event{ kind: .buffer_added, buffer_id: id, buffers: [buffer.clone()] })
}

pub fn on_buffer_release(target &arc.Weak[bufferstore.StoreCell], id u64) {
	if owner := target.upgrade() {
		owner.get().host.emit(owner.get().id, Event{ kind: .buffer_dropped, buffer_id: id })
		drop_owned(owner)
	}
}

pub fn disconnected_from_host(owner &arc.Arc[bufferstore.StoreCell]) {
	active := buffers(owner)
	defer { drop_owned(active) }
	for i := 0; i < active.len; i++ { owner.get().host.give_up_waiting(&active[i]) }
	again := buffers(owner)
	defer { drop_owned(again) }
	for i := 0; i < again.len; i++ { owner.get().host.set_capability(&again[i], .read_only) }
	// Wake up all futures currently waiting on a buffer to get opened,
	// to give them a chance to fail now that we've disconnected.
	mut listeners := []ListenerEntry{}
	{
		mut guard := owner.get().borrow_mut()
		if guard.data.kind == .remote {
			for guard.data.listeners.len > 0 { listeners << guard.data.listeners.pop() }
		}
		drop_owned(guard)
	}
	drop_owned(listeners)
}

pub fn shared(owner &arc.Arc[bufferstore.StoreCell], client arc.Arc[bufferstore.Resource], project_id u64) {
	mut old := []Downstream{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.downstream.len > 0 { old << guard.data.downstream.pop() }
		guard.data.downstream << Downstream{ client: client, project_id: project_id }
		drop_owned(guard)
	}
	drop_owned(old)
}

pub fn unshared(owner &arc.Arc[bufferstore.StoreCell]) {
	mut old := []Downstream{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.downstream.len > 0 { old << guard.data.downstream.pop() }
		drop_owned(guard)
	}
	drop_owned(old)
	forget_shared_buffers(owner)
}

pub fn discard_incomplete(owner &arc.Arc[bufferstore.StoreCell]) {
	mut removed := []OpenBuffer{}
	mut guard := owner.get().borrow_mut()
	for i := guard.data.opened.len - 1; i >= 0; i-- {
		if !guard.data.opened[i].complete {
			if item := take_opened(mut guard.data, i) { removed << item }
		}
	}
	drop_owned(guard)
	drop_owned(removed)
}

pub fn did_change_buffer_file_path(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], old_files []arc.Arc[bufferstore.File]) {
	if old_files.len > 0 {
		old := old_files[0].get()
		path := ProjectPath{ worktree_id: old.worktree_id, path: old.path.clone() }
		remove_path(owner, &path, none)
	}
	id := buffer_remote_id(buffer, &owner.get().host)
	owner.get().host.emit(owner.get().id, Event{ kind: .buffer_changed_file_path, buffer_id: id, buffers: [buffer.clone()], old_files: old_files })
}

fn remove_path(owner &arc.Arc[bufferstore.StoreCell], path &ProjectPath, expected ?u64) {
	mut guard := owner.get().borrow_mut()
	index := path_index(guard.data, path)
	if index >= 0 {
		if id := expected {
			if guard.data.paths[index].buffer_id != id {
				drop_owned(guard)
				return
			}
		}
		old := take_path(mut guard.data, index)
		drop_owned(guard)
		drop_owned(old)
		return
	}
	drop_owned(guard)
}

pub fn buffer_changed_file(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource]) bool {
	info_owner := arc.new(owner.get().host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	if info.files.len == 0 || !info.files[0].get().is_project_file { return false }
	file := info.files[0].get()
	if entry := file.entry_id {
		mut guard := owner.get().borrow_mut()
		if guard.data.kind == .local {
			if entry_index(guard.data, entry) >= 0 {
				drop_owned(guard)
				return false
			}
			set_entry(mut guard.data, entry, info.buffer_id)
		}
		set_path(mut guard.data, ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }, info.buffer_id)
		drop_owned(guard)
	}
	return true
}

pub fn on_buffer_event(owner &arc.Arc[bufferstore.StoreCell], buffer &arc.Arc[bufferstore.Resource], event BufferEvent) {
	match event {
		.file_handle_changed { buffer_changed_file(owner, buffer) }
		.reloaded {
			if downstream := downstream_for(owner) {
				defer { drop_owned(downstream) }
				info_owner := arc.new(owner.get().host.buffer_info(buffer))
				defer { drop_owned(info_owner) }
				info := info_owner.get()
				message := Message{ kind: .reloaded, project_id: downstream.project_id, buffer_id: info.buffer_id, version: info.version.clone(), mtime: info.saved_mtime, line_ending: int(info.line_ending) }
				owner.get().host.send(&downstream.client, &message) or { owner.get().host.log_message(err.msg()) }
			}
		}
		.language_changed, .other {}
	}
}

pub fn forget_shared_buffers(owner &arc.Arc[bufferstore.StoreCell]) {
	mut old := []PeerBuffers{}
	{
		mut guard := owner.get().borrow_mut()
		for guard.data.peers.len > 0 { old << guard.data.peers.pop() }
		drop_owned(guard)
	}
	drop_owned(old)
}

pub fn forget_shared_buffers_for(owner &arc.Arc[bufferstore.StoreCell], peer u64) {
	mut guard := owner.get().borrow_mut()
	old := take_peer(mut guard.data, peer_index(guard.data, peer))
	drop_owned(guard)
	drop_owned(old)
}

pub fn is_shared(owner &arc.Arc[bufferstore.StoreCell], id u64) bool {
	guard := owner.get().borrow_mut()
	for i := 0; i < guard.data.peers.len; i++ {
		if shared_index(&guard.data.peers[i], id) >= 0 {
			drop_owned(guard)
			return true
		}
	}
	mut retained := []arc.Arc[bufferstore.Resource]{}
	if guard.data.kind == .remote {
		for i := 0; i < guard.data.shared_with_me.len; i++ {
			retained << guard.data.shared_with_me[i].clone()
		}
	}
	drop_owned(guard)
	defer { drop_owned(retained) }
	for i := 0; i < retained.len; i++ {
		retained_owner := retained[i].clone()
		info := owner.get().host.buffer_info(&retained_owner)
		drop_owned(retained_owner)
		found := info.buffer_id == id
		drop_owned(info)
		if found { return true }
	}
	return false
}

pub fn has_shared_buffers(owner &arc.Arc[bufferstore.StoreCell]) bool {
	guard := owner.get().borrow_mut()
	result := guard.data.peers.len > 0
	drop_owned(guard)
	return result
}

pub fn update_peer_id(owner &arc.Arc[bufferstore.StoreCell], old_id u64, new_id u64) {
	mut guard := owner.get().borrow_mut()
	if mut entry := take_peer(mut guard.data, peer_index(guard.data, old_id)) {
		previous := take_peer(mut guard.data, peer_index(guard.data, new_id))
		entry.peer_id = new_id
		guard.data.peers << entry
		drop_owned(guard)
		drop_owned(previous)
		return
	}
	drop_owned(guard)
}

pub fn register_shared_lsp_handle(owner &arc.Arc[bufferstore.StoreCell], peer u64, id u64, handle arc.Arc[bufferstore.Resource]) {
	mut old := []arc.Arc[bufferstore.Resource]{}
	mut guard := owner.get().borrow_mut()
	p := peer_index(guard.data, peer)
	b := if p >= 0 { shared_index(&guard.data.peers[p], id) } else { -1 }
	if b >= 0 {
		for guard.data.peers[p].buffers[b].lsp_handles.len > 0 {
			old << guard.data.peers[p].buffers[b].lsp_handles.pop()
		}
		guard.data.peers[p].buffers[b].lsp_handles << handle
		drop_owned(guard)
		drop_owned(old)
		return
	}
	drop_owned(guard)
	owner.get().host.debug('shared buffer not found for LSP handle')
}

pub fn apply_initial_line_ending(buffer &arc.Arc[bufferstore.Resource], host &Host) {
	info_owner := arc.new(host.buffer_info(buffer))
	defer { drop_owned(info_owner) }
	info := info_owner.get()
	// Only applies for empty rope or a single line with no trailing newline.
	if info.max_row > 0 { return }
	mut locations := []ProjectPath{}
	if info.files.len > 0 {
		file := info.files[0].get()
		locations << ProjectPath{ worktree_id: file.worktree_id, path: file.path.clone() }
	}
	query := LineEndingQuery{ locations: locations, language_name: info_language_name(info) }
	setting := host.line_ending_setting(&query)
	if setting == .detect { return }
	desired := if setting in [.prefer_lf, .enforce_lf] {
		LineEnding.unix
	} else {
		LineEnding.windows
	}
	if info.line_ending != desired { host.set_line_ending(buffer, desired) }
}

fn buffer_remote_id(buffer &arc.Arc[bufferstore.Resource], host &Host) u64 {
	info := host.buffer_info(buffer)
	id := info.buffer_id
	drop_owned(info)
	return id
}

fn info_language_name(info &BufferInfo) ?string {
	if name := info.language_name { return name.clone() }
	return none
}
