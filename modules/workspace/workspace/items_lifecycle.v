// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (self &Workspace) client() u64 { return self.app_state.client_id }

pub fn (mut self Workspace) set_titlebar_item(item_id u64, mut window Window, mut cx WorkspaceContext) {
	self.titlebar_item = item_id
	cx.notify()
}

pub fn (mut self Workspace) clear_titlebar_item(mut window Window, mut cx WorkspaceContext) {
	if self.titlebar_item != none {
		self.titlebar_item = none
		if window.contains_focus(self.titlebar_focus_handle) {
			window.focus_id = self.fallback_focus_handle(window)
		}
		cx.notify()
	}
}

pub fn (mut self Workspace) set_window_tabs_item(item_id u64, mut cx WorkspaceContext) {
	self.window_tabs_item = item_id
	cx.notify()
}

pub fn (mut self Workspace) set_prompt_for_new_path(prompt string) {
	self.on_prompt_for_new_path = prompt.clone()
}

pub fn (mut self Workspace) set_prompt_for_open_path(prompt string) {
	self.on_prompt_for_open_path = prompt.clone()
}

pub fn (mut self Workspace) set_terminal_provider(provider_id u64) {
	self.terminal_provider = provider_id
}

pub fn (mut self Workspace) set_debugger_provider(provider_id u64) {
	self.debugger_provider = provider_id
}

pub fn (mut self Workspace) set_open_in_dev_container(value bool) {
	self.open_in_dev_container = value
}

pub fn (self &Workspace) open_in_dev_container() bool { return self.open_in_dev_container }

pub fn (mut self Workspace) set_dev_container_task(task_id u64) {
	self.dev_container_task = task_id
}

pub fn (self &Workspace) debugger_provider() ?u64 { return self.debugger_provider }

pub fn (self &Workspace) titlebar_item() ?u64 { return self.titlebar_item }

pub fn (mut self Workspace) prompt_for_open_path(options PathPromptOptions, lister_local bool, mode OpenPathPromptMode, mut window Window, mut cx WorkspaceContext) u64 {
	// TODO: use a supplied custom prompt unconditionally instead of gating it
	// behind the system-prompt setting; this also supports injected providers.
	mut configured := options.clone()
	using_system := lister_local && self.item_ops.use_system_path_prompts
	if using_system && configured.prompt == none {
		match mode {
			.current_window { configured.prompt = 'Open in This Window' }
			.new_window { configured.prompt = 'Open in New Window' }
			.select_path {}
		}
	}
	id := cx.allocate_id()
	self.item_ops.prompts[id] = PendingPathPrompt{ id: id, local: lister_local, mode: mode, options: configured, using_system: using_system }
	self.issue_path_prompt(id, mut window, mut cx)
	return id
}

fn (mut self Workspace) issue_path_prompt(prompt_id u64, mut window Window, mut cx WorkspaceContext) {
	prompt := self.item_ops.prompts[prompt_id] or { return }
	mut properties := {
		'prompt_id':   prompt_id.str()
		'mode':        prompt.mode.str()
		'files':       prompt.options.files.str()
		'directories': prompt.options.directories.str()
		'multiple':    prompt.options.multiple.str()
	}
	if label := prompt.options.prompt { properties['label'] = label.clone() }
	if name := prompt.suggested_name { properties['suggested_name'] = name.clone() }
	if prompt.new_path {
		mut relative_to := self.item_ops.home_dir.clone()
		if recent := self.most_recent_active_path() {
			if slash := recent.last_index('/') { relative_to = recent[..slash].clone() }
		} else {
			for tree in self.project.worktrees {
				if tree.local && tree.visible {
					relative_to = tree.abs_path.clone()
					break
				}
			}
		}
		properties['relative_to'] = relative_to
	}
	if prompt.using_system {
		cx.emit(if prompt.new_path { 'paths.prompt_new_system' } else { 'paths.prompt_open_system' }, window.id, properties)
	} else {
		provider := if prompt.new_path {
			self.on_prompt_for_new_path or { '' }
		} else {
			self.on_prompt_for_open_path or { '' }
		}
		properties['provider'] = provider
		cx.emit(if prompt.new_path { 'paths.prompt_new_custom' } else { 'paths.prompt_open_custom' }, self.id, properties)
	}
}

pub fn (mut self Workspace) complete_path_prompt(prompt_id u64, paths []string, open_in_new_window bool, cancelled bool, portal_error string, mut window Window, mut cx WorkspaceContext) {
	mut prompt := self.item_ops.prompts[prompt_id] or { return }
	if prompt.completed { return }
	if portal_error != '' && prompt.using_system {
		cx.emit('workspace.show_error', self.id, {
			'message': portal_error
			'kind':    'portal_error'
		})
		prompt.using_system = false
		self.item_ops.prompts[prompt_id] = prompt
		self.issue_path_prompt(prompt_id, mut window, mut cx)
		return
	}
	prompt.paths = paths.clone()
	prompt.open_in_new_window = if prompt.using_system {
		prompt.mode == .new_window
	} else {
		open_in_new_window
	}
	prompt.cancelled = cancelled
	prompt.completed = true
	self.item_ops.prompts[prompt_id] = prompt
	cx.emit('paths.prompt_completed', self.id, {
		'prompt_id': prompt_id.str()
		'cancelled': cancelled.str()
	})
}

pub fn (mut self Workspace) prompt_for_new_path(lister_local bool, suggested_name ?string, mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	using_system := !self.project.via_collab && !self.project.via_remote_server && self.item_ops.use_system_path_prompts
	self.item_ops.prompts[id] = PendingPathPrompt{ id: id, new_path: true, local: lister_local, suggested_name: suggested_name, using_system: using_system }
	self.issue_path_prompt(id, mut window, mut cx)
	return id
}

// Call a real V callback with a local project, opening an empty local workspace
// first when the current project cannot provide host filesystem access.
pub fn (mut self Workspace) with_local_workspace[T](callback fn (mut Workspace, mut Window, mut WorkspaceContext) T, mut window Window, mut cx WorkspaceContext) !T {
	if self.project.local { return callback(mut self, mut window, mut cx) }
	opened := Workspace.new_local([]string{}, self.app_state.clone(), none, self.project.cli_environment.clone(), .activate, mut cx)!
	return invoke_local_workspace_callback[T](opened, callback, mut cx)
}

pub fn (mut self Workspace) with_local_or_wsl_workspace[T](callback fn (mut Workspace, mut Window, mut WorkspaceContext) T, mut window Window, mut cx WorkspaceContext) !T {
	if self.project.local || (self.project.via_wsl && self.project.host_interop) {
		return callback(mut self, mut window, mut cx)
	}
	return self.with_local_workspace[T](callback, mut window, mut cx)
}

fn invoke_local_workspace_callback[T](opened OpenResult, callback fn (mut Workspace, mut Window, mut WorkspaceContext) T, mut cx WorkspaceContext) !T {
	view_index := cx.workspace_index(opened.workspace_id)
	window_index := cx.window_index(opened.window_id)
	if view_index < 0 || window_index < 0 {
		return error('newly opened workspace or window was released')
	}
	mut view := cx.workspaces[view_index].clone()
	mut target_window := cx.windows[window_index].clone()
	result := callback(mut view, mut target_window, mut cx)
	current_view_index := cx.workspace_index(opened.workspace_id)
	current_window_index := cx.window_index(opened.window_id)
	if current_view_index >= 0 { cx.workspaces[current_view_index] = view }
	if current_window_index >= 0 { cx.windows[current_window_index] = target_window }
	return result
}

pub fn (self &Workspace) worktrees() []Worktree { return self.project.worktrees.clone() }

pub fn (self &Workspace) visible_worktrees() []Worktree {
	return self.project.worktrees.filter(it.visible)
}

pub fn (self &Workspace) worktree_scans_complete(mut cx WorkspaceContext) bool {
	mut complete := true
	for tree in self.project.worktrees {
		if tree.local && !tree.scan_complete {
			complete = false
			cx.emit('worktree.await_scan', tree.id, {})
		}
	}
	return complete
}

pub fn close_global(mut cx WorkspaceContext) {
	// A lost project connection is the only caller: remove the active window.
	for window in cx.windows {
		if window.active {
			cx.emit('window.remove_deferred', window.id, {})
			break
		}
	}
}

pub fn (mut self Workspace) prepare_to_close(intent CloseIntent, mut window Window, mut cx WorkspaceContext) u64 {
	if intent == .close_window { self.removing = true }
	id := cx.allocate_id()
	mut workspace_count := 0
	mut remaining_workspaces := 0
	for candidate in cx.windows {
		if !candidate.multi_workspace { continue }
		workspace_count++
		if candidate.id == window.id { continue }
		index := cx.workspace_index(candidate.workspace_id)
		if index >= 0 && !cx.workspaces[index].removing { remaining_workspaces++ }
	}
	save_last := intent != .replace_window && remaining_workspaces == 0 && self.item_ops.closing_last_window_quits
	allow_hot_exit := intent == .quit || save_last || self.visible_worktrees().len > 0
	mut pending := PendingClose{ id: id, intent: intent, save_last_workspace: save_last, allow_hot_exit: allow_hot_exit }
	mut call_in_room := false
	mut sharing_project := false
	if call := self.active_global_call() {
		call_in_room = call.in_room
		sharing_project = call.sharing_project
	}
	if call_in_room && workspace_count == 1 {
		if intent == .close_window {
			pending.awaiting_call_prompt = true
			cx.emit('workspace.activate', self.id, {})
			cx.emit('window.prompt_leave_call', window.id, {
				'operation_id': id.str()
				'message':      'Do you want to leave the current call?'
				'buttons':      'Close window and hang up|Cancel'
			})
		} else if intent == .replace_window && sharing_project {
			cx.emit('call.unshare_project', self.project.id, {})
		}
	}
	self.item_ops.closes[id] = pending
	if !pending.awaiting_call_prompt { self.begin_close_save(id, mut window, mut cx) }
	return id
}

pub fn (mut self Workspace) complete_close_call_prompt(operation_id u64, answer ?int, mut window Window, mut cx WorkspaceContext) {
	mut pending := self.item_ops.closes[operation_id] or { return }
	if !pending.awaiting_call_prompt || pending.completed { return }
	pending.awaiting_call_prompt = false
	if answer == ?int(1) {
		pending.completed = true
		pending.allowed = false
		self.item_ops.closes[operation_id] = pending
		return
	}
	cx.emit('call.hang_up', self.id, {
		'close_operation_id': operation_id.str()
	})
	self.item_ops.closes[operation_id] = pending
	// The host calls complete_close_hang_up after either success or a logged error.
}

pub fn (mut self Workspace) complete_close_hang_up(operation_id u64, mut window Window, mut cx WorkspaceContext) {
	self.begin_close_save(operation_id, mut window, mut cx)
}

fn (mut self Workspace) begin_close_save(operation_id u64, mut window Window, mut cx WorkspaceContext) {
	mut pending := self.item_ops.closes[operation_id] or { return }
	if pending.completed { return }
	pending.awaiting_save = true
	self.item_ops.closes[operation_id] = pending
	save_id := self.save_all_internal(.close, pending.allow_hot_exit, mut window, mut cx)
	if mut active := self.item_ops.closes[operation_id] {
		active.save_operation_id = save_id
		self.item_ops.closes[operation_id] = active
	}
	cx.emit('workspace.await_close_save', self.id, {
		'close_operation_id': operation_id.str()
		'save_operation_id':  save_id.str()
	})
	if result := self.item_ops.saves[save_id] {
		if result.completed {
			self.complete_close_save(operation_id, result.allowed, mut window, mut cx)
		}
	}
}

pub fn (mut self Workspace) complete_close_save(operation_id u64, allowed bool, mut window Window, mut cx WorkspaceContext) {
	mut pending := self.item_ops.closes[operation_id] or { return }
	if !pending.awaiting_save || pending.completed { return }
	pending.awaiting_save = false
	pending.completed = true
	pending.allowed = allowed
	self.item_ops.closes[operation_id] = pending
	// Closing removes the workspace from the session except when quitting or
	// preserving the last restorable workspace for the platform's hot exit.
	if allowed && pending.intent != .quit && !pending.save_last_workspace {
		self.remove_from_session(mut window, mut cx)
	}
}

pub fn (mut self Workspace) save_all(action SaveAll, mut window Window, mut cx WorkspaceContext) u64 {
	return self.save_all_internal(action.save_intent or { SaveIntent.save_all }, true, mut window, mut cx)
}

pub fn (mut self Workspace) save_all_internal(intent SaveIntent, allow_hot_exit bool, mut window Window, mut cx WorkspaceContext) u64 {
	id := cx.allocate_id()
	mut state := PendingSave{ id: id, intent: intent, allow_hot_exit: allow_hot_exit }
	if self.project.disconnected {
		state.completed = true
		self.item_ops.saves[id] = state.clone()
		return id
	}
	for pane in self.panes {
		for item in pane.items {
			if !item.dirty { continue }
			cx.emit('item.tab_content_text', item.id, {
				'detail': '0'
			})
			if intent == .close && allow_hot_exit && item.serializable && item.hot_exit_serialization_available {
				state.serialize_ids << item.id
				state.serialized_order << item.id
				cx.emit('item.serialize_hot_exit', item.id, {
					'save_operation_id': id.str()
					'workspace_id':      self.id.str()
				})
			} else {
				state.item_ids << item.id
			}
		}
	}
	state.serializing = state.serialize_ids.len > 0
	self.item_ops.saves[id] = state.clone()
	if !state.serializing { self.prepare_save_prompt(id, mut window, mut cx) }
	return id
}

pub fn (mut self Workspace) complete_hot_exit_item(save_id u64, item_id u64, succeeded bool, mut window Window, mut cx WorkspaceContext) {
	mut state := self.item_ops.saves[save_id] or { return }
	index := state.serialize_ids.index(item_id)
	if index < 0 || state.completed { return }
	state.serialize_ids.delete(index)
	if !succeeded { state.serialization_failures[item_id] = true }
	state.serializing = state.serialize_ids.len > 0
	if !state.serializing {
		for id in state.serialized_order {
			if state.serialization_failures[id] { state.item_ids << id }
		}
	}
	self.item_ops.saves[save_id] = state.clone()
	if !state.serializing { self.prepare_save_prompt(save_id, mut window, mut cx) }
}

fn (mut self Workspace) prepare_save_prompt(save_id u64, mut window Window, mut cx WorkspaceContext) {
	mut state := self.item_ops.saves[save_id] or { return }
	if state.intent == .close && state.item_ids.len > 0 {
		cx.emit('workspace.activate', self.id, {})
		if state.item_ids.len > 1 {
			state.prompting = true
			mut names := []string{}
			for item_id in state.item_ids {
				if item := self.item_by_id(item_id) { names << item.title }
			}
			self.item_ops.saves[save_id] = state.clone()
			cx.emit('window.prompt_save_all', window.id, {
				'save_operation_id': save_id.str()
				'message':           'Do you want to save all changes in the following files?'
				'detail':            names.join('\n')
				'buttons':           'Save all|Discard all|Cancel'
			})
			return
		}
	}
	self.advance_save_all(save_id, mut window, mut cx)
}

pub fn (mut self Workspace) complete_save_all_prompt(save_id u64, answer ?int, mut window Window, mut cx WorkspaceContext) {
	mut state := self.item_ops.saves[save_id] or { return }
	if !state.prompting || state.completed { return }
	state.prompting = false
	if value := answer {
		match value {
			0 { state.intent = .save_all }
			1 { state.intent = .skip }
			2 {
				state.completed = true
				state.allowed = false
			}
			else {}
		}
	}
	self.item_ops.saves[save_id] = state.clone()
	if !state.completed {
		self.advance_save_all(save_id, mut window, mut cx)
	} else {
		self.finish_save_all(save_id, mut window, mut cx)
	}
}

fn (mut self Workspace) advance_save_all(save_id u64, mut window Window, mut cx WorkspaceContext) {
	mut state := self.item_ops.saves[save_id] or { return }
	if state.completed || state.awaiting_item || state.serializing || state.prompting { return }
	for state.index < state.item_ids.len {
		item_id := state.item_ids[state.index]
		if item := self.item_by_id(item_id) {
			if item.singleton || item.entry_ids.len > 0 {
				state.awaiting_item = true
				self.item_ops.saves[save_id] = state.clone()
				cx.emit('pane.save_item', item_id, {
					'save_operation_id': save_id.str()
					'intent':            state.intent.str()
					'project_id':        self.project.id.str()
				})
				return
			}
		}
		state.index++
	}
	state.completed = true
	self.item_ops.saves[save_id] = state.clone()
	self.finish_save_all(save_id, mut window, mut cx)
}

pub fn (mut self Workspace) complete_save_item(save_id u64, allowed bool, save_error string, mut window Window, mut cx WorkspaceContext) {
	mut state := self.item_ops.saves[save_id] or { return }
	if state.completed || !state.awaiting_item { return }
	state.awaiting_item = false
	if !allowed || save_error != '' {
		state.allowed = false
		state.completed = true
		state.error = save_error.clone()
		if save_error != '' {
			cx.emit('log.error', self.id, {
				'message': save_error
			})
		}
	} else {
		state.index++
	}
	self.item_ops.saves[save_id] = state.clone()
	if !state.completed {
		self.advance_save_all(save_id, mut window, mut cx)
	} else {
		self.finish_save_all(save_id, mut window, mut cx)
	}
}

fn (mut self Workspace) finish_save_all(save_id u64, mut window Window, mut cx WorkspaceContext) {
	state := self.item_ops.saves[save_id] or { return }
	if !state.completed { return }
	cx.emit('workspace.save_all_completed', self.id, {
		'save_operation_id': save_id.str()
		'allowed':           state.allowed.str()
		'error':             state.error
	})
	for close_id in self.item_ops.closes.keys() {
		close := self.item_ops.closes[close_id] or { continue }
		if close.awaiting_save && close.save_operation_id == save_id {
			self.complete_close_save(close_id, state.allowed, mut window, mut cx)
		}
	}
}

pub fn (mut self Workspace) send_keystrokes(action SendKeystrokes, mut window Window, mut cx WorkspaceContext) u64 {
	mut keys := []string{}
	for key in action.keys.split(' ') {
		if key == '' || key in self.item_ops.invalid_keystrokes { continue }
		keys << if key in self.item_ops.key_mappings {
			self.item_ops.key_mappings[key]
		} else {
			key
		}
	}
	return self.send_keystrokes_impl(keys, mut window, mut cx)
}

pub fn (mut self Workspace) send_keystrokes_impl(keys []string, mut window Window, mut cx WorkspaceContext) u64 {
	sequence := keys.map('${it.len}:${it}').join('')
	if sequence in self.item_ops.keystroke_dispatched {
		cx.emit('action.propagate', self.id, {})
		return self.item_ops.keystroke_task_id
	}
	self.item_ops.keystroke_dispatched << sequence
	self.item_ops.keystroke_queue << keys
	if self.item_ops.keystroke_task_id == 0 {
		self.item_ops.keystroke_task_id = cx.allocate_id()
		self.item_ops.keystroke_count = 0
		self.dispatch_next_keystroke(mut window, mut cx)
	}
	return self.item_ops.keystroke_task_id
}

fn (mut self Workspace) dispatch_next_keystroke(mut window Window, mut cx WorkspaceContext) {
	// Limit dispatch to 100 keystrokes to avoid infinite recursive bindings.
	if self.item_ops.keystroke_queue.len == 0 || self.item_ops.keystroke_count >= 100 {
		if self.item_ops.keystroke_count >= 100 {
			cx.emit('log.error', self.id, {
				'message': 'over 100 keystrokes passed to send_keystrokes'
			})
		}
		self.item_ops.keystroke_dispatched.clear()
		self.item_ops.keystroke_queue.clear()
		self.item_ops.keystroke_task_id = 0
		self.item_ops.keystroke_count = 0
		return
	}
	key := self.item_ops.keystroke_queue[0].clone()
	self.item_ops.keystroke_queue.delete(0)
	self.item_ops.keystroke_count++
	cx.emit('window.dispatch_keystroke', window.id, {
		'key':            key
		'task_id':        self.item_ops.keystroke_task_id.str()
		'previous_focus': window.focus_id.str()
	})
}

pub fn (mut self Workspace) complete_keystroke(task_id u64, focus_changed bool, mut window Window, mut cx WorkspaceContext) {
	if task_id != self.item_ops.keystroke_task_id || task_id == 0 { return }
	if focus_changed {
		// Drawing schedules FocusChanged effects before the next key, which Vim
		// bindings depend on. Continue only after the host yields that effect cycle.
		cx.emit('window.draw_clear_and_yield', window.id, {
			'keystroke_task_id': task_id.str()
		})
	} else {
		self.dispatch_next_keystroke(mut window, mut cx)
	}
}

pub fn (mut self Workspace) complete_keystroke_focus_flush(task_id u64, mut window Window, mut cx WorkspaceContext) {
	if task_id == self.item_ops.keystroke_task_id && task_id != 0 {
		self.dispatch_next_keystroke(mut window, mut cx)
	}
}
