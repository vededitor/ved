// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

import math

pub fn (mut self Workspace) register_action(action string, callback string) {
	self.workspace_actions << action
	self.ui.action_callbacks[action] = callback
}

pub fn (mut self Workspace) register_action_renderer(callback string) {
	self.ui.action_renderers << callback
}

pub fn (self &Workspace) add_workspace_actions_listeners(div Element, mut window Window, mut cx WorkspaceContext) Element {
	mut result := div.clone()
	for action in self.workspace_actions {
		result.properties['action:${action}'] = self.ui.action_callbacks[action].clone()
	}
	for renderer in self.ui.action_renderers {
		cx.emit('ui.apply_action_renderer', self.id, {
			'renderer':   renderer.clone()
			'element_id': result.id.clone()
		})
	}
	return result
}

pub fn (self &Workspace) dispatch_registered_action(action string, mut window Window, mut cx WorkspaceContext) bool {
	callback := self.ui.action_callbacks[action] or { return false }
	cx.emit('ui.invoke_action_callback', self.id, {
		'callback':  callback.clone()
		'action':    action
		'window_id': window.id.str()
	})
	return true
}

pub fn (self &Workspace) has_active_modal() bool { return self.ui.active_modal != none }

pub fn (self &Workspace) active_modal(kind string) ?ModalState {
	modal := self.ui.active_modal or { return none }
	if modal.kind != kind { return none }
	return modal.clone()
}

// A same-type modal toggles off. A different one replaces it only when the
// previous modal permits dismissal; pending dismissal keeps the previous view.
pub fn (mut self Workspace) toggle_modal(modal ModalState, mut window Window, mut cx WorkspaceContext) {
	mut same := false
	if current := self.ui.active_modal {
		same = current.kind == modal.kind
		if !self.hide_modal(mut window, mut cx) { return }
	}
	if same { return }
	self.ui.active_modal = modal.clone()
	cx.emit('modal.show', self.modal_layer_id, {
		'id':   modal.id.str()
		'kind': modal.kind.clone()
	})
	cx.events << 'modal_opened:${self.id}'
}

pub fn (mut self Workspace) hide_modal(mut window Window, mut cx WorkspaceContext) bool {
	if modal := self.ui.active_modal {
		if !modal.dismiss_allowed || modal.dismiss_pending { return false }
		self.ui.active_modal = none
		cx.emit('modal.hide', self.modal_layer_id, {
			'id': modal.id.str()
		})
	}
	return true
}

pub fn (mut self Workspace) reopen_last_picker(mut window Window, mut cx WorkspaceContext) {
	// Another modal can dismiss asynchronously. Defer until it has closed so
	// revealing the stashed picker is not lost while the old modal is active.
	self.ui.deferred_picker = true
	cx.emit('ui.defer_picker_reveal', self.id, {
		'window_id': window.id.str()
	})
}

pub fn (mut self Workspace) complete_picker_defer(mut window Window, mut cx WorkspaceContext) {
	if !self.ui.deferred_picker { return }
	self.ui.deferred_picker = false
	if self.ui.active_modal == none {
		if modal := self.ui.stashed_modal {
			self.ui.active_modal = modal.clone()
			self.ui.stashed_modal = none
			cx.emit('modal.reveal_stashed', self.modal_layer_id, {
				'id': modal.id.str()
			})
		}
	}
}

pub fn (mut self Workspace) toggle_status_toast(id u64, mut cx WorkspaceContext) {
	self.ui.status_toast = if self.ui.status_toast == ?u64(id) { ?u64(none) } else { ?u64(id) }
	cx.emit('toast.toggle', self.toast_layer_id, {
		'id': id.str()
	})
}

pub fn (mut self Workspace) toggle_centered_layout(mut window Window, mut cx WorkspaceContext) {
	self.centered_layout = !self.centered_layout
	if id := self.database_id {
		cx.emit('database.set_centered_layout', self.id, {
			'database_id': id.value.str()
			'value':       self.centered_layout.str()
		})
	}
	cx.notify()
}

pub fn (mut self Workspace) clear_bookmarks(mut window Window, mut cx WorkspaceContext) {
	self.project.bookmarks.clear()
	cx.emit('bookmarks.clear', self.project.id, {})
}

pub fn (mut self Workspace) toggle_editor_zoom(mut window Window, mut cx WorkspaceContext) {
	if self.zoomed != none {
		if index := self.pane_index(self.active_pane_id) { self.panes[index].zoomed = false }
		self.zoomed = none
		self.zoomed_position = none
		cx.events << 'zoom_changed:${self.id}'
	}
	if maximized := self.maximized_pane {
		self.maximized_pane = none
		if maximized == self.active_pane_id {
			cx.notify()
			return
		}
	}
	self.maximized_pane = self.active_pane_id
	if index := self.pane_index(self.active_pane_id) { window.focus(self.panes[index].focus_id) }
	cx.notify()
}

pub fn (self &Workspace) is_pane_maximized() bool { return self.maximized_pane != none }

pub fn adjust_padding(padding ?f32) f32 {
	return f32(math.min(math.max(f64(padding or { f32(0.2) }), 0), 0.4))
}

pub fn Workspace.for_window(window &Window, cx &WorkspaceContext) ?Workspace {
	if !window.multi_workspace { return none }
	index := cx.workspace_index(window.workspace_id)
	if index < 0 { return none }
	return cx.workspaces[index].clone()
}

pub fn (self &Workspace) zoomed_item() ?u64 { return self.zoomed }

pub fn (mut self Workspace) activate_next_window(mut cx WorkspaceContext) {
	self.activate_window_in_direction(true, mut cx)
}

pub fn (mut self Workspace) activate_previous_window(mut cx WorkspaceContext) {
	self.activate_window_in_direction(false, mut cx)
}

fn (mut self Workspace) activate_window_in_direction(forward bool, mut cx WorkspaceContext) {
	current := cx.active_window_id or { return }
	mut next := ?u64(none)
	if forward {
		if id := cx.tab_group_next[current] { next = id }
	} else {
		if id := cx.tab_group_previous[current] { next = id }
	}
	if next == none && cx.windows.len > 0 {
		index := cx.window_index(current)
		if index < 0 { return }
		next = cx.windows[if forward {
			(index + 1) % cx.windows.len
		} else {
			(index + cx.windows.len - 1) % cx.windows.len
		}].id
	}
	if id := next {
		index := cx.window_index(id)
		if index >= 0 {
			for mut w in cx.windows { w.active = w.id == id }
			cx.active_window_id = id
			cx.emit('window.activate', id, {})
		}
	}
}

pub fn (mut self Workspace) cancel(mut window Window, mut cx WorkspaceContext) {
	if cx.active_drag {
		cx.active_drag = false
		cx.emit('ui.stop_drag', window.id, {})
	} else if self.notifications.len > 0 {
		notification := self.notifications.pop()
		cx.emit('notification.dismiss', self.id, {
			'id': notification.id.clone()
		})
	} else {
		cx.propagation_stopped = false
		cx.emit('ui.propagate', window.id, {})
	}
}

pub fn (mut self Workspace) toggle_edit_predictions_all_files(mut window Window, mut cx WorkspaceContext) {
	next := !cx.show_edit_predictions
	cx.emit('settings.show_edit_predictions', self.project.id, {
		'value': next.str()
	})
}

pub fn (mut self Workspace) toggle_theme_mode(mut window Window, mut cx WorkspaceContext) {
	next := match cx.theme_mode {
		'light' { 'dark' }
		'dark' { 'light' }
		else {
			if cx.theme_appearance == 'light' { 'dark' } else { 'light' }
		}
	}
	cx.emit('settings.theme_mode', self.project.id, {
		'mode': next
	})
}

pub fn (mut self Workspace) show_worktree_trust_security_modal(toggle bool, mut window Window, mut cx WorkspaceContext) {
	if toggle {
		self.worktree_trust_prompt_check = none
		self.ui.trust_check_generation++
	}
	if self.active_modal('security') != none {
		if toggle {
			self.hide_modal(mut window, mut cx)
		} else {
			cx.emit('security.refresh_restricted_paths', self.modal_layer_id, {})
		}
	} else if toggle {
		self.open_worktree_trust_security_modal(mut window, mut cx)
	} else {
		self.check_worktree_trust_prompt(mut window, mut cx)
	}
}

pub struct RestrictedWorktrees implements IClone {
pub mut:
	paths               []string
	connection_identity ?string
}

pub fn (self &Workspace) restricted_worktree_paths() ?RestrictedWorktrees {
	if self.ui.restricted_paths.len == 0 { return none }
	return RestrictedWorktrees{
		paths:               self.ui.restricted_paths.clone()
		connection_identity: if identity := self.ui.connection_identity {
			?string(identity.clone())
		} else {
			?string(none)
		}
	}
}

pub fn (mut self Workspace) inherit_restricted_worktrees(source &Workspace, mut window Window, mut cx WorkspaceContext) u64 {
	if source.id == self.id { return 0 }
	source_paths := source.restricted_worktree_paths() or { return 0 }
	paths := self.restricted_worktree_paths() or { return 0 }
	task := cx.allocate_id()
	self.ui.inherited_restrictions[task] = RestrictedWorktrees{
		paths:               paths.paths.clone()
		connection_identity: if identity := paths.connection_identity {
			?string(identity.clone())
		} else {
			?string(none)
		}
	}
	cx.emit('database.check_inherited_restrictions', self.id, {
		'task_id':         task.str()
		'source_paths':    source_paths.paths.clone().join('\n')
		'source_identity': source_paths.connection_identity or { '' }
		'target_paths':    paths.paths.clone().join('\n')
		'target_identity': paths.connection_identity or { '' }
	})
	return task
}

pub fn (mut self Workspace) complete_inherited_restrictions(task_id u64, source_has_undecided ?bool, mut window Window, mut cx WorkspaceContext) {
	// Each future owns the paths captured when inheritance began. A later
	// worktree switch must not redirect its database write to different roots.
	paths := self.ui.inherited_restrictions[task_id] or { return }
	self.ui.inherited_restrictions.delete(task_id)
	// A failed database check is treated as undecided, retaining the prompt.
	if source_has_undecided or { true } { return }
	cx.emit('database.keep_worktrees_restricted', self.id, {
		'paths':    paths.paths.clone().join('\n')
		'identity': paths.connection_identity or { '' }
	})
	self.worktree_trust_prompt_check = none
	self.ui.trust_check_generation++
	if self.active_modal('security') != none {
		self.ui.active_modal = none
		cx.emit('security.dismiss_inherited_restriction', self.modal_layer_id, {})
	}
}

pub fn (mut self Workspace) check_worktree_trust_prompt(mut window Window, mut cx WorkspaceContext) {
	paths := self.restricted_worktree_paths() or { return }
	self.ui.trust_check_generation++
	task := cx.allocate_id()
	self.worktree_trust_prompt_check = task
	cx.emit('database.has_undecided_restricted_worktrees', self.id, {
		'task_id':    task.str()
		'generation': self.ui.trust_check_generation.str()
		'paths':      paths.paths.clone().join('\n')
		'identity':   paths.connection_identity or { '' }
	})
}

pub fn (mut self Workspace) complete_worktree_trust_prompt(generation u64, has_undecided ?bool, mut window Window, mut cx WorkspaceContext) {
	if generation != self.ui.trust_check_generation || self.worktree_trust_prompt_check == none {
		return
	}
	self.worktree_trust_prompt_check = none
	if (has_undecided or { true }) && self.active_modal('security') == none {
		self.open_worktree_trust_security_modal(mut window, mut cx)
	}
}

pub fn (mut self Workspace) open_worktree_trust_security_modal(mut window Window, mut cx WorkspaceContext) {
	paths := self.restricted_worktree_paths() or { return }
	id := cx.allocate_id()
	if !self.project.local {
		cx.emit('project.resolve_home_directory', self.project.id, {
			'modal_id': id.str()
		})
	}
	self.toggle_modal(ModalState{ id: id, kind: 'security' }, mut window, mut cx)
	cx.emit('security.configure', id, {
		'paths':       paths.paths.clone().join('\n')
		'remote_host': paths.connection_identity or { '' }
		'home_dir':    if self.project.local { cx.home_dir or { '' } } else { '' }
	})
}

pub fn (self &Workspace) focus_handle() u64 {
	if index := self.pane_index(self.active_pane_id) { return self.panes[index].focus_id }
	return 0
}

pub struct DraggedDock {
pub:
	position DockPosition
}

pub fn (dock DraggedDock) render() Element { return Element{ kind: 'empty' } }
