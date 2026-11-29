// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (self &Workspace) pane_index(id u64) ?int {
	for index, pane in self.panes { if pane.id == id { return index } }
	return none
}

pub fn (mut self Workspace) activate_pane_item(pane_index int, item_index int, activate_pane bool, focus_item bool, mut window Window, mut cx WorkspaceContext) {
	if pane_index < 0 || pane_index >= self.panes.len || item_index < 0 || item_index >= self.panes[pane_index].items.len {
		return
	}
	id := self.panes[pane_index].items[item_index].id
	self.panes[pane_index].active_item_id = id
	self.pane_history_timestamp++
	self.panes[pane_index].activation_history = self.panes[pane_index].activation_history.filter(it.entity_id != id)
	self.panes[pane_index].activation_history << ActivationEntry{ entity_id: id, timestamp: self.pane_history_timestamp }
	if focus_item { window.focus_id = self.panes[pane_index].items[item_index].focus_id }
	pane_id := self.panes[pane_index].id
	cx.emit('pane.update_toolbar', pane_id, {})
	cx.emit('pane.update_status_bar', pane_id, {})
	self.handle_pane_event(pane_id, PaneEvent{ kind: .activate_item, local: activate_pane, focus_changed: focus_item }, mut window, mut cx)
	cx.notify()
}

pub fn (mut self Workspace) activate_item(item_id u64, activate_pane bool, focus_item bool, mut window Window, mut cx WorkspaceContext) bool {
	for index, pane in self.panes {
		if item_index := pane.item_index(item_id) {
			self.activate_pane_item(index, item_index, activate_pane, focus_item, mut window, mut cx)
			return true
		}
	}
	return false
}

pub fn (mut self Workspace) activate_pane_at_index(action ActivatePane, mut window Window, mut cx WorkspaceContext) {
	if action.index >= 0 && action.index < self.center.pane_ids.len {
		if pane := self.pane_for_entity_id(self.center.pane_ids[action.index]) {
			window.focus_id = pane.focus_id
		}
	} else {
		self.split_and_clone(self.active_pane_id, .right, mut window, mut cx)
	}
}

pub fn (mut self Workspace) move_item_to_pane_at_index(action MoveItemToPane, mut window Window, mut cx WorkspaceContext) {
	mut destination := u64(0)
	if action.destination >= 0 && action.destination < self.center.pane_ids.len {
		destination = self.center.pane_ids[action.destination]
	} else {
		if !action.clone {
			if pane := self.active_pane() {
				if pane.items.len < 2 { return }
			}
		}
		split_off := self.find_pane_in_direction(.right) or { self.active_pane_id }
		destination = self.add_pane(mut window, mut cx)
		self.center.split(split_off, destination, .right)
	}
	if action.clone {
		if item := self.active_item() {
			if item.can_split {
				clone_active_item(mut self, self.active_pane_id, destination, action.focus, mut window, mut cx)
				return
			}
		}
	}
	move_active_item(mut self, self.active_pane_id, destination, action.focus, true, mut window, mut cx)
}

pub fn (mut self Workspace) activate_next_pane(mut window Window, mut cx WorkspaceContext) {
	index := self.center.pane_ids.index(self.active_pane_id)
	if index >= 0 && self.center.pane_ids.len > 0 {
		next := self.center.pane_ids[(index + 1) % self.center.pane_ids.len]
		if pane := self.pane_for_entity_id(next) { window.focus_id = pane.focus_id }
	}
}

pub fn (mut self Workspace) activate_previous_pane(mut window Window, mut cx WorkspaceContext) {
	index := self.center.pane_ids.index(self.active_pane_id)
	if index >= 0 && self.center.pane_ids.len > 0 {
		previous := if index == 0 { self.center.pane_ids.len - 1 } else { index - 1 }
		if pane := self.pane_for_entity_id(self.center.pane_ids[previous]) {
			window.focus_id = pane.focus_id
		}
	}
}

pub fn (mut self Workspace) activate_last_pane(mut window Window, mut cx WorkspaceContext) {
	if self.center.pane_ids.len > 0 {
		if pane := self.pane_for_entity_id(self.center.pane_ids.last()) {
			window.focus_id = pane.focus_id
		}
	}
}

enum DirectionFocusOrigin {
	sidebar
	left_dock
	right_dock
	bottom_dock
	center
}

struct DirectionFocusTarget {
	kind string
	id   u64
}

fn (self &Workspace) open_dock_focus_target(position DockPosition) ?DirectionFocusTarget {
	for dock in self.docks {
		if dock.position == position && dock.open {
			return DirectionFocusTarget{ kind: 'dock', id: dock.id }
		}
	}
	return none
}

fn (self &Workspace) last_center_focus_target() ?DirectionFocusTarget {
	id := self.last_active_center_pane or {
		if self.panes.len == 0 { return none }
		self.panes[0].id
	}
	if pane := self.pane_for_entity_id(id) {
		if pane.items.len > 0 { return DirectionFocusTarget{ kind: 'pane', id: id } }
	}
	return none
}

fn (self &Workspace) sidebar_focus_target() ?DirectionFocusTarget {
	if id := self.sidebar_focus_handle { return DirectionFocusTarget{ kind: 'sidebar', id: id } }
	return none
}

fn first_focus_target(first ?DirectionFocusTarget, second ?DirectionFocusTarget) ?DirectionFocusTarget {
	if target := first { return target }
	return second
}

pub fn (mut self Workspace) activate_pane_in_direction(direction SplitDirection, mut window Window, mut cx WorkspaceContext) {
	mut origin := DirectionFocusOrigin.center
	if sidebar := self.sidebar_focus_handle {
		if window.contains_focus(sidebar) { origin = .sidebar }
	}
	if origin == .center {
		for dock in self.docks {
			if dock.open && dock.has_focus(window) {
				origin = match dock.position {
					.left { .left_dock }
					.right { .right_dock }
					.bottom { .bottom_dock }
				}
				break
			}
		}
	}
	right_sidebar := self.sidebar_on_right
	away := if right_sidebar { SplitDirection.left } else { SplitDirection.right }
	near := if right_sidebar { DockPosition.right } else { DockPosition.left }
	far := if right_sidebar { DockPosition.left } else { DockPosition.right }
	mut target := ?DirectionFocusTarget(none)
	match origin {
		.sidebar {
			if direction == away {
				target = first_focus_target(self.open_dock_focus_target(near), self.last_center_focus_target())
				target = first_focus_target(target, self.open_dock_focus_target(.bottom))
				target = first_focus_target(target, self.open_dock_focus_target(far))
			}
		}
		.center {
			// Prefer the adjacent center pane before crossing into a dock.
			if pane_id := self.find_pane_in_direction(direction) {
				target = DirectionFocusTarget{ kind: 'pane', id: pane_id }
			} else {
				match direction {
					.up {}
					.down { target = self.open_dock_focus_target(.bottom) }
					.left {
						target = self.open_dock_focus_target(.left)
						if !right_sidebar {
							target = first_focus_target(target, self.sidebar_focus_target())
						}
					}
					.right {
						target = self.open_dock_focus_target(.right)
						if right_sidebar {
							target = first_focus_target(target, self.sidebar_focus_target())
						}
					}
				}
			}
		}
		.left_dock {
			match direction {
				.right {
					target = first_focus_target(self.last_center_focus_target(), self.open_dock_focus_target(.bottom))
					target = first_focus_target(target, self.open_dock_focus_target(.right))
				}
				.left {
					if !right_sidebar { target = self.sidebar_focus_target() }
				}
				.down { target = self.open_dock_focus_target(.bottom) }
				.up {}
			}
		}
		.right_dock {
			match direction {
				.left {
					target = first_focus_target(self.last_center_focus_target(), self.open_dock_focus_target(.bottom))
					target = first_focus_target(target, self.open_dock_focus_target(.left))
				}
				.right {
					if right_sidebar { target = self.sidebar_focus_target() }
				}
				.down { target = self.open_dock_focus_target(.bottom) }
				.up {}
			}
		}
		.bottom_dock {
			match direction {
				.up { target = self.last_center_focus_target() }
				.left {
					target = self.open_dock_focus_target(.left)
					if !right_sidebar {
						target = first_focus_target(target, self.sidebar_focus_target())
					}
				}
				.right {
					target = self.open_dock_focus_target(.right)
					if right_sidebar {
						target = first_focus_target(target, self.sidebar_focus_target())
					}
				}
				.down {}
			}
		}
	}
	if chosen := target {
		if chosen.kind == 'sidebar' {
			window.focus_id = chosen.id
		} else if chosen.kind == 'pane' {
			if pane := self.pane_for_entity_id(chosen.id) {
				if item := pane.active_item() {
					window.focus_id = item.focus_id
				} else {
					cx.emit('log.error', self.id, {
						'message': 'Could not find a focus target in ${direction} direction for a pane'
					})
				}
			}
		} else {
			// A dock's panel can already be borrowed by an action handler. Defer
			// focus until that handler returns, preserving the host lease boundary.
			cx.emit('dock.focus_active_panel_deferred', chosen.id, {
				'direction': direction.str()
			})
		}
	}
}

pub fn (mut self Workspace) move_item_to_pane_in_direction(action MoveItemToPaneInDirection, mut window Window, mut cx WorkspaceContext) {
	mut destination := self.find_pane_in_direction(action.direction) or { u64(0) }
	if destination == 0 {
		if !action.clone {
			if pane := self.active_pane() {
				if pane.items.len < 2 { return }
			}
		}
		destination = self.add_pane(mut window, mut cx)
		self.center.split(self.active_pane_id, destination, action.direction)
	}
	if action.clone {
		if item := self.active_item() {
			if item.can_split {
				clone_active_item(mut self, self.active_pane_id, destination, action.focus, mut window, mut cx)
				return
			}
		}
	}
	move_active_item(mut self, self.active_pane_id, destination, action.focus, true, mut window, mut cx)
}

pub fn (self &Workspace) bounding_box_for_pane(pane_id u64) ?Bounds {
	if pane_id !in self.center.pane_ids { return none }
	if pane := self.pane_for_entity_id(pane_id) { return pane.bounds }
	return none
}

pub fn (self &Workspace) find_pane_in_direction(direction SplitDirection) ?u64 {
	return self.find_pane_direction_from(self.active_pane_id, direction)
}

// PaneGroup is an external module. Its host-provided neighbor table takes
// precedence; bounds provide a useful deterministic standalone projection.
fn (self &Workspace) find_pane_direction_from(origin_id u64, direction SplitDirection) ?u64 {
	if id := self.center.directional_neighbors['${origin_id}:${direction}'] { return id }
	origin := self.pane_for_entity_id(origin_id) or { return none }
	ox := origin.bounds.x + origin.bounds.width / 2
	oy := origin.bounds.y + origin.bounds.height / 2
	mut best := ?u64(none)
	mut distance := f32(3.402823e38)
	for pane in self.panes {
		if pane.id == origin_id || pane.id !in self.center.pane_ids { continue }
		x := pane.bounds.x + pane.bounds.width / 2
		y := pane.bounds.y + pane.bounds.height / 2
		valid := match direction {
			.left { x < ox }
			.right { x > ox }
			.up { y < oy }
			.down { y > oy }
		}
		if !valid { continue }
		d := (x - ox) * (x - ox) + (y - oy) * (y - oy)
		if d < distance {
			best = pane.id
			distance = d
		}
	}
	return best
}

pub fn (mut self Workspace) swap_pane_in_direction(direction SplitDirection, mut cx WorkspaceContext) {
	if destination := self.find_pane_in_direction(direction) {
		origin_index := self.center.pane_ids.index(self.active_pane_id)
		destination_index := self.center.pane_ids.index(destination)
		if origin_index >= 0 && destination_index >= 0 {
			self.center.pane_ids[origin_index] = destination
			self.center.pane_ids[destination_index] = self.active_pane_id
			cx.emit('pane_group.swap', self.id, {
				'first':  self.active_pane_id.str()
				'second': destination.str()
			})
			cx.notify()
		}
	}
}

pub fn (mut self Workspace) move_pane_to_border(direction SplitDirection, mut cx WorkspaceContext) {
	index := self.center.pane_ids.index(self.active_pane_id)
	if index < 0 { return }
	front := direction in [.left, .up]
	if (front && index == 0) || (!front && index == self.center.pane_ids.len - 1) { return }
	self.center.pane_ids.delete(index)
	if front {
		self.center.pane_ids.insert(0, self.active_pane_id)
	} else {
		self.center.pane_ids << self.active_pane_id
	}
	cx.emit('pane_group.move_to_border', self.active_pane_id, {
		'direction': direction.str()
	})
	cx.notify()
}

pub fn (mut self Workspace) resize_pane(axis PaneAxis, amount f64, mut window Window, mut cx WorkspaceContext) {
	mut active_dock := ?Dock(none)
	for dock in self.docks {
		if dock.has_focus(window) {
			active_dock = dock.clone()
			break
		}
	}
	if dock := active_dock {
		mut size := dock.size
		if size == none {
			if panel := dock.active_panel() {
				size = panel.size_state.size or { panel.default_size }
			}
		}
		if current := size {
			match dock.position {
				.left { self.resize_left_dock(f32(current + amount), mut window, mut cx) }
				.right { self.resize_right_dock(f32(current + amount), mut window, mut cx) }
				.bottom { self.resize_bottom_dock(f32(current + amount), mut window, mut cx) }
			}
		} else {
			return
		}
	} else {
		cx.emit('pane_group.resize', self.active_pane_id, {
			'axis':   axis.str()
			'amount': amount.str()
			'width':  self.bounds.width.str()
			'height': self.bounds.height.str()
		})
	}
	cx.notify()
}

pub fn (mut self Workspace) reset_pane_sizes(mut cx WorkspaceContext) {
	self.center.flexes.clear()
	cx.emit('pane_group.reset_sizes', self.id, {})
	cx.notify()
}

pub fn (mut self Workspace) handle_pane_focused(pane_id u64, mut window Window, mut cx WorkspaceContext) {
	self.flush_deferred_saves(mut window, mut cx)
	// Status-bar updates are outside the center-pane identity check because
	// terminal panes belong to a dock, not the workspace center.
	cx.emit('status_bar.set_active_pane', self.status_bar_id, {
		'pane_id': pane_id.str()
	})
	if self.active_pane_id != pane_id { self.set_active_pane(pane_id, mut window, mut cx) }
	if self.last_active_center_pane == none { self.last_active_center_pane = pane_id }
	mut dock_to_preserve := ?DockPosition(none)
	for dock in self.docks {
		if panel := dock.active_panel() {
			// Preserve both dock panes and focused panels without a pane handle.
			if panel.pane_id == pane_id || window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id) {
				dock_to_preserve = dock.position
				break
			}
		}
	}
	if maximized := self.maximized_pane {
		if pane_id in self.center.pane_ids && maximized != pane_id { self.maximized_pane = none }
	}
	self.dismiss_zoomed_items_to_reveal(dock_to_preserve, mut window, mut cx)
	if pane := self.pane_for_entity_id(pane_id) {
		self.zoomed = if pane.zoomed { ?u64(pane_id) } else { ?u64(none) }
	} else {
		self.zoomed = none
	}
	self.zoomed_position = none
	cx.emit('workspace.zoom_changed', self.id, {})
	self.update_active_view_for_followers(mut window, mut cx)
	cx.emit('pane.track_alternate_file_items', pane_id, {})
	cx.notify()
}

pub fn (mut self Workspace) set_active_pane(pane_id u64, mut window Window, mut cx WorkspaceContext) {
	self.active_pane_id = pane_id
	self.active_item_path_changed(true, mut window, mut cx)
	self.last_active_center_pane = pane_id
}

pub fn (mut self Workspace) handle_panel_focused(mut window Window, mut cx WorkspaceContext) {
	self.flush_deferred_saves(mut window, mut cx)
	self.update_active_view_for_followers(mut window, mut cx)
}

pub fn (mut self Workspace) flush_deferred_saves(mut window Window, mut cx WorkspaceContext) {
	deferred := self.deferred_save_items.clone()
	self.deferred_save_items.clear()
	for id in deferred {
		item := self.item_by_id(id) or { continue }
		// Skip an item that regained focus before the deferred save ran.
		if window.contains_focus(item.focus_id) { continue }
		cx.emit('pane.autosave_item', id, {
			'project_id': self.project.id.str()
		})
	}
}

pub fn (mut self Workspace) handle_pane_event(pane_id u64, event PaneEvent, mut window Window, mut cx WorkspaceContext) {
	mut serialize := true
	match event.kind {
		.add_item {
			self.panes_by_item[event.item.id] = pane_id
			cx.emit('item.added_to_pane', event.item.id, {
				'workspace_id': self.id.str()
				'pane_id':      pane_id.str()
			})
			cx.emit('workspace.item_added', self.id, {
				'item_id': event.item.id.str()
			})
		}
		.split {
			match event.split_mode {
				.clone_pane { self.split_and_clone(pane_id, event.direction, mut window, mut cx) }
				.empty_pane { self.split_pane(pane_id, event.direction, mut window, mut cx) }
				.move_pane { self.split_and_move(pane_id, event.direction, mut window, mut cx) }
			}
		}
		.join_into_next { self.join_pane_into_next(pane_id, mut window, mut cx) }
		.join_all { self.join_all_panes(mut window, mut cx) }
		.remove { self.remove_pane(pane_id, event.focus_on_pane, mut window, mut cx) }
		.activate_item {
			cx.emit('window.invalidate_character_coordinates', window.id, {})
			cx.emit('pane.track_alternate_file_items', pane_id, {})
			if event.local { self.unfollow_in_pane(pane_id, mut window, mut cx) }
			serialize = event.focus_changed || pane_id != self.active_pane_id
			if pane_id == self.active_pane_id {
				self.active_item_path_changed(event.focus_changed, mut window, mut cx)
				self.update_active_view_for_followers(mut window, mut cx)
			} else if event.local {
				self.set_active_pane(pane_id, mut window, mut cx)
			}
		}
		.user_saved_item {
			cx.emit('workspace.user_saved_item', self.id, {
				'pane_id':     pane_id.str()
				'item_id':     event.item.id.str()
				'save_intent': event.save_intent.str()
			})
			serialize = false
		}
		.change_item_title {
			if pane_id == self.active_pane_id {
				self.active_item_path_changed(false, mut window, mut cx)
				cx.notify()
			}
			serialize = false
		}
		.removed_item {
			mut deleted := event.item.kind == 'InvalidItemView' && event.item.deleted
			if path := event.item.project_path {
				deleted = deleted || self.is_deleted_history_path(path)
			}
			if deleted {
				if index := self.pane_index(pane_id) {
					self.panes[index].navigation_history = self.panes[index].navigation_history.filter(it.item_id != event.item.id)
					self.panes[index].forward_history = self.panes[index].forward_history.filter(it.item_id != event.item.id)
					self.panes[index].closed_history = self.panes[index].closed_history.filter(it.item_id != event.item.id)
				}
			}
			cx.emit('workspace.active_item_changed', self.id, {})
			self.update_window_edited(mut window, mut cx)
			if self.panes_by_item[event.item.id] == pane_id {
				self.panes_by_item.delete(event.item.id)
			}
			cx.emit('workspace.item_removed', self.id, {
				'item_id': event.item.id.str()
			})
		}
		.focus {
			cx.emit('window.invalidate_character_coordinates', window.id, {})
			self.handle_pane_focused(pane_id, mut window, mut cx)
		}
		.zoom_in {
			if pane_id == self.active_pane_id {
				self.maximized_pane = none
				if index := self.pane_index(pane_id) {
					self.panes[index].zoomed = true
					if self.panes[index].has_focus(window) {
						self.zoomed = pane_id
						self.zoomed_position = none
						cx.emit('workspace.zoom_changed', self.id, {})
					}
				}
				cx.notify()
			}
		}
		.zoom_out {
			if index := self.pane_index(pane_id) { self.panes[index].zoomed = false }
			if self.zoomed_position == none {
				self.zoomed = none
				cx.emit('workspace.zoom_changed', self.id, {})
			}
			cx.notify()
		}
		.item_pinned, .item_unpinned {}
	}
	if serialize { self.serialize_workspace(mut window, mut cx) }
}

pub fn (mut self Workspace) unfollow_in_pane(pane_id u64, mut window Window, mut cx WorkspaceContext) ?CollaboratorId {
	leader := self.leader_for_pane(pane_id) or { return none }
	self.unfollow(leader, mut window, mut cx) or {}
	return leader
}

pub fn (mut self Workspace) split_pane(origin_id u64, direction SplitDirection, mut window Window, mut cx WorkspaceContext) u64 {
	id := self.add_pane(mut window, mut cx)
	self.center.split(origin_id, id, direction)
	cx.notify()
	return id
}

pub fn (mut self Workspace) split_and_move(pane_id u64, direction SplitDirection, mut window Window, mut cx WorkspaceContext) {
	pane := self.pane_for_entity_id(pane_id) or { return }
	active := pane.active_item() or { return }
	item := self.detach_item_from_pane(pane_id, active.id, false, false, none, mut window, mut cx) or { return }
	id := self.add_pane(mut window, mut cx)
	self.add_item(id, item, none, true, true, mut window, mut cx)
	self.center.split(pane_id, id, direction)
	cx.notify()
}

pub fn (mut self Workspace) split_and_clone(pane_id u64, direction SplitDirection, mut window Window, mut cx WorkspaceContext) ?u64 {
	pane := self.pane_for_entity_id(pane_id) or { return none }
	item := pane.active_item() or { return none }
	if !item.can_split { return none }
	id := cx.allocate_id()
	self.item_ops.split_clones[id] = PendingSplitClone{ id: id, pane_id: pane_id, direction: direction }
	mut values := {
		'operation_id': id.str()
		'workspace_id': self.id.str()
	}
	if database_id := self.database_id { values['database_id'] = database_id.value.str() }
	cx.emit('item.clone_on_split', item.id, values)
	return id
}

pub fn (mut self Workspace) complete_split_and_clone(operation_id u64, cloned ?Item, mut window Window, mut cx WorkspaceContext) ?u64 {
	operation := self.item_ops.split_clones[operation_id] or { return none }
	self.item_ops.split_clones.delete(operation_id)
	item := cloned or { return none }
	origin := self.pane_for_entity_id(operation.pane_id) or { return none }
	new_id := self.add_pane(mut window, mut cx)
	if index := self.pane_index(new_id) {
		self.panes[index].navigation_history = origin.navigation_history.clone()
		self.panes[index].forward_history = origin.forward_history.clone()
		self.panes[index].closed_history = origin.closed_history.clone()
	}
	self.add_item(new_id, item, none, true, true, mut window, mut cx)
	self.center.split(operation.pane_id, new_id, operation.direction)
	cx.notify()
	return new_id
}

pub fn (mut self Workspace) join_all_panes(mut window Window, mut cx WorkspaceContext) {
	active := self.active_item()
	pane_ids := self.panes.map(it.id)
	for id in pane_ids {
		join_pane_into_active(mut self, self.active_pane_id, id, mut window, mut cx)
	}
	if item := active { self.activate_item(item.id, true, true, mut window, mut cx) }
	cx.notify()
}

pub fn (mut self Workspace) join_pane_into_next(pane_id u64, mut window Window, mut cx WorkspaceContext) {
	mut next := ?u64(none)
	for direction in [SplitDirection.right, .down, .left, .up] {
		if id := self.find_pane_in_direction(direction) {
			next = id
			break
		}
	}
	if destination := next {
		move_all_items(mut self, pane_id, destination, mut window, mut cx)
		cx.notify()
	}
}

pub fn (mut self Workspace) remove_pane(pane_id u64, focus_on ?u64, mut window Window, mut cx WorkspaceContext) {
	if self.center.remove(pane_id) {
		if self.maximized_pane == ?u64(pane_id) { self.maximized_pane = none }
		mut removed_ids := []u64{}
		if pane := self.pane_for_entity_id(pane_id) { removed_ids = pane.items.map(it.id) }
		self.force_remove_pane(pane_id, focus_on, mut window, mut cx)
		self.unfollow_in_pane(pane_id, mut window, mut cx)
		self.last_leaders_by_pane.delete(pane_id)
		for id in removed_ids { self.panes_by_item.delete(id) }
		cx.notify()
	} else {
		self.active_item_path_changed(true, mut window, mut cx)
	}
	cx.emit('workspace.pane_removed', self.id, {})
}

// V exposes the owned panes as a borrowed array for mutation; consumers that
// need independent snapshots use panes() instead.
pub fn (mut self Workspace) panes_mut() &[]Pane { return &self.panes }

pub fn (self &Workspace) panes() []Pane { return self.panes.clone() }

pub fn (self &Workspace) active_pane() ?Pane { return self.pane_for_entity_id(self.active_pane_id) }

pub fn (self &Workspace) focused_pane(window Window) ?Pane {
	for dock in self.docks {
		// A zoomed panel renders outside its dock and can therefore be focused
		// even when the normal dock visibility is not the focus indicator.
		if panel := dock.active_panel() {
			if window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id) {
				if pane := self.pane_for_entity_id(panel.pane_id) { return pane }
			}
		}
	}
	return self.active_pane()
}

pub fn (mut self Workspace) adjacent_pane(mut window Window, mut cx WorkspaceContext) u64 {
	return self.adjacent_pane_of(self.active_pane_id, mut window, mut cx)
}

pub fn (mut self Workspace) adjacent_pane_of(origin_id u64, mut window Window, mut cx WorkspaceContext) u64 {
	if pane_id := self.find_pane_direction_from(origin_id, .right) { return pane_id }
	return self.split_pane(origin_id, .right, mut window, mut cx)
}

pub fn (self &Workspace) pane_for(item Item) ?Pane { return self.pane_for_item_id(item.id) }

pub fn (self &Workspace) pane_for_item_id(item_id u64) ?Pane {
	if id := self.panes_by_item[item_id] { return self.pane_for_entity_id(id) }
	return none
}

pub fn (self &Workspace) pane_for_entity_id(entity_id u64) ?Pane {
	for pane in self.panes { if pane.id == entity_id { return pane.clone() } }
	return none
}
