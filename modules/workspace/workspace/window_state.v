// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (mut self Workspace) active_item_path_changed(focus_changed bool, mut window Window, mut cx WorkspaceContext) {
	cx.events << 'active_item_changed:${self.id}'
	mut active := ?ProjectPath(none)
	if item := self.follow_active_item() {
		if path := item.project_path { active = path.clone() }
	}
	changed := active != self.last_active_project_path
	// Infer the active repository only from singleton items. A multibuffer's
	// cursor location does not imply that the user wants another repository.
	if path := active {
		self.project.active_project_path = path.clone()
		if focus_changed {
			if item := self.follow_active_item() {
				if item.singleton {
					self.project.active_repository_path = path.clone()
					cx.emit('git.set_active_repo_for_path', self.project.id, {
						'path': path.key()
					})
				}
			}
		}
		if changed && !self.is_deleted_history_path(path.clone()) && self.remember_navigation_history_path(path.clone()) {
			self.serialize_workspace(mut window, mut cx)
		}
	} else {
		self.project.active_project_path = none
		if changed { self.last_active_project_path = none }
	}
	self.update_window_title(mut window, mut cx)
}

// Several workspaces can share one platform window. Only its active workspace
// owns title and edited-indicator writes; otherwise background events would
// overwrite the current workspace's chrome. An absent shared cell owns it.
pub fn (self &Workspace) owns_window_chrome() bool {
	if active := self.active_workspace_id { return active == self.id }
	return true
}

pub fn (mut self Workspace) update_window_title(mut window Window, mut cx WorkspaceContext) {
	if !self.owns_window_chrome() { return }
	self.apply_window_title(mut window, mut cx)
}

// Git events only need a title refresh when the template asks for the branch.
pub fn (self &Workspace) window_title_needs_branch(cx &WorkspaceContext) bool {
	return WindowTitleNeeds.from_template(cx.window_title_format).branch
}

pub fn (mut self Workspace) apply_window_title(mut window Window, mut cx WorkspaceContext) {
	mut path := ?ProjectPath(none)
	if item := self.follow_active_item() {
		if project_path := item.project_path { path = project_path.clone() }
	}
	title_settings := TitleSettings{ format: cx.window_title_format.clone(), separator: cx.window_title_separator.clone() }
	if self.last_window_title_settings != ?TitleSettings(title_settings) {
		self.last_window_title_settings = title_settings
	}
	needs := WindowTitleNeeds.from_template(cx.window_title_format)
	context := window_title_context(self.project, path, needs, cx)
	mut title := render_window_title_format(cx.window_title_format, cx.window_title_separator, context)
	// A template containing only empty/unknown values falls back to the normal title.
	if title.trim_space() == '' && cx.default_window_title_format != '' {
		default_needs := WindowTitleNeeds.from_template(cx.default_window_title_format)
		default_context := window_title_context(self.project, path, default_needs, cx)
		title = render_window_title_format(cx.default_window_title_format, cx.window_title_separator, default_context)
	}
	if self.project.via_collab {
		title += ' ↙'
	} else if self.project.shared {
		title += ' ↗'
	}
	window.document_path = none
	if project_path := path {
		if absolute := self.project.absolute_path(project_path.clone()) {
			window.document_path = absolute.clone()
		}
	}
	cx.emit('window.set_document_path', window.id, {
		'path': if absolute := window.document_path { absolute.clone() } else { '' }
	})
	if last := self.last_window_title {
		if last == title { return }
	}
	window.title = title.clone()
	cx.emit('window.set_title', window.id, {
		'title': title.clone()
	})
	cx.emit('system_tabs.update_title', window.id, {
		'title': title.clone()
	})
	self.last_window_title = title.clone()
}

pub fn (self &Workspace) is_window_edited() bool {
	return !self.project.disconnected && self.dirty_items.len > 0
}

pub fn window_title_context(project &Project, path &?ProjectPath, needs WindowTitleNeeds, cx &WorkspaceContext) WindowTitleContext {
	mut context := WindowTitleContext{ project_name: project_window_title(project) }
	if project_path := *path {
		normalized := project_path.path.replace('\\', '/')
		name := normalized.all_after_last('/')
		if name != '' {
			context.file_name = name.clone()
		} else if tree := project.worktree_for_id(project_path.worktree_id) {
			context.file_name = tree.root_name.clone()
		}
		if needs.file_path {
			if absolute := project.absolute_path(project_path.clone()) {
				context.file_path = absolute.clone()
			}
		}
		if needs.relative_path && normalized != '' {
			context.relative_path = if project.path_style == 'windows' {
				normalized.replace('/', '\\')
			} else {
				normalized.clone()
			}
		}
		if needs.file_stem && name != '' {
			// A leading dot alone is part of the stem; only a later extension is removed.
			if dot := name.last_index('.') {
				context.file_stem = if dot > 0 { name[..dot].clone() } else { name.clone() }
			} else {
				context.file_stem = name.clone()
			}
		}
	}
	if needs.remote {
		if project.remote_name != '' { context.remote_name = project.remote_name.clone() }
		if project.remote_host != '' { context.remote_host = project.remote_host.clone() }
	}
	if needs.branch {
		if branch := project.branch { context.branch = branch.clone() }
	}
	if needs.app_name { context.app_name = cx.app_name.clone() }
	return context
}

pub fn project_window_title(project &Project) string {
	mut names := []string{}
	for tree in project.worktrees { if tree.visible { names << tree.root_name.clone() } }
	title := names.join(', ')
	// Keep the normal untitled-window text rather than displaying a blank title.
	return if title == '' { 'empty project' } else { title }
}

pub fn (mut self Workspace) update_window_edited(mut window Window, mut cx WorkspaceContext) {
	if !self.owns_window_chrome() { return }
	edited := self.is_window_edited()
	if edited != self.window_edited {
		self.window_edited = edited
		window.edited = edited
		cx.emit('window.set_edited', window.id, {
			'edited': edited.str()
		})
	}
}

// Reapply both values when this workspace becomes active. Another workspace
// may have changed the shared OS window while this one's caches stayed equal.
pub fn (mut self Workspace) refresh_window_state(mut window Window, mut cx WorkspaceContext) {
	self.last_window_title = none
	self.apply_window_title(mut window, mut cx)
	self.window_edited = self.is_window_edited()
	window.edited = self.window_edited
	cx.emit('window.set_edited', window.id, {
		'edited': window.edited.str()
	})
}

pub fn (mut self Workspace) update_item_dirty_state(item Item, mut window Window, mut cx WorkspaceContext) {
	was_dirty := item.id in self.dirty_items
	if item.dirty == was_dirty { return }
	if was_dirty {
		self.dirty_items.delete(item.id)
		self.update_window_edited(mut window, mut cx)
		return
	}
	if !window.multi_workspace { return }
	self.dirty_items[item.id] = true
	cx.emit('item.observe_release', item.id, {
		'workspace_id': self.id.str()
		'window_id':    window.id.str()
	})
	self.update_window_edited(mut window, mut cx)
}

pub fn (mut self Workspace) dirty_item_released(item_id u64, mut window Window, mut cx WorkspaceContext) {
	self.dirty_items.delete(item_id)
	self.update_window_edited(mut window, mut cx)
}

pub fn (self &Workspace) render_notifications() ?Element {
	if self.notifications.len == 0 { return none }
	mut result := Element{ kind: 'column', id: 'notifications', properties: {
		'position': 'absolute'
		'right':    '12'
		'bottom':   '12'
		'width':    '448'
		'height':   '100%'
		'justify':  'end'
		'gap':      '8'
	} }
	for notification in self.notifications {
		result.children << Element{ kind: 'notification', id: notification.id.clone(), text: notification.message.clone(), properties: {
			'view_id':  notification.view_id.str()
			'severity': notification.severity.clone()
		} }
	}
	return result
}
