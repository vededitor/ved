// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Snapshot adapter for unported Pane.remove_item / remove_item_and_focus_on_pane.
// Item callbacks remain host effects. Updating the owned tab/history state here
// prevents stale active IDs, duplicate ownership, and orphaned empty panes.
pub fn (mut self Workspace) detach_item_from_pane(pane_id u64, item_id u64, activate_pane bool, close_if_empty bool, focus_on ?u64, mut window Window, mut cx WorkspaceContext) ?Item {
	index := self.pane_index(pane_id) or { return none }
	item_index := self.panes[index].item_index(item_id) or { return none }
	item := self.panes[index].items[item_index].clone()
	self.panes[index].activation_history = self.panes[index].activation_history.filter(it.entity_id != item_id)
	if item_index < self.panes[index].pinned_count && self.panes[index].pinned_count > 0 {
		self.panes[index].pinned_count--
	}
	mut replacement_id := self.panes[index].active_item_id
	was_active := replacement_id == item_id
	should_activate := activate_pane || self.panes[index].has_focus(window)
	if was_active {
		mut replacement_index := if item_index > 0 { item_index - 1 } else { 0 }
		match self.item_ops.activate_on_close {
			'history' {
				if self.panes[index].activation_history.len > 0 {
					entry := self.panes[index].activation_history.pop()
					if candidate := self.panes[index].item_index(entry.entity_id) {
						replacement_index = candidate
					}
				}
			}
			'neighbour' {
				if self.panes[index].activation_history.len > 0 {
					self.panes[index].activation_history.delete_last()
				}
				if item_index + 1 < self.panes[index].items.len {
					replacement_index = item_index + 1
				}
			}
			else {
				if self.panes[index].activation_history.len > 0 {
					self.panes[index].activation_history.delete_last()
				}
			}
		}
		if self.panes[index].items.len == 1 {
			replacement_id = 0
			if should_activate { window.focus_id = self.panes[index].focus_id }
		} else {
			if replacement_index == item_index {
				replacement_index = if item_index + 1 < self.panes[index].items.len {
					item_index + 1
				} else {
					item_index - 1
				}
			}
			replacement_id = self.panes[index].items[replacement_index].id
			self.activate_pane_item(index, replacement_index, should_activate, should_activate, mut window, mut cx)
		}
	}
	self.panes[index].items.delete(item_index)
	self.panes[index].active_item_id = replacement_id
	for ix in 0 .. self.panes[index].items.len {
		self.panes[index].items[ix].pinned = ix < self.panes[index].pinned_count
	}
	self.panes_by_item.delete(item_id)
	if path := item.project_path {
		absolute := self.project.absolute_path(path)
		self.panes[index].closed_history << NavigationEntry{ item_id: item_id, project_path: path.clone(), abs_path: absolute, timestamp: self.pane_history_timestamp, data: item.navigation_data.clone(), is_preview: item.preview }
	}
	// Do not retain a removed item's preview ownership in the pane snapshot.
	cx.emit('item.deactivated', item_id, {
		'navigation_mode': 'closing_item'
	})
	cx.emit('item.on_removed', item_id, {})
	self.handle_pane_event(pane_id, PaneEvent{ kind: .removed_item, item: item.clone() }, mut window, mut cx)
	if remaining := self.pane_index(pane_id) {
		if self.panes[remaining].items.len == 0 && close_if_empty {
			cx.emit('pane.update_toolbar', pane_id, {})
			self.handle_pane_event(pane_id, PaneEvent{ kind: .remove, focus_on_pane: focus_on }, mut window, mut cx)
		}
	}
	cx.notify()
	return item
}
