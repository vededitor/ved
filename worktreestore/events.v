// SPDX-License-Identifier: GPL-3.0-or-later
module worktreestore

pub struct TreeListener implements Owned, Drop {
	store       WeakStore
	worktree_id u64
}

pub fn (listener &TreeListener) on_event(event TreeEvent) {
	mut store := listener.store.upgrade() or { return }
	if event.kind != .deleted {
		kind := match event.kind {
			.updated_entries { EventKind.updated_entries }
			.updated_git_repositories { .updated_git_repositories }
			.deleted_entry { .deleted_entry }
			.updated_root_repo_common_dir { .updated_root_repo_common_dir }
			.deleted { .removed }
		}
		store.api().borrow().emit(StoreEvent{ kind: kind, worktree_id: listener.worktree_id, entry_id: event.entry_id, changes: event.changes })
	}
	store.drop()
}

@[markused]
pub fn (mut listener TreeListener) drop() { listener.store.drop() }

pub struct ReleaseListener implements Owned, Drop {
	store       WeakStore
	worktree_id u64
	entity_id   u64
}

pub fn (listener &ReleaseListener) released() {
	mut store := listener.store.upgrade() or { return }
	store.api().borrow().emit(StoreEvent{ kind: .released, worktree_id: listener.worktree_id, entity_id: listener.entity_id })
	store.api().borrow().emit(StoreEvent{ kind: .removed, worktree_id: listener.worktree_id, entity_id: listener.entity_id })
	store.send_project_updates()
	store.drop()
}

@[markused]
pub fn (mut listener ReleaseListener) drop() { listener.store.drop() }

pub struct UpdateSink implements Owned, Drop {
	api        Api
	client     Resource
	project_id u64
}

pub fn (sink &UpdateSink) send(update Resource) bool {
	kind := if sink.api.borrow().is_via_collab(&sink.client) {
		NativeCall.request_worktree_update
	} else {
		NativeCall.send_worktree_update
	}
	reply := invoke(&sink.api, Call{ kind: kind, project_id: sink.project_id, resources: [sink.client.clone()], changes: [update] }) or {
		log_error(&sink.api, err)
		return false
	}
	drop_owned(reply)
	return true
}

@[markused]
pub fn (mut sink UpdateSink) drop() {
	sink.client.drop()
	sink.api.drop()
}

// Source line 1093: // The worktree root itself has been deleted (for single-file worktrees)
// Source line 1094: // The worktree will be removed via the observe_release callback
pub fn (value &WorktreeStore) add(tree &Worktree) {
	mut snapshot := tree.snapshot()
	id := snapshot.borrow().id
	entity_id := snapshot.borrow().entity_id
	visible := snapshot.borrow().visible
	snapshot.drop()
	if mut existing := value.worktree_for_id(id) {
		existing.drop()
		panic('duplicate worktree id')
	}
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	handle := if state.retain_worktrees || visible {
		strong_handle(tree)
	} else {
		weak_handle(tree)
	}
	state.worktrees << handle
	guard.drop()
	value.api().borrow().emit(StoreEvent{ kind: .added, worktree_id: id, worktrees: [tree.clone()] })
	value.send_project_updates()
	tree.borrow().subscribe(TreeListener{ store: value.downgrade(), worktree_id: id })
	tree.borrow().observe_release(ReleaseListener{ store: value.downgrade(), worktree_id: id, entity_id: entity_id })
}

// Source line 1136: // A remote client asks to remove a worktree whenever it releases a
// Source line 1137: // handle to it, which can happen again after the worktree is gone.
// Source line 1138: // Announcing the unchanged worktrees in response would make the
// Source line 1139: // client re-create and release handles for the ones it has dropped
// Source line 1140: // in the meantime, and send us even more removal requests.
pub fn (value &WorktreeStore) remove_worktree(id u64) {
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	mut kept := []WorktreeHandle{}
	mut retired := []WorktreeHandle{}
	mut removed_ids := []u64{}
	state.worktrees.reverse_in_place()
	for state.worktrees.len > 0 {
		handle := state.worktrees.pop()
		if mut tree := handle.upgrade() {
			mut snapshot := tree.snapshot()
			matched := snapshot.borrow().id == id
			entity_id := snapshot.borrow().entity_id
			snapshot.drop()
			tree.drop()
			if matched {
				removed_ids << entity_id
				retired << handle
			} else {
				kept << handle
			}
		} else {
			retired << handle
		}
	}
	state.worktrees = kept
	guard.drop()
	for entity_id in removed_ids {
		value.api().borrow().emit(StoreEvent{ kind: .removed, entity_id: entity_id, worktree_id: id })
	}
	// Native release observers can re-enter the store only after its guard exits.
	drop_owned(retired)
	if removed_ids.len == 0 { return }
	value.update_initial_scan_state()
	value.send_project_updates()
}

pub fn (value &WorktreeStore) set_worktrees_from_proto(metadata []WorktreeMetadata, replica_id u64) ! {
	mut old := []Worktree{}
	defer {
		for old.len > 0 {
			mut tree := old.pop()
			tree.drop()
		}
	}
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	for state.worktrees.len > 0 {
		handle := state.worktrees.pop()
		if tree := handle.upgrade() { old << tree }
		drop_owned(handle)
	}
	state.worktrees = []WorktreeHandle{}
	retain := state.retain_worktrees
	guard.drop()
	pair := value.upstream_client() or { return error('invalid project') }
	defer { drop_owned(pair) }
	for index in 0 .. metadata.len {
		row := &metadata[index]
		mut existing := []Worktree{}
		mut remaining := []Worktree{}
		for old.len > 0 {
			mut tree := old.pop()
			mut snap := tree.snapshot()
			id := snap.borrow().id
			snap.drop()
			if id == row.id { existing << tree } else { remaining << tree }
		}
		old = []Worktree{}
		for remaining.len > 0 { old << remaining.pop() }
		if existing.len > 0 {
			mut tree := existing.pop()
			mut snap := tree.snapshot()
			visible := snap.borrow().visible
			snap.drop()
			handle := if retain || visible { strong_handle(&tree) } else { weak_handle(&tree) }
			mut update := write_recover(value.state())
			mut data := unsafe { update.get() }
			data.worktrees << handle
			update.drop()
			tree.drop()
		} else {
			mut reply := invoke(value.api(), Call{ kind: .new_remote_worktree, project_id: pair.project_id, replica_id: replica_id, style: value.path_style(), resources: [pair.client.clone()], metadata: [row.clone()] })!
			if reply.worktrees.len == 0 {
				return error('native remote constructor returned no worktree')
			}
			mut tree := reply.worktrees.pop()
			value.add(&tree)
			tree.drop()
		}
	}
	value.send_project_updates()
}

pub fn (value &WorktreeStore) move_worktree(source u64, destination u64) ! {
	if source == destination { return }
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	mut source_index := -1
	mut destination_index := -1
	for i in 0 .. state.worktrees.len {
		if mut tree := state.worktrees[i].upgrade() {
			mut snapshot := tree.snapshot()
			id := snapshot.borrow().id
			snapshot.drop()
			tree.drop()
			if id == source {
				source_index = i
			} else if id == destination {
				destination_index = i
			}
		}
	}
	if source_index < 0 {
		guard.drop()
		return error('Missing worktree for id ${source}')
	}
	if destination_index < 0 {
		guard.drop()
		return error('Missing worktree for id ${destination}')
	}
	mut moving := []WorktreeHandle{}
	mut rest := []WorktreeHandle{}
	state.worktrees.reverse_in_place()
	mut index := 0
	for state.worktrees.len > 0 {
		handle := state.worktrees.pop()
		if index == source_index { moving << handle } else { rest << handle }
		index++
	}
	mut reordered := []WorktreeHandle{}
	rest.reverse_in_place()
	for i in 0 .. rest.len + 1 {
		if i == destination_index { reordered << moving.pop() } else { reordered << rest.pop() }
	}
	state.worktrees = reordered
	guard.drop()
	value.api().borrow().emit(StoreEvent{ kind: .order_changed })
	effect(value.api(), Call{ kind: .notify })
}

pub fn (value &WorktreeStore) disconnected_from_host() {
	mut trees := value.worktrees()
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		remote := snapshot.borrow().remote
		snapshot.drop()
		if remote {
			reply := tree_invoke(&tree, TreeCall{ kind: .disconnected }) or {
				log_error(value.api(), err)
				tree.drop()
				continue
			}
			drop_owned(reply)
		}
		tree.drop()
	}
}

// Source line 1274: // collab has bad concurrency guarantees, so we send requests in serial.
pub fn (value &WorktreeStore) send_project_updates() {
	mut guard := read_recover(value.state())
	if guard.get().downstream.len == 0 {
		guard.drop()
		return
	}
	client := guard.get().downstream[0].client.clone()
	project_id := guard.get().downstream[0].project_id
	guard.drop()
	metadata := value.worktree_metadata_protos()
	collab := value.api().borrow().is_via_collab(&client)
	if !collab {
		effect(value.api(), Call{ kind: .send_project_update, project_id: project_id, resources: [client.clone()], metadata: metadata.clone() })
	}
	value.api().borrow().spawn(Job{ kind: .send_updates, api: value.api().clone(), stores: [value.downgrade()], resources: [client], request: JobRequest{ project_id: project_id, collab: collab, metadata: metadata } })
}

pub fn (value &WorktreeStore) worktree_metadata_protos() []WorktreeMetadata {
	mut trees := value.worktrees()
	trees.reverse_in_place()
	mut result := []WorktreeMetadata{}
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		s := snapshot.borrow()
		result << WorktreeMetadata{ id: s.id, root_name: s.root_name.clone(), visible: s.visible, abs_path: s.abs_path.clone(), root_repo_common_dir: s.common_dir.clone(), root_repo_is_linked_worktree: s.linked_worktree }
		snapshot.drop()
		tree.drop()
	}
	return result
}

// Source line 1345: // When shared, retain all worktrees
// Source line 1356: // Only send project updates if we share in a collaborative mode.
// Source line 1357: // Otherwise we are the remote server which is currently constructing
// Source line 1358: // worktree store before the client actually has set up its message
// Source line 1359: // handlers.
pub fn (value &WorktreeStore) shared(remote_id u64, client Resource) {
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	state.retain_worktrees = true
	state.downstream = [ClientPair{ client: client, project_id: remote_id }]
	mut handles := []WorktreeHandle{}
	state.worktrees.reverse_in_place()
	for state.worktrees.len > 0 {
		handle := state.worktrees.pop()
		if handle.strong.len == 0 {
			if mut tree := handle.upgrade() {
				handles << strong_handle(&tree)
				tree.drop()
				drop_owned(handle)
			} else {
				handles << handle
			}
		} else {
			handles << handle
		}
	}
	state.worktrees = handles
	guard.drop()
	if remote_id != remote_server_project_id { value.send_project_updates() }
}

// Source line 1369: // When not shared, only retain the visible worktrees
pub fn (value &WorktreeStore) unshared() {
	mut guard := write_recover(value.state())
	mut state := unsafe { guard.get() }
	state.retain_worktrees = false
	state.downstream = []ClientPair{}
	mut handles := []WorktreeHandle{}
	mut retired := []WorktreeHandle{}
	mut observers := []Worktree{}
	state.worktrees.reverse_in_place()
	for state.worktrees.len > 0 {
		handle := state.worktrees.pop()
		if handle.strong.len > 0 {
			mut tree := handle.strong[0].clone()
			mut snapshot := tree.snapshot()
			visible := snapshot.borrow().visible
			snapshot.drop()
			if visible {
				handles << handle
			} else {
				handles << weak_handle(&tree)
				retired << handle
			}
			observers << tree
		} else {
			handles << handle
		}
	}
	state.worktrees = handles
	guard.drop()
	for observers.len > 0 {
		mut tree := observers.pop()
		reply := tree_invoke(&tree, TreeCall{ kind: .stop_observing }) or {
			log_error(value.api(), err)
			tree.drop()
			continue
		}
		drop_owned(reply)
		tree.drop()
	}
	drop_owned(retired)
}

pub fn (value &WorktreeStore) paths() WorktreePaths { return value.worktree_paths(true) }

pub fn (value &WorktreeStore) git_paths() WorktreePaths { return value.worktree_paths(false) }

pub fn (value &WorktreeStore) worktree_paths(group_by_source bool) WorktreePaths {
	mut trees := value.visible_worktrees()
	trees.reverse_in_place()
	mut mains := []string{}
	mut folders := []string{}
	mut clones := map[string]DeltaClone{}
	for trees.len > 0 {
		mut tree := trees.pop()
		mut snapshot := tree.snapshot()
		s := snapshot.borrow()
		folder := s.abs_path.clone()
		mut main := folder.clone()
		if s.common_dir.len > 0 {
			main = path_call(value.api(), Call{
				kind:       .root_repository_group
				text:       folder.clone()
				other_text: s.common_dir[0].clone()
				texts:      if group_by_source {
					s.source_common_dir.clone()
				} else {
					[]string{}
				}
				linked:     s.linked_worktree
				style:      s.path_style
			}) or { panic('missing repository group path adapter') }
			git_group := path_call(value.api(), Call{ kind: .root_repository_group, text: folder.clone(), other_text: s.common_dir[0].clone(), linked: s.linked_worktree, style: s.path_style }) or { panic('missing repository group path adapter') }
			if main != git_group {
				clones[folder.clone()] = DeltaClone{
					path:               s.common_dir[0].clone()
					is_linked_worktree: s.linked_worktree
					checkout_path:      if s.work_directory.len > 0 {
						?string(s.work_directory[0].clone())
					} else {
						none
					}
				}
			}
		}
		mains << main
		folders << folder
		snapshot.drop()
		tree.drop()
	}
	return WorktreePaths{ folders: path_list(&folders), mains: path_list(&mains), clones: clones }
}
