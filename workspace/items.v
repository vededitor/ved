// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (self &Workspace) items() []Item {
	mut result := []Item{}
	for pane in self.panes { result << pane.items }
	return result
}

pub fn (self &Workspace) item_of_type(kind string) ?Item {
	mut result := ?Item(none)
	mut highest := u64(0)
	for item in self.items_of_type(kind) {
		if result == none || item.id > highest {
			result = item.clone()
			highest = item.id
		}
	}
	return result
}

pub fn (self &Workspace) items_of_type(kind string) []Item {
	mut result := []Item{}
	for pane in self.panes {
		for item in pane.items { if item.kind == kind { result << item.clone() } }
	}
	return result
}

pub fn (self &Workspace) active_item() ?Item {
	if pane := self.active_pane() { return pane.active_item() }
	return none
}

pub fn (self &Workspace) item_for_action(window Window) ?Item {
	for pane in self.panes {
		for item in pane.items { if window.contains_focus(item.focus_id) { return item.clone() } }
	}
	return self.active_item()
}

pub fn (self &Workspace) active_item_as(kind string) ?Item {
	item := self.active_item() or { return none }
	// Prefer exact type identity before resolving a wrapper to its inner view.
	if item.kind == kind { return item }
	if item.wrapped_kind == kind {
		mut result := item.clone()
		result.id = item.wrapped_id
		result.kind = item.wrapped_kind.clone()
		return result
	}
	return none
}

pub fn (self &Workspace) active_project_path() ?ProjectPath {
	if item := self.active_item() { return item.project_path }
	return none
}

pub fn (self &Workspace) most_recent_active_path() ?string {
	for entry in self.recent_navigation_history_iter() {
		tree := self.project.worktree_for_id(entry.project_path.worktree_id) or { continue }
		if !tree.visible { continue }
		mut read_only := false
		for path in tree.read_only_paths {
			if path_under(entry.project_path.path, path) {
				read_only = true
				break
			}
		}
		if !read_only {
			if absolute := entry.abs_path { return absolute.clone() }
		}
	}
	return none
}

pub fn (self &Workspace) item_by_id(item_id u64) ?Item {
	for pane in self.panes {
		for item in pane.items { if item.id == item_id { return item.clone() } }
	}
	return none
}

pub fn (mut self Workspace) save_active_item(intent SaveIntent, mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	if item := self.active_item() {
		cx.emit('pane.save_item', item.id, {
			'save_operation_id': id.str()
			'intent':            intent.str()
			'project_id':        self.project.id.str()
			'pane_id':           self.active_pane_id.str()
		})
	}
	return id
}

pub fn (mut self Workspace) close_inactive_items_and_panes(action CloseInactiveTabsAndPanes, mut window Window, mut cx WorkspaceContext) ?u64 {
	return self.close_all_internal(true, action.save_intent or { SaveIntent.close }, mut window, mut cx)
}

pub fn (mut self Workspace) close_all_items_and_panes(action CloseAllItemsAndPanes, mut window Window, mut cx WorkspaceContext) ?u64 {
	return self.close_all_internal(false, action.save_intent or { SaveIntent.close }, mut window, mut cx)
}

// Match single-file items across all panes. Multi-buffer items whose current
// path points at one constituent file are closed only in the active pane.
pub fn (mut self Workspace) close_item_in_all_panes(action CloseItemInAllPanes, mut window Window, mut cx WorkspaceContext) {
	item := self.active_item() or { return }
	intent := action.save_intent or { SaveIntent.close }
	if path := item.single_file_path {
		self.close_items_with_project_path(path, intent, action.close_pinned, mut window, mut cx)
	} else if action.close_pinned || !item.pinned {
		self.request_close_items(self.active_pane_id, [item.id], intent, mut cx)
	}
}

pub fn (mut self Workspace) close_items_with_project_path(path ProjectPath, intent SaveIntent, close_pinned bool, mut window Window, mut cx WorkspaceContext) {
	for pane in self.panes.clone() {
		mut ids := []u64{}
		for item in pane.items {
			if item.pinned && !close_pinned { continue }
			if candidate := item.single_file_path {
				if candidate == path { ids << item.id }
			}
		}
		if ids.len > 0 { self.request_close_items(pane.id, ids, intent, mut cx) }
	}
}

pub fn (mut self Workspace) close_all_internal(retain_active_pane bool, intent SaveIntent, mut window Window, mut cx WorkspaceContext) ?u64 {
	if self.panes.len == 0 { return none }
	batch_id := cx.allocate_id()
	for pane in self.panes.clone() {
		mut ids := []u64{}
		for item in pane.items {
			if item.pinned { continue }
			if retain_active_pane && pane.id == self.active_pane_id && item.id == pane.active_item_id {
				continue
			}
			ids << item.id
		}
		// CloseOtherItems uses its default Close intent independently of the
		// caller's SaveIntent, matching the active-pane special case upstream.
		pane_intent := if retain_active_pane && pane.id == self.active_pane_id {
			SaveIntent.close
		} else {
			intent
		}
		id := self.request_close_items(pane.id, ids, pane_intent, mut cx)
		cx.emit('workspace.await_close_items', self.id, {
			'batch_id':     batch_id.str()
			'operation_id': id.str()
		})
	}
	return batch_id
}

fn (mut self Workspace) request_close_items(pane_id u64, ids []u64, intent SaveIntent, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	self.item_ops.item_closes[id] = PendingItemClose{ id: id, pane_id: pane_id, item_ids: ids.clone(), intent: intent }
	cx.emit('pane.close_items', pane_id, {
		'operation_id': id.str()
		'item_ids':     ids.map(it.str()).join(',')
		'intent':       intent.str()
	})
	return id
}

// The unported Pane module decides prompts/save cancellation. Only IDs the
// host actually closed are removed from the owned snapshot.
pub fn (mut self Workspace) complete_close_items(operation_id u64, closed_ids []u64, mut window Window, mut cx WorkspaceContext) {
	operation := self.item_ops.item_closes[operation_id] or { return }
	self.item_ops.item_closes.delete(operation_id)
	for id in closed_ids {
		if id !in operation.item_ids { continue }
		self.detach_item_from_pane(operation.pane_id, id, false, true, none, mut window, mut cx) or {}
	}
}

pub fn (mut self Workspace) add_pane(mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	self.panes << Pane{ id: id, focus_id: id, can_split: true }
	window.focus_id = id
	cx.emit('pane.subscribe', id, {
		'workspace_id': self.id.str()
	})
	cx.emit('workspace.pane_added', self.id, {
		'pane_id': id.str()
	})
	return id
}

pub fn (mut self Workspace) add_item_to_center(item Item, mut window Window, mut cx WorkspaceContext) bool {
	if pane_id := self.last_active_center_pane {
		if _ := self.pane_index(pane_id) {
			self.add_item(pane_id, item, none, true, true, mut window, mut cx)
			return true
		}
	}
	return false
}

pub fn (mut self Workspace) add_item_to_active_pane(item Item, destination ?int, focus_item bool, mut window Window, mut cx WorkspaceContext) {
	self.add_item(self.active_pane_id, item, destination, false, focus_item, mut window, mut cx)
}

pub fn (mut self Workspace) add_item(pane_id u64, item Item, destination ?int, activate_pane bool, focus_item bool, mut window Window, mut cx WorkspaceContext) {
	self.add_item_inner(pane_id, item, destination, activate_pane, focus_item, true, mut window, mut cx)
}

// Owned projection of the external Pane.add_item_inner adapter. Entity/entry
// deduplication and tab movement are retained so a drag does not create copies.
pub fn (mut self Workspace) add_item_inner(pane_id u64, item Item, destination ?int, activate_pane bool, focus_item bool, activate bool, mut window Window, mut cx WorkspaceContext) {
	index := self.pane_index(pane_id) or { return }
	active_index := self.panes[index].item_index(self.panes[index].active_item_id) or { 0 }
	default_index := if active_index + 1 > self.panes[index].pinned_count {
		active_index + 1
	} else {
		self.panes[index].pinned_count
	}
	mut position := destination or { default_index }
	if position < 0 { position = 0 }
	if position > self.panes[index].items.len { position = self.panes[index].items.len }
	mut existing_index := -1
	for ix, existing in self.panes[index].items {
		if existing.id == item.id || (existing.singleton && item.singleton && existing.entry_ids.len > 0 && item.entry_ids.len > 0 && existing.entry_ids[0] == item.entry_ids[0]) {
			existing_index = ix
			break
		}
	}
	mut added := existing_index < 0
	if existing_index >= 0 {
		existing := self.panes[index].items[existing_index].clone()
		if existing_index != position {
			if existing.id == self.panes[index].active_item_id && destination == none {
				position = existing_index
			} else {
				self.panes[index].items.delete(existing_index)
				if position > self.panes[index].items.len { position = self.panes[index].items.len }
				self.panes[index].items.insert(position, item.clone())
				if existing.id == self.panes[index].active_item_id {
					self.panes[index].active_item_id = item.id
				}
				if existing.id != item.id {
					self.panes_by_item.delete(existing.id)
					added = true
				}
			}
			cx.notify()
		}
	} else {
		self.panes[index].items.insert(position, item.clone())
		cx.notify()
	}
	for ix in 0 .. self.panes[index].items.len {
		self.panes[index].items[ix].pinned = ix < self.panes[index].pinned_count
	}
	if activate {
		self.activate_pane_item(index, position, activate_pane, focus_item, mut window, mut cx)
	}
	if added {
		self.panes_by_item[item.id] = pane_id
		self.handle_pane_event(pane_id, PaneEvent{ kind: .add_item, item: item.clone() }, mut window, mut cx)
	}
}

pub fn (mut self Workspace) split_item(direction SplitDirection, item Item, mut window Window, mut cx WorkspaceContext) {
	new_pane := self.split_pane(self.active_pane_id, direction, mut window, mut cx)
	self.add_item(new_pane, item, none, true, true, mut window, mut cx)
}

pub fn (self &Workspace) find_project_item(pane_id u64, project_item &Item, kind &string) ?Item {
	pane := self.pane_for_entity_id(pane_id) or { return none }
	mut result := ?Item(none)
	if project_item.entry_ids.len > 0 {
		for item in pane.items {
			if project_item.entry_ids[0] in item.entry_ids {
				result = item.clone()
				break
			}
		}
	}
	if result == none {
		if path := project_item.project_path {
			for item in pane.items {
				if candidate := item.project_path {
					if candidate == path {
						result = item.clone()
						break
					}
				}
			}
		}
	}
	if item := result {
		if item.kind == *kind { return item }
	}
	return none
}

pub fn (mut self Workspace) open_project_item(pane_id ?u64, project_item Item, activate_pane bool, focus_item bool, keep_old_preview bool, allow_new_preview bool, mut window Window, mut cx WorkspaceContext) !Item {
	reveal := pane_id == none && self.item_ops.reveal_if_open
	requested := pane_id or { self.active_pane_id }
	mut target := requested
	mut found := self.find_project_item(requested, project_item, project_item.kind)
	if found == none && reveal {
		for pane in self.panes {
			if pane.id == requested { continue }
			if existing := self.find_project_item(pane.id, project_item, project_item.kind) {
				found = existing
				target = pane.id
				break
			}
		}
	}
	index := self.pane_index(target) or { return error('pane was dropped') }
	old_id := self.panes[index].active_item_id
	if item := found {
		if !keep_old_preview && old_id != 0 && old_id != item.id {
			// Switching to another item ends the old active item's preview status.
			if old_index := self.panes[index].item_index(old_id) {
				self.panes[index].items[old_index].preview = false
			}
		}
		self.activate_item(item.id, activate_pane, focus_item, mut window, mut cx)
		if !allow_new_preview {
			if item_index := self.panes[index].item_index(item.id) {
				self.panes[index].items[item_index].preview = false
			}
		}
		return self.item_by_id(item.id) or { item }
	}
	mut item := project_item.clone()
	if item.id == 0 { item.id = cx.allocate_id() }
	if item.focus_id == 0 { item.focus_id = item.id }
	cx.emit('project_item.build', item.id, {
		'project_id': self.project.id.str()
		'pane_id':    target.str()
		'type':       item.kind
	})
	if !keep_old_preview {
		if old_index := self.panes[index].item_index(old_id) {
			self.panes[index].items[old_index].preview = false
		}
	}
	item.preview = allow_new_preview
	mut destination := ?int(none)
	if allow_new_preview {
		for item_index, existing in self.panes[index].items {
			if existing.preview {
				destination = item_index
				self.panes_by_item.delete(existing.id)
				self.panes[index].items.delete(item_index)
				break
			}
		}
	}
	self.add_item(target, item.clone(), destination, activate_pane, focus_item, mut window, mut cx)
	return item
}

pub fn (mut self Workspace) open_shared_screen(peer_id u64, mut window Window, mut cx WorkspaceContext) {
	if screen := self.shared_screen_for_peer(peer_id, self.active_pane_id, mut window, mut cx) {
		self.add_item(self.active_pane_id, screen, none, false, true, mut window, mut cx)
	}
}

pub fn (self &Workspace) auto_watch_state() AutoWatch { return self.auto_watch }

pub fn (self &Workspace) next_watched_peer() ?u64 {
	if call := self.active_call {
		if call.video_peer_ids.len > 0 { return call.video_peer_ids[0] }
	}
	return none
}

pub fn (mut self Workspace) toggle_auto_watch(mut window Window, mut cx WorkspaceContext) {
	if self.auto_watch.enabled() {
		self.auto_watch = AutoWatch{ kind: .off }
		cx.notify()
		return
	}
	self.unfollow_in_pane(self.active_pane_id, mut window, mut cx)
	mut sharing := false
	if call := self.active_call { sharing = call.sharing_screen }
	if sharing {
		self.auto_watch = AutoWatch{ kind: .paused }
	} else {
		peer := self.next_watched_peer()
		self.auto_watch = AutoWatch{ kind: .active, watched_peer: peer }
		if peer_id := peer { self.open_shared_screen(peer_id, mut window, mut cx) }
	}
	cx.notify()
}

pub fn (mut self Workspace) handle_auto_watch_video_tracks_changed(peer_id u64, mut window Window, mut cx WorkspaceContext) {
	if self.auto_watch.kind != .active { return }
	mut sharing := false
	if call := self.active_call { sharing = peer_id in call.video_peer_ids }
	should_watch := sharing && self.auto_watch.watched_peer == none
	stopped := self.auto_watch.watched_peer == ?u64(peer_id) && !sharing
	if should_watch || stopped {
		next_peer := if should_watch { ?u64(peer_id) } else { self.next_watched_peer() }
		self.auto_watch = AutoWatch{ kind: .active, watched_peer: next_peer }
		if next := next_peer { self.open_shared_screen(next, mut window, mut cx) }
	}
}

pub fn (mut self Workspace) handle_auto_watch_local_share_stopped(mut window Window, mut cx WorkspaceContext) {
	if self.auto_watch.kind != .paused { return }
	peer := self.next_watched_peer()
	self.auto_watch = AutoWatch{ kind: .active, watched_peer: peer }
	if id := peer { self.open_shared_screen(id, mut window, mut cx) }
}
