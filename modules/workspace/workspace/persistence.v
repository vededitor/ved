// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (mut self Workspace) on_window_activation_changed(mut window Window, mut cx WorkspaceContext) {
	if window.active {
		if id := self.database_id {
			cx.emit('database.update_timestamp', self.id, {
				'database_id': id.value.str()
			})
		}
	} else {
		// When the window is deactivated, flush deferred saves: focus left the window.
		self.flush_deferred_saves(mut window, mut cx)
		for pane in self.panes {
			if item := pane.active_item() { cx.emit('item.workspace_deactivated', item.id, {}) }
			for item in pane.items {
				if item.autosave in ['on_window_change', 'on_focus_change'] {
					cx.emit('pane.autosave_item', item.id, {
						'project_id': self.project.id.str()
					})
				}
			}
		}
	}
}

pub fn (self &Workspace) active_call() ?ActiveCall {
	if call := self.active_call { return call.clone() }
	return none
}

pub fn (self &Workspace) active_global_call() ?ActiveCall {
	return self.active_call()
}

pub fn (mut self Workspace) on_active_call_event(event ActiveCallEvent, mut window Window, mut cx WorkspaceContext) {
	match event.kind {
		.participant_location_changed {
			self.leader_updated(CollaboratorId.from_peer(event.participant_id), mut window, mut cx)
		}
		.remote_video_tracks_changed {
			self.leader_updated(CollaboratorId.from_peer(event.participant_id), mut window, mut cx)
			self.handle_auto_watch_video_tracks_changed(event.participant_id, mut window, mut cx)
		}
		.local_screen_share_started {
			if self.auto_watch.kind == .active {
				self.auto_watch.kind = .paused
				cx.notify()
			}
		}
		.local_screen_share_stopped {
			self.handle_auto_watch_local_share_stopped(mut window, mut cx)
		}
		.room_left {
			if self.auto_watch.enabled() {
				self.auto_watch.kind = .off
				cx.notify()
			}
		}
	}
}

pub fn (self &Workspace) database_id() ?WorkspaceId { return self.database_id }

pub fn (self &Workspace) session_id() ?string {
	if id := self.session_id { return id.clone() }
	return none
}

pub fn (self &Workspace) save_window_bounds(mut window Window, mut cx WorkspaceContext) u64 {
	display := window.display_uuid or { return 0 }
	if display == '' { return 0 }
	task := cx.allocate_id()
	paths := self.root_paths()
	if paths.len == 0 {
		cx.persistence.default_bounds = window.bounds
		cx.persistence.default_display = display.clone()
		cx.emit('persistence.write_default_window_bounds', task, {
			'display': display.clone()
		})
	}
	if id := self.database_id {
		cx.persistence.native_windows[id.value] = NativeWindowState{ display: display.clone(), state: window.native_state }
		if mut saved := cx.persistence.workspaces[id.value] {
			saved.window_bounds = window.bounds
			saved.display = display.clone()
			cx.persistence.workspaces[id.value] = saved.clone()
		}
		cx.emit('database.set_window_open_status', task, {
			'database_id': id.value.str()
			'display':     display.clone()
		})
	} else {
		cx.persistence.default_bounds = window.bounds
		cx.persistence.default_display = display.clone()
		cx.emit('persistence.write_default_window_bounds', task, {
			'display': display.clone()
		})
	}
	return task
}

// Bypass serialization throttles and write workspace/item state immediately.
// The returned task IDs must complete before the caller exits the process.
pub fn (mut self Workspace) flush_serialization(mut window Window, mut cx WorkspaceContext) []u64 {
	self.serialization.scheduled_at = none
	self.serialization.serialize_task = none
	self.serialization.bounds_save_task = none
	mut seen := map[u64]bool{}
	mut tasks := []u64{}
	for pane in self.panes {
		for item in pane.items {
			if !item.serializable || seen[item.id] { continue }
			seen[item.id] = true
			task := cx.allocate_id()
			cx.emit('item.serialize', task, {
				'item_id':       item.id.str()
				'workspace_id':  self.id.str()
				'closing':       'false'
				'error_context': 'flushing serialization of item ${item.id}'
			})
			tasks << task
		}
	}
	bound_task := self.save_window_bounds(mut window, mut cx)
	if bound_task != 0 { tasks << bound_task }
	serialize_task := self.serialize_workspace_internal(mut window, mut cx)
	if serialize_task != 0 { tasks << serialize_task }
	return tasks
}

pub fn (self &Workspace) root_paths() []string {
	mut paths := []string{}
	for tree in self.project.worktrees { if tree.visible { paths << tree.abs_path.clone() } }
	return paths
}

pub fn (mut self Workspace) notify_wsl_path(distro string, path string, mut cx WorkspaceContext) {
	cx.emit('notification.show', self.id, {
		'id':              'OpenInWsl'
		'message':         '`${path}` is inside a WSL filesystem, some features may not work unless you open it with WSL remote'
		'primary_message': 'Open in WSL'
		'icon':            'FolderOpen'
		'action':          'remote.OpenWslPath'
		'distro':          distro
		'path':            path
	})
}

pub fn (mut self Workspace) remove_panes(group PaneGroup, mut window Window, mut cx WorkspaceContext) {
	for id in group.pane_ids { self.force_remove_pane(id, none, mut window, mut cx) }
}

pub fn (mut self Workspace) remove_from_session(mut window Window, mut cx WorkspaceContext) u64 {
	self.session_id = none
	return self.serialize_workspace_internal(mut window, mut cx)
}

pub fn (mut self Workspace) force_remove_pane(pane_id u64, focus_on ?u64, mut window Window, mut cx WorkspaceContext) {
	removing_active := self.active_pane_id == pane_id
	self.panes = self.panes.filter(it.id != pane_id)
	if focus := focus_on {
		if removing_active { self.set_active_pane(focus, mut window, mut cx) }
		for pane in self.panes { if pane.id == focus { window.focus_id = pane.focus_id } }
	} else if removing_active && self.panes.len > 0 {
		fallback := self.panes.last()
		self.set_active_pane(fallback.id, mut window, mut cx)
		if !self.has_active_modal() { window.focus_id = fallback.focus_id }
	}
	if previous := self.last_active_center_pane {
		if previous == pane_id { self.last_active_center_pane = none }
	}
	cx.notify()
}

pub fn (mut self Workspace) serialize_workspace(mut window Window, mut cx WorkspaceContext) {
	if self.serialization.scheduled_at == none {
		self.serialization.scheduled_at = cx.now_ms + serialization_throttle_time_ms
		cx.emit('timer.serialize_workspace', self.id, {
			'deadline_ms': (cx.now_ms + serialization_throttle_time_ms).str()
			'window_id':   window.id.str()
		})
	}
}

pub fn (mut self Workspace) complete_serialization_timer(mut window Window, mut cx WorkspaceContext) {
	deadline := self.serialization.scheduled_at or { return }
	if cx.now_ms < deadline { return }
	task := self.serialize_workspace_internal(mut window, mut cx)
	self.serialization.serialize_task = task
	self.serialization.scheduled_at = none
}

pub fn build_serialized_pane_group(group PaneGroup, panes []Pane, window Window) SerializedPaneGroup {
	mut by_id := map[u64]SerializedPaneGroup{}
	for pane in panes {
		by_id[pane.id] = SerializedPaneGroup{ pane_id: pane.id, pane: serialize_pane_handle(pane, window) }
	}
	if group.pane_ids.len == 0 { return SerializedPaneGroup{} }
	mut root := by_id[group.pane_ids[0]].clone()
	// Rebuild the split tree from its ordered split operations. Each operation
	// replaces its source leaf, retaining both axis and relative insertion side.
	for split in group.splits {
		if split.origin_id !in by_id || split.pane_id !in by_id { continue }
		leaf := by_id[split.pane_id].clone()
		root = replace_serialized_leaf(root, split.origin_id, leaf, split.direction)
	}
	if group.splits.len == 0 && group.pane_ids.len > 1 {
		root = SerializedPaneGroup{ is_group: true, axis: 'horizontal', children: group.pane_ids.map(by_id[it].clone()) }
	}
	root.flexes = group.pane_ids.map(group.flexes[it])
	return root
}

fn replace_serialized_leaf(root &SerializedPaneGroup, origin u64, leaf &SerializedPaneGroup, direction SplitDirection) SerializedPaneGroup {
	if !root.is_group && root.pane_id == origin {
		mut children := []SerializedPaneGroup{}
		if direction in [.left, .up] {
			children << leaf.clone()
			children << root.clone()
		} else {
			children << root.clone()
			children << leaf.clone()
		}
		return SerializedPaneGroup{
			is_group: true
			axis:     if direction in [.left, .right] {
				'horizontal'
			} else {
				'vertical'
			}
			children: children
		}
	}
	mut children := []SerializedPaneGroup{}
	for child in root.children {
		children << replace_serialized_leaf(child.clone(), origin, leaf.clone(), direction)
	}
	return SerializedPaneGroup{ pane_id: root.pane_id, is_group: root.is_group, axis: root.axis.clone(), children: children, flexes: root.flexes.clone(), pane: root.pane.clone() }
}

pub fn build_serialized_docks(self &Workspace) DockStructure {
	return self.capture_dock_state()
}

fn merge_saved_rows(current []SavedRow, saved []SavedRow) []SavedRow {
	mut rows := current.clone()
	for old in saved {
		if !rows.any(it.path == old.path && it.row == old.row) { rows << old.clone() }
	}
	return rows
}

fn merge_restoring_panes(saved SerializedPaneGroup, current SerializedPaneGroup) SerializedPaneGroup {
	mut result := saved.clone()
	mut saved_ids := []u64{}
	collect_serialized_item_ids(saved, mut saved_ids)
	mut extra := current.clone()
	remove_serialized_item_ids(mut extra, saved_ids)
	if serialized_group_has_items(extra) {
		result = SerializedPaneGroup{
			is_group: true
			axis:     'horizontal'
			children: [
				result.clone(),
				extra.clone(),
			]
		}
	}
	return result
}

fn collect_serialized_item_ids(group SerializedPaneGroup, mut ids []u64) {
	for item in group.pane.items { ids << item.item_id }
	for child in group.children { collect_serialized_item_ids(child, mut ids) }
}

fn remove_serialized_item_ids(mut group SerializedPaneGroup, ids []u64) {
	group.pane.items = group.pane.items.filter(it.item_id !in ids)
	for mut child in group.children { remove_serialized_item_ids(mut child, ids) }
}

fn serialized_group_has_items(group &SerializedPaneGroup) bool {
	if group.pane.items.len > 0 { return true }
	for child in group.children { if serialized_group_has_items(child) { return true } }
	return false
}

pub fn (mut self Workspace) serialize_workspace_internal(mut window Window, mut cx WorkspaceContext) u64 {
	id := self.database_id or { return 0 }
	location := self.workspace_location()
	task := cx.allocate_id()
	if location.valid {
		mut bookmarks := self.project.bookmarks.clone()
		mut breakpoints := self.project.breakpoints.clone()
		mut center := build_serialized_pane_group(self.center, self.panes, window)
		mut docks := build_serialized_docks(self)
		if restoring := self.restoring_from {
			if self.restoring_workspace {
				center = merge_restoring_panes(restoring.center_group, center)
				docks = restoring.docks.clone()
				bookmarks = merge_saved_rows(bookmarks, restoring.bookmarks)
			}
			breakpoints = merge_saved_rows(breakpoints, restoring.breakpoints)
		}
		if location.paths.len == 0 && location.location.remote == none {
			cx.persistence.default_docks = docks.clone()
			cx.emit('persistence.write_default_dock_state', task, {})
		}
		snapshot := SerializedWorkspace{ id: id, location: location.location.clone(), paths: location.paths.clone(), identity_paths: self.root_paths(), center_group: center, window_bounds: window.bounds, docks: docks, centered_layout: self.centered_layout, session_id: self.session_id(), bookmarks: bookmarks, breakpoints: breakpoints, window_id: window.id, user_toolchains: self.project.user_toolchains.clone(), recent_navigation_history: self.persisted_recent_navigation_history.clone(), path_style: self.project.path_style }
		self.serialization.last_snapshot = snapshot.clone()
		cx.persistence.workspaces[id.value] = snapshot.clone()
		cx.emit('database.save_workspace', task, {
			'database_id':  id.value.str()
			'workspace_id': self.id.str()
		})
	} else {
		// Save dock state for empty non-local workspaces.
		cx.persistence.default_docks = build_serialized_docks(self)
		cx.emit('persistence.write_default_dock_state', task, {})
	}
	return task
}

pub fn (self &Workspace) workspace_location() WorkspaceLocation {
	paths := self.root_paths()
	if remote := self.project.remote_connection {
		return WorkspaceLocation{ valid: true, location: SerializedWorkspaceLocation{ remote: remote.clone() }, paths: paths }
	}
	if self.project.local { return WorkspaceLocation{ valid: true, paths: paths } }
	return WorkspaceLocation{}
}

pub fn (self &Workspace) update_history(mut cx WorkspaceContext) {
	id := self.database_id or { return }
	if !self.project.local { return }
	cx.emit('history.update', self.id, {
		'database_id': id.value.str()
		'paths':       self.root_paths().join('\n')
	})
}

pub fn (mut self Workspace) serialize_items(mut cx WorkspaceContext) {
	if cx.now_ms < self.serialization.items_resume_at { return }
	count := if self.serialization.serializable_items.len < 200 {
		self.serialization.serializable_items.len
	} else {
		200
	}
	if count == 0 { return }
	items := self.serialization.serializable_items[..count].clone()
	self.serialization.serializable_items.delete_many(0, count)
	mut seen := map[u64]bool{}
	// Move the item references into individual tasks; do not retain them while sleeping.
	for item in items {
		if seen[item.id] { continue }
		seen[item.id] = true
		cx.emit('item.serialize', cx.allocate_id(), {
			'item_id':      item.id.str()
			'workspace_id': self.id.str()
			'closing':      'false'
		})
	}
	self.serialization.items_resume_at = cx.now_ms + serialization_throttle_time_ms
	cx.emit('timer.serialize_items', self.id, {
		'deadline_ms': self.serialization.items_resume_at.str()
	})
}

pub fn (mut self Workspace) enqueue_item_serialization(item Item) ! {
	if !self.serialization.serialization_channel_open {
		return error('failed to send serializable item over channel: channel closed')
	}
	self.serialization.serializable_items << item.clone()
}

pub fn (mut self Workspace) load_workspace(serialized SerializedWorkspace, paths []?ProjectPath, mut window Window, mut cx WorkspaceContext) ![]PathOpenResult {
	self.persisted_recent_navigation_history = serialized.recent_navigation_history.clone()
	self.restoring_workspace = true
	// Traverse the splits tree and add its panes/items using the external
	// SerializedPaneGroup.deserialize completion supplied by the host.
	result := cx.persistence.restored_panes[serialized.id.value] or {
		cx.emit('pane_group.deserialize', self.id, {
			'database_id': serialized.id.value.str()
		})
		return error('workspace deserialization pending')
	}
	mut items_by_path := map[string]Item{}
	mut item_ids_by_kind := map[string][]u64{}
	for pane in result.panes {
		for item in pane.items {
			if item.serializable { item_ids_by_kind[item.kind] << item.id }
			if path := item.project_path { items_by_path[path.key()] = item.clone() }
		}
	}
	mut opened := []PathOpenResult{}
	for maybe_path in paths {
		if path := maybe_path {
			if path.key() in items_by_path {
				item := items_by_path[path.key()].clone()
				opened << PathOpenResult{ path: path.path, item: item.clone() }
				items_by_path.delete(path.key())
			} else {
				opened << PathOpenResult{ path: path.path }
			}
		} else {
			opened << PathOpenResult{}
		}
	}
	// Remove the old center panes, keeping any items opened during restoration.
	if result.available {
		item_in_use := self.active_item()
		mut items_opened := []Item{}
		if self.restoring_from != none {
			for pane in self.panes {
				if pane.id in self.center.pane_ids { items_opened << pane.items.clone() }
			}
		}
		for pane in result.panes {
			if !self.panes.any(it.id == pane.id) { self.panes << pane.clone() }
		}
		old_group := self.center.clone()
		self.remove_panes(old_group, mut window, mut cx)
		// Swap the workspace center group.
		self.center = result.center.clone()
		for pane in result.panes {
			if !self.panes.any(it.id == pane.id) { self.panes << pane.clone() }
		}
		active_id := result.active_pane_id or {
			if result.center.pane_ids.len > 0 {
				result.center.pane_ids[0]
			} else {
				u64(0)
			}
		}
		self.set_active_pane(active_id, mut window, mut cx)
		if result.active_pane_id != none {
			for pane in self.panes { if pane.id == active_id { window.focus_id = pane.focus_id } }
		}
		mut kept_in_use := ?Item(none)
		for item in items_opened {
			mut restored := ?Item(none)
			if path := item.project_path {
				for pane in self.panes {
					for other in pane.items {
						if other_path := other.project_path {
							if other_path.key() == path.key() { restored = other.clone() }
						}
					}
				}
			}
			was_restored := restored != none
			kept := restored or { item.clone() }
			if !was_restored {
				if kept.serializable && kept.kind in item_ids_by_kind {
					item_ids_by_kind[kept.kind] << kept.id
				}
				for mut pane in self.panes {
					if pane.id == self.active_pane_id { pane.items << kept.clone() }
				}
			}
			if active := item_in_use {
				if active.id == item.id { kept_in_use = kept.clone() }
			}
		}
		if kept := kept_in_use {
			self.activate_item(kept.id, true, true, mut window, mut cx)
		}
	}
	for mut dock in self.docks {
		data := match dock.position {
			.left { serialized.docks.left.clone() }
			.right { serialized.docks.right.clone() }
			.bottom { serialized.docks.bottom.clone() }
		}
		dock.open = data.open
		dock.size = data.size
		if key := data.active_panel {
			for panel in dock.panels { if panel.key == key { dock.active_panel_id = panel.id } }
		}
		for mut panel in dock.panels {
			panel.zoomed = data.zoom && panel.id == dock.active_panel_id
		}
		cx.emit('dock.restore_serialized_state', dock.id, {
			'workspace_id': self.id.str()
		})
	}
	self.restoring_workspace = false
	cx.notify()
	self.project.bookmarks = serialized.bookmarks.clone()
	self.project.breakpoints = serialized.breakpoints.clone()
	cx.emit('bookmarks.load_serialized', self.project.id, {})
	cx.emit('breakpoints.load_serialized', self.project.id, {})
	self.restoring_from = none
	// Item IDs are not stable. Delete unloaded DB entries to prevent growth;
	// loaded items have already been saved after being added to the workspace.
	for kind, ids in item_ids_by_kind {
		SerializableItemRegistry.cleanup(kind, serialized.id, ids.clone(), mut window, mut cx) or { cx.log_error(err.msg()) }
	}
	// Serialize ourselves so timestamps and pane/item changes are replicated.
	self.serialize_workspace_internal(mut window, mut cx)
	// Mark the window edited if dirty items were restored.
	self.update_window_edited(mut window, mut cx)
	return opened
}

pub fn serialize_pane_handle(pane &Pane, window &Window) SerializedPane {
	mut pinned_count := pane.pinned_count
	mut items := []SerializedItem{}
	// Pinned tabs lead the pane. Shrink their count for every omitted pinned
	// item, or a formerly unpinned tab would be pinned on the next restore.
	for index, item in pane.items {
		if !item.serializable {
			if index < pane.pinned_count { pinned_count-- }
			continue
		}
		items << SerializedItem{ kind: item.kind.clone(), item_id: item.id, active: item.id == pane.active_item_id, preview: item.preview }
	}
	return SerializedPane{ items: items, active: pane.contains_focus(window.focus_id), pinned_count: pinned_count }
}
