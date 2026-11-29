// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

fn (self &Workspace) follow_active_item() ?Item {
	index := self.pane_index(self.active_pane_id) or { return none }
	return self.panes[index].active_item()
}

fn (mut self Workspace) set_item_leader(item_id u64, leader ?CollaboratorId, mut cx WorkspaceContext) {
	for mut pane in self.panes {
		for mut item in pane.items { if item.id == item_id { item.leader_id = leader } }
	}
	cx.emit('item.set_leader', item_id, {
		'leader': if value := leader { value.key() } else { '' }
	})
}

pub fn (mut self Workspace) collaborator_left(peer_id u64, mut window Window, mut cx WorkspaceContext) {
	key := CollaboratorId.from_peer(peer_id).key()
	if state := self.follower_states[key] {
		for _, item in state.items_by_leader_view_id {
			self.set_item_leader(item.view.id, none, mut cx)
		}
		self.follower_states.delete(key)
	}
	cx.notify()
}

pub fn (mut self Workspace) start_following(leader CollaboratorId, mut window Window, mut cx WorkspaceContext) ?u64 {
	pane_id := self.active_pane_id
	self.last_leaders_by_pane[pane_id] = leader
	self.unfollow(leader, mut window, mut cx)
	self.unfollow_in_pane(pane_id, mut window, mut cx)
	self.auto_watch = AutoWatch{}
	self.follower_states[leader.key()] = FollowerState{ center_pane_id: pane_id }
	cx.notify()
	if leader.kind == .agent {
		self.leader_updated(leader, mut window, mut cx) or { return none }
		return u64(0)
	}
	call := self.active_call() or { return none }
	room_id := call.room_id or { return none }
	task := cx.allocate_id()
	cx.emit('client.follow', self.id, {
		'task_id':    task.str()
		'room_id':    room_id.str()
		'leader_id':  leader.peer_id.str()
		'project_id': if id := self.project.remote_id { id.str() } else { '' }
	})
	return task
}

// Completion of the network request retains the cancellation check from the
// Rust future. No view is installed after the corresponding follower is gone.
pub fn (mut self Workspace) complete_follow(leader_id u64, response FollowResponse, mut window Window, mut cx WorkspaceContext) ! {
	key := CollaboratorId.from_peer(leader_id).key()
	mut state := self.follower_states[key] or { return error('following interrupted') }
	state.active_view_id = none
	if view := response.active_view {
		if proto := view.id {
			if id := ViewId.from_proto(proto) { state.active_view_id = id }
		}
	}
	self.follower_states[key] = state
	if view := response.active_view {
		if !self.add_view_from_leader(leader_id, view.clone(), mut window, mut cx)! { return }
	}
	self.leader_updated(CollaboratorId.from_peer(leader_id), mut window, mut cx)
}

pub fn (mut self Workspace) follow_next_collaborator(mut window Window, mut cx WorkspaceContext) {
	mut next := ?CollaboratorId(none)
	if leader := self.leader_for_pane(self.active_pane_id) {
		for index, peer in self.project.collaborators {
			if leader == CollaboratorId.from_peer(peer) {
				if index + 1 < self.project.collaborators.len {
					next = CollaboratorId.from_peer(self.project.collaborators[index + 1])
				}
				break
			}
		}
	} else if last := self.last_leaders_by_pane[self.active_pane_id] {
		if last.kind == .agent || last.peer_id in self.project.collaborators { next = last }
	}
	if next == none && self.project.collaborators.len > 0 {
		next = CollaboratorId.from_peer(self.project.collaborators[0])
	}
	leader := next or { return }
	if previous := self.unfollow_in_pane(self.active_pane_id, mut window, mut cx) {
		if previous == leader { return }
	}
	self.start_following(leader, mut window, mut cx)
}

pub fn (mut self Workspace) follow(leader CollaboratorId, mut window Window, mut cx WorkspaceContext) {
	if leader.kind == .peer {
		call := GlobalAnyActiveCall.try_global(cx) or { return }
		participant := call.remote_participant_for_peer_id(leader.peer_id) or { return }
		// If they are active in another project, follow there.
		if participant.location.kind == .shared_project && self.project.remote_id != ?u64(participant.location.project_id) {
			join_in_room_project(participant.location.project_id, participant.user_id, self.app_state.clone(), mut cx) or { cx.log_error('Failed to join project: ${err}') }
		}
	}
	// If already following, focus the pane that contains that leader's view.
	if state := self.follower_states[leader.key()] {
		if index := self.pane_index(state.pane()) { window.focus(self.panes[index].focus_id) }
		return
	}
	// Otherwise, follow.
	self.start_following(leader, mut window, mut cx)
}

pub fn (mut self Workspace) unfollow(leader CollaboratorId, mut window Window, mut cx WorkspaceContext) ?bool {
	cx.notify()
	state := self.follower_states[leader.key()] or { return none }
	self.follower_states.delete(leader.key())
	for _, item in state.items_by_leader_view_id {
		self.set_item_leader(item.view.id, none, mut cx)
	}
	if leader.kind == .peer {
		call := self.active_call() or { return none }
		room := call.room_id or { return none }
		cx.emit('client.unfollow', self.id, {
			'room_id':    room.str()
			'leader_id':  leader.peer_id.str()
			'project_id': if id := self.project.remote_id { id.str() } else { '' }
		})
	}
	return true
}

pub fn (self &Workspace) is_being_followed(leader CollaboratorId) bool {
	return leader.key() in self.follower_states
}

pub fn (self &Workspace) active_item_for_followers(window &Window) (?Item, ?u64) {
	for dock in self.docks {
		if window.contains_focus(dock.focus_id) || dock.contains_focus(window.focus_id) {
			if panel := dock.active_panel() {
				if index := self.pane_index(panel.pane_id) {
					if item := self.panes[index].active_item() {
						return item.clone(), panel.remote_id
					}
				}
			}
		}
	}
	return self.follow_active_item(), none
}

pub fn (self &Workspace) active_view_for_follower(follower_project_id ?u64, mut window Window, mut cx WorkspaceContext) ?LeaderView {
	item_opt, panel := self.active_item_for_followers(window)
	item := item_opt or { return none }
	if !item.followable || !item.state_proto_available { return none }
	id := item.remote_view_id or { item.view_id or { return none } }
	proto := id.to_proto()
	if item.follow_project_scoped && (follower_project_id == none || follower_project_id != self.project.remote_id) {
		return none
	}
	mut leader_peer := ?u64(none)
	if pane_id := self.panes_by_item[item.id] {
		if leader := self.leader_for_pane(pane_id) {
			if leader.kind == .peer { leader_peer = leader.peer_id }
		}
	}
	return LeaderView{ id: proto, leader_id: leader_peer, variant: item.selection_state.clone(), panel_id: panel }
}

pub fn (mut self Workspace) handle_follow(follower_project_id ?u64, mut window Window, mut cx WorkspaceContext) FollowResponse {
	active := self.active_view_for_follower(follower_project_id, mut window, mut cx)
	mut views := []LeaderView{}
	mut active_copy := ?LeaderView(none)
	if view := active {
		views << view.clone()
		active_copy = view.clone()
	}
	cx.notify()
	return FollowResponse{ views: views, active_view: active_copy }
}

pub fn (mut self Workspace) handle_update_followers(leader_id u64, message LeaderUpdate, mut window Window, mut cx WorkspaceContext) {
	mut update := message.clone()
	update.leader_id = leader_id
	self.leader_updates << update
}

// The host may drain one update after the preceding view-construction future
// completes. This preserves the ordering of the Rust unbounded-channel worker.
pub fn (mut self Workspace) process_next_leader_update(mut window Window, mut cx WorkspaceContext) !bool {
	if self.pending_follow_views.len > 0 || self.core.pending_follow_updates.len > 0 || self.leader_updates.len == 0 {
		return false
	}
	update := self.leader_updates[0].clone()
	self.leader_updates.delete(0)
	return self.process_leader_update(update.leader_id, update, mut window, mut cx)
}

pub fn (mut self Workspace) process_leader_update(leader_id u64, update LeaderUpdate, mut window Window, mut cx WorkspaceContext) !bool {
	key := CollaboratorId.from_peer(leader_id).key()
	match update.kind {
		.invalid { return error('invalid update') }
		.create_view {
			view := update.view or { return error('invalid update') }
			proto := view.id or { return error('invalid view id') }
			id := ViewId.from_proto(proto)!
			if state := self.follower_states[key] {
				if id.key() !in state.items_by_leader_view_id {
					if !self.add_view_from_leader(leader_id, view.clone(), mut window, mut cx)! {
						return false
					}
				}
			}
		}
		.update_active_view {
			if mut state := self.follower_states[key] {
				state.active_view_id = none
				if view := update.view {
					if proto := view.id {
						if id := ViewId.from_proto(proto) { state.active_view_id = id }
					}
				}
				mut should_add := false
				if id := state.active_view_id {
					should_add = id.key() !in state.items_by_leader_view_id
				}
				self.follower_states[key] = state
				if should_add {
					if view := update.view {
						if !self.add_view_from_leader(leader_id, view.clone(), mut window, mut cx)! {
							return false
						}
					}
				}
			}
		}
		.update_view {
			variant := update.variant or { return error('missing update view variant') }
			id := ViewId.from_proto(update.view_id or { return error('missing update view id') })!
			if state := self.follower_states[key] {
				if item := state.items_by_leader_view_id[id.key()] {
					task_id := cx.allocate_id()
					self.core.pending_follow_updates[task_id] = PendingFollowUpdate{ leader_id: leader_id, view_id: id, variant: variant.clone() }
					cx.emit('followable.apply_update', item.view.id, {
						'task_id':    task_id.str()
						'variant':    variant.clone()
						'project_id': self.project.id.str()
					})
					return false
				}
			}
		}
	}
	self.leader_updated(CollaboratorId.from_peer(leader_id), mut window, mut cx)
	return true
}

pub fn (mut self Workspace) complete_follow_update(task_id u64, error_message string, mut window Window, mut cx WorkspaceContext) {
	pending := self.core.pending_follow_updates[task_id] or { return }
	self.core.pending_follow_updates.delete(task_id)
	if error_message != '' {
		cx.log_error(error_message)
	} else {
		key := CollaboratorId.from_peer(pending.leader_id).key()
		if mut state := self.follower_states[key] {
			if mut item := state.items_by_leader_view_id[pending.view_id.key()] {
				item.view.selection_state = pending.variant.clone()
				for mut pane in self.panes {
					for mut existing in pane.items {
						if existing.id == item.view.id {
							existing.selection_state = pending.variant.clone()
						}
					}
				}
				state.items_by_leader_view_id[pending.view_id.key()] = item
				self.follower_states[key] = state
			}
		}
	}
	self.leader_updated(CollaboratorId.from_peer(pending.leader_id), mut window, mut cx)
}

pub fn (mut self Workspace) add_view_from_leader(leader_id u64, view LeaderView, mut window Window, mut cx WorkspaceContext) !bool {
	id := ViewId.from_proto(view.id or { return error('no id for view') })!
	state := self.follower_states[CollaboratorId.from_peer(leader_id).key()] or { return error('stopped following') }
	pane_id := state.pane()
	if index := self.pane_index(pane_id) {
		for item in self.panes[index].items {
			if item.followable && (item.remote_view_id == ?ViewId(id) || item.view_id == ?ViewId(id)) {
				self.install_follow_view(leader_id, view, item.clone(), false, mut window, mut cx)!
				return true
			}
		}
	}
	variant := view.variant or { return error('missing view variant') }
	if item := FollowableViewRegistry.from_state_proto(self.id, id, variant.clone(), mut window, mut cx) {
		self.install_follow_view(leader_id, view, item, true, mut window, mut cx)!
		return true
	}
	// Constructing a view belongs to the registry's unported item module.
	self.pending_follow_views[id.key()] = PendingFollowView{ leader_id: leader_id, view: view.clone(), pane_id: pane_id }
	cx.emit('followable.construct_view', self.id, {
		'view_id': id.key()
		'variant': variant.clone()
		'pane_id': pane_id.str()
	})
	return false
}

fn (mut self Workspace) install_follow_view(leader_id u64, view LeaderView, item Item, dedup bool, mut _window Window, mut cx WorkspaceContext) ! {
	id := ViewId.from_proto(view.id or { return error('no id for view') })!
	key := CollaboratorId.from_peer(leader_id).key()
	mut state := self.follower_states[key] or { return error('no follower state') }
	mut new_item := item.clone()
	if dedup {
		if index := self.pane_index(state.pane()) {
			if existing_id := new_item.dedup_existing_id {
				if item_index := self.panes[index].item_index(u64(existing_id)) {
					old_item_id := self.panes[index].items[item_index].id
					if new_item.dedup_replace {
						self.panes[index].items.delete(item_index)
						self.panes[index].items.insert(item_index, new_item.clone())
						self.panes_by_item.delete(old_item_id)
						if self.panes[index].active_item_id == old_item_id {
							self.panes[index].active_item_id = new_item.id
						}
						self.panes_by_item[new_item.id] = self.panes[index].id
					} else {
						new_item = self.panes[index].items[item_index].clone()
					}
				}
			}
		}
	}
	new_item.leader_id = CollaboratorId.from_peer(leader_id)
	state.items_by_leader_view_id[id.key()] = FollowerView{ view: new_item.clone(), view_id: new_item.id, location: if panel_id := view.panel_id {
		if panel_id < 2 { ?u64(panel_id) } else { none }
	} else {
		none
	} }
	self.follower_states[key] = state
	self.set_item_leader(new_item.id, CollaboratorId.from_peer(leader_id), mut cx)
}

pub fn (mut self Workspace) complete_follow_view(view_key string, item ?Item, error_message string, mut window Window, mut cx WorkspaceContext) ! {
	pending := self.pending_follow_views[view_key] or { return error('view request is no longer pending') }
	self.pending_follow_views.delete(view_key)
	if error_message != '' { return error(error_message) }
	new_item := item or { return error('failed to construct view from leader (maybe from a different version of zed?)') }
	self.install_follow_view(pending.leader_id, pending.view.clone(), new_item.clone(), true, mut window, mut cx)!
	self.leader_updated(CollaboratorId.from_peer(pending.leader_id), mut window, mut cx)
}

pub fn (mut self Workspace) handle_agent_location_changed(mut window Window, mut cx WorkspaceContext) {
	key := 'agent'
	mut state := self.follower_states[key] or { return }
	location := self.project.agent_location.clone()
	if location.available {
		buffer_id := if location.buffer_id != 0 { location.buffer_id } else { location.item_id }
		id := ViewId{ creator: CollaboratorId{ kind: .agent }, id: buffer_id }
		state.active_view_id = id
		if id.key() !in state.items_by_leader_view_id {
			mut found := ?Item(none)
			if index := self.pane_index(state.center_pane_id) {
				for item in self.panes[index].items {
					if item.followable && item.singleton && item.model_ids == [buffer_id] {
						found = item.clone()
						break
					}
				}
			}
			if found == none && location.buffer_alive {
				if model := location.buffer_item {
					registry := cx.project_item_registry.clone()
					if built := registry.build_item(model.clone(), self.project, none, mut window, mut cx) {
						if followable := FollowableViewRegistry.to_followable_view(built.clone(), cx) {
							found = followable.clone()
						}
					}
				} else {
					cx.emit('project_item.build_agent_view', self.id, {
						'buffer_id': buffer_id.str()
						'view_id':   id.key()
					})
				}
			}
			if item := found {
				state.items_by_leader_view_id[id.key()] = FollowerView{ view: item.clone(), view_id: item.id }
			}
		}
		if mut item := state.items_by_leader_view_id[id.key()] {
			item.view.leader_id = CollaboratorId{ kind: .agent }
			item.view.selection_state = location.position.clone()
			for mut pane in self.panes {
				for mut existing in pane.items {
					if existing.id == item.view.id {
						existing.selection_state = location.position.clone()
						existing.leader_id = CollaboratorId{ kind: .agent }
					}
				}
			}
			cx.emit('followable.update_agent_location', item.view.id, {
				'position': location.position.clone()
			})
			state.items_by_leader_view_id[id.key()] = item
		}
	} else {
		state.active_view_id = none
	}
	self.follower_states[key] = state
	self.leader_updated(CollaboratorId{ kind: .agent }, mut window, mut cx)
}

pub fn (mut self Workspace) complete_agent_view(item Item, mut window Window, mut cx WorkspaceContext) {
	location := self.project.agent_location.clone()
	if !location.available || 'agent' !in self.follower_states { return }
	buffer_id := if location.buffer_id != 0 { location.buffer_id } else { location.item_id }
	if buffer_id !in item.model_ids { return }
	mut state := self.follower_states['agent'].clone()
	id := ViewId{ creator: CollaboratorId{ kind: .agent }, id: buffer_id }
	state.items_by_leader_view_id[id.key()] = FollowerView{ view: item.clone(), view_id: item.id }
	self.follower_states['agent'] = state
	self.handle_agent_location_changed(mut window, mut cx)
}

pub fn (mut self Workspace) update_active_view_for_followers(mut window Window, mut cx WorkspaceContext) {
	mut project_only := true
	mut update := LeaderUpdate{ kind: .update_active_view }
	mut active_id := ?ViewId(none)
	if window.active {
		item_opt, panel := self.active_item_for_followers(window)
		if item := item_opt {
			if window.contains_focus(item.focus_id) && item.followable && item.state_proto_available {
				mut leader_peer := ?u64(none)
				if pane_id := self.panes_by_item[item.id] {
					if leader := self.leader_for_pane(pane_id) {
						if leader.kind == .peer { leader_peer = leader.peer_id }
					}
				}
				mut remote_id := item.remote_view_id
				if remote_id == none { remote_id = item.view_id }
				if id := remote_id {
					proto := id.to_proto()
					update.view = LeaderView{ id: proto, leader_id: leader_peer, variant: item.selection_state.clone(), panel_id: panel }
					project_only = item.follow_project_scoped
					if message := proto {
						if valid := ViewId.from_proto(message) { active_id = valid }
					}
				}
			}
		}
	}
	if active_id != self.last_active_view_id {
		self.last_active_view_id = active_id
		self.update_followers(project_only, update, mut window, mut cx)
	}
}

pub fn (self &Workspace) update_followers(project_only bool, update LeaderUpdate, mut window Window, mut cx WorkspaceContext) ?bool {
	// Project-scoped updates need a shared project. Other updates carry no
	// project id so the transport sends them to followers in every project.
	mut project_id := ?u64(none)
	if project_only { project_id = self.project.remote_id or { return none } }
	mut store := cx.workspace_store
	result := store.update_followers(project_id, update.clone(), mut cx)
	cx.workspace_store = store
	return result
}

pub fn (self &Workspace) leader_for_pane(pane_id u64) ?CollaboratorId {
	for key, state in self.follower_states {
		if state.center_pane_id == pane_id || state.dock_pane_id == ?u64(pane_id) {
			return collaborator_from_key(key)
		}
	}
	return none
}

pub fn (mut self Workspace) leader_updated(leader CollaboratorId, mut window Window, mut cx WorkspaceContext) ?Item {
	cx.notify()
	mut selected := ?Item(none)
	mut panel_position := ?u64(none)
	if leader.kind == .agent {
		selected = self.active_item_for_agent()
	} else {
		result := self.active_item_for_peer(leader.peer_id, mut window, mut cx) or { return none }
		selected = result.item.clone()
		panel_position = result.panel
	}
	item := selected or { return none }
	mut state := self.follower_states[leader.key()] or { return none }
	mut transfer_focus := false
	if index := self.pane_index(state.center_pane_id) {
		transfer_focus = window.contains_focus(self.panes[index].focus_id) || self.panes[index].contains_focus(window.focus_id)
	}
	mut pane_id := state.center_pane_id
	if panel_id := panel_position {
		panel := self.activate_panel_for_proto_id(panel_id, mut window, mut cx) or { return none }
		if panel.pane_id == 0 { return none }
		pane_id = panel.pane_id
		state.dock_pane_id = pane_id
	} else {
		if old := state.dock_pane_id {
			if index := self.pane_index(old) {
				transfer_focus = transfer_focus || window.contains_focus(self.panes[index].focus_id)
			}
		}
		state.dock_pane_id = none
	}
	self.follower_states[leader.key()] = state
	index := self.pane_index(pane_id) or { return none }
	focus_item := transfer_focus || window.contains_focus(self.panes[index].focus_id) || self.panes[index].contains_focus(window.focus_id)
	if ix := self.panes[index].item_index(item.id) {
		self.panes[index].active_item_id = self.panes[index].items[ix].id
	} else {
		self.panes[index].items << item.clone()
		self.panes[index].active_item_id = item.id
		self.panes_by_item[item.id] = pane_id
	}
	if focus_item { window.focus(item.focus_id) }
	return item.clone()
}

pub fn (self &Workspace) active_item_for_agent() ?Item {
	state := self.follower_states['agent'] or { return none }
	id := state.active_view_id or { return none }
	item := state.items_by_leader_view_id[id.key()] or { return none }
	return item.view.clone()
}

pub struct FollowedItem implements IClone {
pub mut:
	panel ?u64
	item  Item
}

pub fn (self &Workspace) active_item_for_peer(peer_id u64, mut window Window, mut cx WorkspaceContext) ?FollowedItem {
	call := self.active_call() or { return none }
	participant := call.remote_participant_for_peer_id(peer_id) or { return none }
	in_app := participant.location.kind != .external
	in_project := participant.location.kind == .shared_project && self.project.remote_id == ?u64(participant.location.project_id)
	state := self.follower_states[CollaboratorId.from_peer(peer_id).key()] or { return none }
	if active := state.active_view_id {
		if in_app {
			if item := state.items_by_leader_view_id[active.key()] {
				if in_project || !item.view.follow_project_scoped {
					return FollowedItem{ panel: item.location, item: item.view.clone() }
				}
			}
			return none
		}
	}
	if screen := self.shared_screen_for_peer(peer_id, state.center_pane_id, mut window, mut cx) {
		return FollowedItem{ item: screen.clone() }
	}
	return none
}

pub fn (self &Workspace) shared_screen_for_peer(peer_id u64, pane_id u64, mut window Window, mut cx WorkspaceContext) ?Item {
	call := self.active_call() or { return none }
	return call.create_shared_screen(peer_id, pane_id, mut window, mut cx)
}
