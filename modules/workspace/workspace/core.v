module workspace

pub fn Workspace.new(database_id ?WorkspaceId, project Project, app_state AppState, mut window Window, mut cx WorkspaceContext) Workspace {
	id := cx.allocate_id()
	pane_id := cx.allocate_id()
	pane_focus := cx.allocate_id()
	mut docks := []Dock{}
	for position in [DockPosition.left, .bottom, .right] {
		docks << Dock{ id: cx.allocate_id(), position: position, focus_id: cx.allocate_id() }
	}
	mut result := Workspace{
		id:                      id
		project:                 project.clone()
		app_state:               app_state.clone()
		database_id:             database_id
		panes:                   [Pane{ id: pane_id, focus_id: pane_focus, can_split: true, display_welcome_page: true }]
		active_pane_id:          pane_id
		last_active_center_pane: pane_id
		center:                  PaneGroup{ pane_ids: [pane_id] }
		docks:                   docks
		status_bar_id:           cx.allocate_id()
		modal_layer_id:          cx.allocate_id()
		toast_layer_id:          cx.allocate_id()
		titlebar_focus_handle:   cx.allocate_id()
		region_focus_handles:    RegionFocusHandles.new(mut cx)
		active_call:             GlobalAnyActiveCall.try_global(cx)
		session_id:              app_state.session_id.clone()
		multi_workspace:         if window.multi_workspace { ?u64(window.id) } else { none }
		// Initially incorrect bounds are replaced before any layout uses them.
		bounds:                  Bounds{}
		core:                    CoreWorkspaceState{ initial_title_pending: true, initial_notifications_pending: true }
	}
	window.focus_id = pane_focus
	cx.events << 'pane_added:${pane_id}'
	cx.workspace_store.workspaces << WorkspaceRegistration{ window_id: window.id, workspace_id: id }
	cx.emit('workspace_store.register', app_state.workspace_store_id, {
		'window':    window.id.str()
		'workspace': id.str()
	})
	// Leader updates are queued and processed by one task, preserving the order
	// of asynchronous operations. process_next_leader_update is the completion hook.
	cx.emit('subscribe_workspace', id, {
		'project':    project.id.str()
		'events':     'project,breakpoints,toolchains,focus_lost,window_activation,settings,git,bounds,appearance,release,modal_opened'
		'user_store': app_state.user_store_id.str()
		'client':     app_state.client_id.str()
	})
	cx.emit('observe_trusted_worktrees', id, {
		'trust_all': cx.trust_all_worktrees.str()
	})
	cx.emit('status_bar.add_dock_buttons', result.status_bar_id, {
		'left':   result.docks[0].id.str()
		'right':  result.docks[2].id.str()
		'bottom': result.docks[1].id.str()
	})
	if call := GlobalAnyActiveCall.try_global(cx) { call.subscribe(id, mut cx) }
	cx.emit('start_item_serialization_queue', id, {})
	cx.events << 'workspace_created:${id}'
	cx.emit('defer_workspace_initialization', id, {})
	return result
}

pub fn (mut self Workspace) complete_initialization(mut window Window, mut cx WorkspaceContext) {
	if self.core.initial_title_pending {
		self.core.initial_title_pending = false
		self.update_window_title(mut window, mut cx)
	}
	if self.core.initial_notifications_pending {
		self.core.initial_notifications_pending = false
		cx.emit('show_initial_notifications', self.id, {})
	}
}

pub fn (mut self Workspace) handle_project_event(event ProjectEvent, mut window Window, mut cx WorkspaceContext) {
	match event.kind {
		.remote_id_changed { self.update_window_title(mut window, mut cx) }
		.collaborator_left { self.collaborator_left(event.peer_id, mut window, mut cx) }
		.worktree_removed {
			self.update_window_title(mut window, mut cx)
			self.serialize_workspace(mut window, mut cx)
			self.update_history(mut cx)
		}
		.worktree_added {
			self.update_window_title(mut window, mut cx)
			if tree := self.project.worktree_for_id(event.worktree_id) {
				if tree.visible {
					self.serialize_workspace(mut window, mut cx)
					self.update_history(mut cx)
				}
			}
		}
		.worktree_updated_entries {
			mut changes := []PathChange{}
			for path in event.deleted_paths {
				changes << PathChange{ path: path.clone(), kind: .removed }
			}
			self.remove_deleted_navigation_history(event.worktree_id, changes, mut cx)
			self.update_window_title(mut window, mut cx)
			self.serialize_workspace(mut window, mut cx)
		}
		.entry_renamed {
			if self.rename_persisted_navigation_history_paths(event.old_abs_path, event.new_abs_path) {
				self.serialize_workspace(mut window, mut cx)
			}
		}
		.disconnected_from_host {
			self.update_window_edited(mut window, mut cx)
			leaders := self.follower_states.keys()
			for leader in leaders {
				self.unfollow(collaborator_from_key(leader), mut window, mut cx)
			}
		}
		.disconnected_from_remote { self.update_window_edited(mut window, mut cx) }
		.closed {
			window.removed = true
			cx.emit('remove_window', window.id, {})
		}
		.deleted_entry {
			for pane in self.panes {
				cx.emit('pane.handle_deleted_project_item', pane.id, {
					'entry_id': event.entry_id.str()
				})
			}
		}
		.toast {
			self.notifications << WorkspaceNotification{ id: event.notification_id.clone(), message: event.message.clone() }
			cx.emit('show_message_notification', self.id, {
				'id':         event.notification_id
				'message':    event.message
				'link_label': event.link_label
				'link_url':   event.link_url
			})
		}
		.hide_toast {
			self.notifications = self.notifications.filter(it.id != event.notification_id)
		}
		.language_server_prompt {
			cx.emit('show_language_server_prompt', self.id, {
				'request': event.message
			})
			return
		}
		.agent_location_changed { self.handle_agent_location_changed(mut window, mut cx) }
		.other {}
	}
	cx.notify()
}

pub fn (mut self Workspace) handle_trusted_worktrees_changed(paths []string, mut cx WorkspaceContext) {
	// Auto-trusted worktrees are deliberately not persisted.
	if cx.trust_all_worktrees { return }
	self.core.trusted_worktrees = paths.clone()
	self.core.trusted_worktrees_save_deadline = cx.now_ms + serialization_throttle_time_ms
	cx.emit('schedule_trusted_worktrees_serialization', self.id, {
		'deadline_ms': (cx.now_ms + serialization_throttle_time_ms).str()
	})
}

pub fn (mut self Workspace) complete_trusted_worktrees_timer(mut cx WorkspaceContext) {
	deadline := self.core.trusted_worktrees_save_deadline or { return }
	if cx.now_ms < deadline { return }
	self.core.trusted_worktrees_save_deadline = none
	cx.emit('database.save_trusted_worktrees', self.id, {
		'paths': self.core.trusted_worktrees.join('\n')
	})
}

pub fn (mut self Workspace) handle_settings_changed(mut window Window, mut cx WorkspaceContext) {
	if cx.trust_all_worktrees { cx.emit('trusted_worktrees.auto_trust_all', self.id, {}) }
	// Only these settings affect the title. Skip unrelated settings changes.
	mut changed := true
	if previous := self.last_window_title_settings {
		changed = previous.format != cx.window_title_format || previous.separator != cx.window_title_separator
	}
	if changed { self.update_window_title(mut window, mut cx) }
}

pub fn (mut self Workspace) handle_git_title_event(active_repository_changed bool, head_or_branch_changed bool, active_repository bool, mut window Window, mut cx WorkspaceContext) {
	if (active_repository_changed || (head_or_branch_changed && active_repository)) && self.window_title_needs_branch(cx) {
		self.update_window_title(mut window, mut cx)
	}
}

pub fn (mut self Workspace) handle_breakpoint_event(kind string, mut window Window, mut cx WorkspaceContext) {
	if kind in ['breakpoints_updated', 'breakpoints_cleared'] {
		self.serialize_workspace(mut window, mut cx)
	}
}

pub fn (mut self Workspace) handle_toolchain_event(kind string, mut window Window, mut cx WorkspaceContext) {
	if kind == 'custom_toolchains_modified' { self.serialize_workspace(mut window, mut cx) }
}

pub fn (mut self Workspace) handle_focus_lost(restore_target ?u64, mut window Window, mut cx WorkspaceContext) {
	window.focus_id = restore_target or { self.fallback_focus_handle(window) }
	cx.emit('window.focus', window.id, {
		'focus': window.focus_id.str()
	})
}

pub fn (mut self Workspace) handle_bounds_changed(mut window Window, mut cx WorkspaceContext) {
	if !window.active || self.core.bounds_save_deadline != none { return }
	self.core.bounds_save_deadline = cx.now_ms + 100
	cx.emit('schedule_window_bounds_save', self.id, {
		'deadline_ms': (cx.now_ms + 100).str()
	})
	cx.notify()
}

pub fn (mut self Workspace) complete_bounds_timer(mut window Window, mut cx WorkspaceContext) {
	deadline := self.core.bounds_save_deadline or { return }
	if cx.now_ms < deadline { return }
	self.save_window_bounds(mut window, mut cx)
	self.core.bounds_save_deadline = none
}

pub fn (self &Workspace) handle_appearance_changed(appearance string, mut cx WorkspaceContext) {
	cx.theme_appearance = appearance.clone()
	cx.emit('theme.reload', self.id, {
		'appearance': appearance
	})
	cx.emit('icon_theme.reload', self.id, {})
}

pub fn (mut self Workspace) handle_user_connection_change(user_change bool, connection_change bool, mut cx WorkspaceContext) {
	// The initial watch values are consumed before the merged update stream.
	if user_change {
		if self.core.current_user_seen {
			self.core.queued_user_connection_updates++
		} else {
			self.core.current_user_seen = true
		}
	}
	if connection_change {
		if self.core.connection_status_seen {
			self.core.queued_user_connection_updates++
		} else {
			self.core.connection_status_seen = true
		}
	}
	if self.core.current_user_seen && self.core.connection_status_seen {
		for self.core.queued_user_connection_updates > 0 {
			self.core.queued_user_connection_updates--
			cx.notify()
		}
	}
}

pub fn (mut self Workspace) release(mut cx WorkspaceContext) {
	if self.core.released { return }
	self.core.released = true
	cx.workspace_store.workspaces = cx.workspace_store.workspaces.filter(it.workspace_id != self.id)
	cx.workspaces = cx.workspaces.filter(it.id != self.id)
	cx.emit('workspace_store.unregister', self.app_state.workspace_store_id, {
		'workspace': self.id.str()
	})
}

pub fn (self &Workspace) project_group_key() ProjectGroupKey {
	return ProjectGroupKey{ host: self.project.remote_connection, paths: self.project.worktrees.filter(it.visible).map(it.abs_path.clone()) }
}

pub fn (self &Workspace) weak_handle() u64 { return self.id }

pub fn (self &Workspace) left_dock() ?Dock { return self.dock_at_position(.left) }

pub fn (self &Workspace) bottom_dock() ?Dock { return self.dock_at_position(.bottom) }

pub fn (self &Workspace) right_dock() ?Dock { return self.dock_at_position(.right) }

pub fn (self &Workspace) all_docks() []Dock { return self.docks.clone() }

pub fn (self &Workspace) dock_at_position(position DockPosition) ?Dock {
	for dock in self.docks { if dock.position == position { return dock.clone() } }
	return none
}

pub fn (self &Workspace) active_worktree_creation() ActiveWorktreeCreation {
	return self.active_worktree_creation.clone()
}

pub fn (mut self Workspace) set_active_worktree_creation(label ?string, is_switch bool, mut cx WorkspaceContext) {
	self.active_worktree_creation = ActiveWorktreeCreation{ label: label, is_switch: is_switch }
	cx.events << 'worktree_creation_changed:${self.id}'
	cx.notify()
}

// Focus is local to this workspace; it never falls back to global state.
pub fn (self &Workspace) focused_dock_position(window &Window) ?DockPosition {
	for position in [DockPosition.left, .right, .bottom] {
		if dock := self.dock_at_position(position) {
			if dock.open && (dock.contains_focus(window.focus_id) || window.contains_focus(dock.focus_id)) {
				return position
			}
		}
	}
	return none
}

pub fn (self &Workspace) open_item_abs_paths() []string {
	mut paths := []string{}
	for item in self.items() {
		if path := item.project_path {
			if abs := self.project.absolute_path(path) { paths << abs }
		}
	}
	return paths
}

// Capture dock layout, open paths, and the active file for a worktree switch.
pub fn (self &Workspace) capture_state_for_worktree_switch(window &Window, fallback_focused_dock ?DockPosition) PreviousWorkspaceState {
	mut active_path := ?string(none)
	if item := self.active_item() {
		if path := item.project_path { active_path = self.project.absolute_path(path) }
	}
	mut focused := self.focused_dock_position(window)
	if focused == none { focused = fallback_focused_dock }
	return PreviousWorkspaceState{ dock_structure: self.capture_dock_state(), open_file_paths: self.open_item_abs_paths(), active_file_path: active_path, focused_dock: focused }
}

pub fn (self &Workspace) is_edited() bool { return self.window_edited }

pub fn (self &Workspace) status_bar() u64 { return self.status_bar_id }

pub fn (mut self Workspace) set_sidebar_focus_handle(handle ?u64) {
	self.sidebar_focus_handle = handle
}

pub fn (self &Workspace) status_bar_visible(cx &WorkspaceContext) bool {
	return cx.status_bar_visible
}

pub fn (self &Workspace) multi_workspace() ?u64 { return self.multi_workspace }

pub fn (mut self Workspace) set_multi_workspace(multi_workspace u64, active_workspace_id u64, mut cx WorkspaceContext) {
	cx.emit('status_bar.set_multi_workspace', self.status_bar_id, {
		'multi_workspace': multi_workspace.str()
	})
	self.multi_workspace = multi_workspace
	self.active_workspace_id = active_workspace_id
}

pub fn (self &Workspace) app_state() AppState { return self.app_state.clone() }

pub fn (self &Workspace) is_restoring() bool { return self.restoring_workspace }

pub fn (mut self Workspace) set_panels_task(task_id u64) { self.panels_task = task_id }

pub fn (mut self Workspace) take_panels_task() ?u64 {
	task := self.panels_task
	self.panels_task = none
	return task
}

pub fn (self &Workspace) user_store() u64 { return self.app_state.user_store_id }

pub fn (self &Workspace) project() Project { return self.project.clone() }

pub fn (self &Workspace) path_style() string { return self.project.path_style.clone() }
