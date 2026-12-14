// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (self &Workspace) recently_activated_items() map[u64]u64 {
	mut history := map[u64]u64{}
	for pane in self.panes {
		for entry in pane.activation_history {
			if entry.entity_id !in history || entry.timestamp > history[entry.entity_id] {
				history[entry.entity_id] = entry.timestamp
			}
		}
	}
	return history
}

pub fn (self &Workspace) recent_active_item_by_type(kind string) ?Item {
	mut found := ?Item(none)
	mut timestamp := u64(0)
	for pane in self.panes {
		for entry in pane.activation_history {
			if entry.timestamp <= timestamp { continue }
			for item in pane.items {
				if item.id == entry.entity_id && (item.kind == kind || item.wrapped_kind == kind) {
					mut typed := item.clone()
					if item.kind != kind { typed.id = item.wrapped_id }
					found = typed
					timestamp = entry.timestamp
					break
				}
			}
		}
	}
	return found
}

pub fn (self &Workspace) recent_navigation_history_iter() []NavigationPath {
	mut history := map[string]NavigationPath{}
	mut newest_worktree := map[string]u64{}
	for pane in self.panes {
		mut entries := pane.navigation_history.clone()
		entries << pane.forward_history
		entries << pane.closed_history
		for entry in entries {
			if path := entry.project_path {
				if absolute := entry.abs_path {
					if path.worktree_id > newest_worktree[absolute] {
						newest_worktree[absolute] = path.worktree_id
					}
				}
				key := path.key()
				if key !in history || entry.timestamp > history[key].timestamp {
					history[key] = NavigationPath{ project_path: path.clone(), abs_path: entry.abs_path, timestamp: entry.timestamp }
				}
			}
		}
		if item := pane.active_item() {
			if path := item.project_path {
				absolute := self.project.absolute_path(path)
				if value := absolute {
					if path.worktree_id > newest_worktree[value] {
						newest_worktree[value] = path.worktree_id
					}
				}
				history[path.key()] = NavigationPath{ project_path: path.clone(), abs_path: absolute, timestamp: ~u64(0) }
			}
		}
	}
	mut recent := history.values()
	recent.sort(a.timestamp > b.timestamp)
	mut result := []NavigationPath{}
	mut seen := map[string]bool{}
	for entry in recent {
		if absolute := entry.abs_path {
			if newest_worktree[absolute] != entry.project_path.worktree_id { continue }
		}
		if self.is_deleted_history_path(entry.project_path) { continue }
		seen[entry.project_path.key()] = true
		result << entry
	}
	for absolute in self.persisted_recent_navigation_history {
		if path := self.project.project_path_for_absolute_path(absolute) {
			if path.key() !in seen && !self.is_deleted_history_path(path) {
				seen[path.key()] = true
				result << NavigationPath{ project_path: path, abs_path: absolute.clone() }
			}
		}
	}
	return result
}

pub fn (self &Workspace) recent_navigation_history(limit ?int) []NavigationPath {
	mut result := self.recent_navigation_history_iter()
	if cap := limit {
		if cap >= 0 && cap < result.len { result = result[..cap].clone() }
	}
	return result
}

pub fn (mut self Workspace) clear_navigation_history(mut window Window, mut cx WorkspaceContext) {
	for mut pane in self.panes {
		pane.navigation_history.clear()
		pane.forward_history.clear()
		pane.closed_history.clear()
	}
	self.persisted_recent_navigation_history.clear()
	self.last_active_project_path = none
	self.serialize_workspace(mut window, mut cx)
}

pub fn (self &Workspace) is_deleted_history_path(path &ProjectPath) bool {
	if !self.project.open_buffer_deleted[path.key()] { return false }
	if tree := self.project.worktree_for_id(path.worktree_id) {
		return history_path_is_removed(tree, path.path)
	}
	return false
}

pub fn history_path_is_removed(tree &Worktree, path &string) bool {
	if _ := tree.entry_for_path(path) { return false }
	for excluded in tree.excluded_paths { if path_under(path, excluded) { return false } }
	mut ancestor := path.clone()
	for {
		index := ancestor.last_index('/') or { -1 }
		ancestor = if index < 0 { '' } else { ancestor[..index].clone() }
		if entry := tree.entry_for_path(ancestor) { return !entry.unloaded }
		if ancestor == '' { break }
	}
	return true
}

pub fn (mut self Workspace) remove_deleted_navigation_history(worktree_id u64, changes []PathChange, mut cx WorkspaceContext) {
	tree := self.project.worktree_for_id(worktree_id) or { return }
	mut removed := []string{}
	for change in changes {
		if change.kind != .removed { continue }
		if _ := tree.entry_for_id(change.entry_id) { continue }
		if history_path_is_removed(tree, change.path) { removed << change.path }
	}
	if removed.len == 0 { return }
	mut entries := self.recent_navigation_history_iter()
	for absolute in self.persisted_recent_navigation_history {
		if path := self.project.project_path_for_absolute_path(absolute) {
			entries << NavigationPath{ project_path: path, abs_path: absolute.clone() }
		}
	}
	mut paths := map[string]bool{}
	mut absolutes := map[string]bool{}
	for entry in entries {
		path := entry.project_path
		if path.worktree_id != worktree_id { continue }
		if _ := tree.entry_for_path(path.path) { continue }
		mut affected := false
		for removed_path in removed {
			if path_under(path.path, removed_path) {
				affected = true
				break
			}
		}
		if !affected { continue }
		if absolute := self.project.absolute_path(path) {
			paths[path.key()] = true
			absolutes[absolute] = true
		}
	}
	if paths.len == 0 { return }
	self.persisted_recent_navigation_history = self.persisted_recent_navigation_history.filter(it !in absolutes)
	for mut pane in self.panes {
		pane.navigation_history = filter_navigation_paths(pane.navigation_history, paths)
		pane.forward_history = filter_navigation_paths(pane.forward_history, paths)
		pane.closed_history = filter_navigation_paths(pane.closed_history, paths)
	}
	if last := self.last_active_project_path {
		if last.key() in paths { self.last_active_project_path = none }
	}
	cx.notify()
}

fn filter_navigation_paths(entries []NavigationEntry, removed &map[string]bool) []NavigationEntry {
	mut result := []NavigationEntry{}
	for entry in entries {
		if path := entry.project_path {
			if path.key() in removed { continue }
		}
		result << entry.clone()
	}
	return result
}

pub fn (mut self Workspace) rename_persisted_navigation_history_paths(old_path string, new_path string) bool {
	mut changed := false
	for mut path in self.persisted_recent_navigation_history {
		if suffix := strip_path_prefix(path, old_path) {
			renamed := path_join(new_path, suffix)
			if path != renamed {
				path = renamed
				changed = true
			}
		}
	}
	if changed {
		mut seen := map[string]bool{}
		mut unique := []string{}
		for path in self.persisted_recent_navigation_history {
			if path !in seen {
				seen[path] = true
				unique << path
			}
		}
		self.persisted_recent_navigation_history = unique
	}
	return changed
}

pub fn (mut self Workspace) remember_navigation_history_path(path ProjectPath) bool {
	if self.restoring_workspace { return false }
	absolute := self.project.absolute_path(path) or { return false }
	self.last_active_project_path = path.clone()
	if self.persisted_recent_navigation_history.len > 0 && self.persisted_recent_navigation_history[0] == absolute {
		return false
	}
	self.persisted_recent_navigation_history = self.persisted_recent_navigation_history.filter(it != absolute)
	self.persisted_recent_navigation_history.insert(0, absolute)
	if self.persisted_recent_navigation_history.len > max_recent_selections {
		self.persisted_recent_navigation_history = self.persisted_recent_navigation_history[..max_recent_selections].clone()
	}
	return true
}

pub fn (mut self Workspace) navigate_history(pane_id u64, mode NavigationMode, mut window Window, mut cx WorkspaceContext) {
	self.navigate_history_impl(pane_id, mode, none, mut window, mut cx)
}

pub fn (mut self Workspace) navigate_tag_history(pane_id u64, mode TagNavigationMode, mut window Window, mut cx WorkspaceContext) {
	self.navigate_history_impl(pane_id, .normal, mode, mut window, mut cx)
}

pub fn (mut self Workspace) navigate_history_impl(pane_id u64, mode NavigationMode, tag_mode ?TagNavigationMode, mut window Window, mut cx WorkspaceContext) {
	index := self.pane_index(pane_id) or { return }
	window.focus_id = self.panes[index].focus_id
	for {
		entry := self.pop_navigation_entry(index, mode, tag_mode) or { return }
		// Retrieve the weak item handle from the history. IDs can outlive items.
		if item_index := self.panes[index].item_index(entry.item_id) {
			// If the item is still present in this pane, then activate it.
			previous := self.panes[index].active_item_id
			self.panes[index].history_mode = mode
			self.activate_pane_item(index, item_index, true, true, mut window, mut cx)
			self.panes[index].history_mode = .normal
			mut navigated := previous != self.panes[index].active_item_id
			if data := entry.data {
				navigated = navigated || self.panes[index].items[item_index].navigation_data != data
				self.panes[index].items[item_index].navigation_data = data.clone()
				cx.emit('item.navigate', entry.item_id, {
					'data': data
				})
			}
			if navigated { return }
			continue
		}
		// Reopen an expired item using its saved project path, then its absolute path.
		if path := entry.project_path {
			loaded := self.load_path(path, mut window, mut cx) or {
				if err.msg() == 'project item load pending' {
					self.item_ops.opens << PendingOpen{ path: path.clone(), pane_id: pane_id, focus_item: true, allow_preview: entry.is_preview, activate: true, navigation: entry.clone(), navigation_mode: mode }
					return
				}
				self.complete_history_load(pane_id, entry, mode, none, err.msg(), mut window, mut cx)
				return
			}
			self.complete_history_load(pane_id, entry, mode, loaded.item, '', mut window, mut cx)
			return
		}
	}
}

fn (mut self Workspace) pop_navigation_entry(pane_index int, mode NavigationMode, tag_mode ?TagNavigationMode) ?NavigationEntry {
	if tag := tag_mode {
		mut found := -1
		if tag == .previous {
			for i := self.panes[pane_index].navigation_history.len - 1; i >= 0; i-- {
				if self.panes[pane_index].navigation_history[i].tag != '' {
					found = i
					break
				}
			}
		} else {
			for i, entry in self.panes[pane_index].navigation_history {
				if entry.tag != '' {
					found = i
					break
				}
			}
		}
		if found < 0 { return none }
		entry := self.panes[pane_index].navigation_history[found].clone()
		self.panes[pane_index].navigation_history.delete(found)
		return entry
	}
	return match mode {
		.going_forward {
			if self.panes[pane_index].forward_history.len == 0 { return none }
			self.panes[pane_index].forward_history.pop()
		}
		.reopening_closed_item {
			if self.panes[pane_index].closed_history.len == 0 { return none }
			self.panes[pane_index].closed_history.pop()
		}
		else {
			if self.panes[pane_index].navigation_history.len == 0 { return none }
			self.panes[pane_index].navigation_history.pop()
		}
	}
}

fn (mut self Workspace) complete_history_load(pane_id u64, entry &NavigationEntry, mode NavigationMode, loaded ?Item, load_error string, mut window Window, mut cx WorkspaceContext) {
	index := self.pane_index(pane_id) or { return }
	previous := self.panes[index].active_item_id
	mut item := loaded
	if item == none {
		// Fall back to the absolute path when an external file's worktree expired.
		if absolute := entry.abs_path {
			opened := self.open_abs_path(absolute.clone(), OpenOptions{ visible: .none }, mut window, mut cx) or {
				if err.msg() in ['project item load pending', 'worktree creation pending'] {
					self.item_ops.navigation_fallbacks << PendingNavigationFallback{ pane_id: pane_id, entry: entry.clone(), mode: mode, absolute_path: absolute.clone(), project_error: load_error.clone() }
					return
				}
				cx.emit('log.error', self.id, {
					'message': 'Failed to navigate history: ${load_error} and ${err.msg()}'
				})
				self.navigate_history(pane_id, mode, mut window, mut cx)
				return
			}
			item = opened
		}
	}
	if mut value := item {
		self.panes[index].history_mode = mode
		mut navigated := previous != value.id
		if data := entry.data {
			navigated = navigated || value.navigation_data != data
			value.navigation_data = data.clone()
			cx.emit('item.navigate', value.id, {
				'data': data
			})
		}
		self.add_item(pane_id, value, none, true, true, mut window, mut cx)
		self.panes[index].history_mode = .normal
		if navigated { return }
	}
	self.navigate_history(pane_id, mode, mut window, mut cx)
}

pub fn (mut self Workspace) resume_navigation_fallbacks(mut window Window, mut cx WorkspaceContext) {
	requests := self.item_ops.navigation_fallbacks.clone()
	self.item_ops.navigation_fallbacks.clear()
	for request in requests {
		path := self.project.project_path_for_absolute_path(request.absolute_path) or {
			self.item_ops.navigation_fallbacks << request
			continue
		}
		loaded := self.project.path_loads[path.key()] or {
			self.item_ops.navigation_fallbacks << request
			continue
		}
		if loaded.error != '' {
			cx.emit('log.error', self.id, {
				'message': 'Failed to navigate history: ${request.project_error} and ${loaded.error}'
			})
			self.navigate_history(request.pane_id, request.mode, mut window, mut cx)
		} else {
			self.complete_history_load(request.pane_id, request.entry, request.mode, loaded.item, '', mut window, mut cx)
		}
	}
}

pub fn (mut self Workspace) go_back(pane_id u64, mut window Window, mut cx WorkspaceContext) {
	self.navigate_history(pane_id, .going_back, mut window, mut cx)
}

pub fn (mut self Workspace) go_forward(pane_id u64, mut window Window, mut cx WorkspaceContext) {
	self.navigate_history(pane_id, .going_forward, mut window, mut cx)
}

pub fn (mut self Workspace) reopen_closed_item(mut window Window, mut cx WorkspaceContext) {
	self.navigate_history(self.active_pane_id, .reopening_closed_item, mut window, mut cx)
}
