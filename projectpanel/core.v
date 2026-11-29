// SPDX-License-Identifier: GPL-3.0-or-later
module projectpanel

pub fn init(mut cx PanelContext) {
	if cx.initialized { return }
	cx.initialized = true
	for action in workspace_actions() {
		cx.emit(NativeEffect{ kind: .subscribe, message: 'workspace.action', text: action })
	}
	cx.emit(NativeEffect{ kind: .subscribe, message: 'workspace.action_renderer', text: 'FileHistory' })
}

pub fn workspace_actions() []string {
	return ['ToggleFocus', 'Toggle', 'ToggleHideGitIgnore', 'ToggleHideHidden', 'CollapseAllEntries',
		'ExpandAllEntries', 'Rename', 'Duplicate', 'Delete']
}

pub fn (panel &ProjectPanel) workspace_file_history_callback(cx &PanelContext) ?Callback {
	if !cx.window.panel_contains_focus || panel.selected_entry_project_path(cx) == none {
		return none
	}
	return Callback{ kind: .workspace_file_history, weak_panel: panel.id }
}

pub fn project_panel_new(project_id u64, workspace_id u64, mut cx PanelContext) !ProjectPanel {
	project := cx.project_snapshot(project_id) or { return error('project does not exist') }
	if cx.workspace_snapshot(workspace_id) == none { return error('workspace has been released') }
	mut panel := ProjectPanel{ id: cx.allocate_id(), project: project_id, fs: project.fs_id, workspace: workspace_id, focus_handle: cx.allocate_id(), filename_editor: cx.allocate_id(), scroll_handle: ScrollHandle{ id: cx.allocate_id() }, last_reported_update: cx.now_ms, undo_manager: cx.allocate_id(), observed_settings: cx.settings }
	for id in [panel.id, project_id, project.fs_id, panel.focus_handle, panel.filename_editor,
		panel.scroll_handle.id, panel.undo_manager] {
		cx.retain(id)
	}
	for topic in ['focus', 'git_store', 'project', 'filename_editor', 'file_icons', 'settings_store',
		'panel_events'] {
		subscription := cx.allocate_id()
		panel.subscriptions << subscription
		cx.emit(NativeEffect{ kind: .subscribe, id: subscription, other_id: panel.id, message: topic })
	}
	panel.update_visible_entries(none, false, false, mut cx)
	return panel
}

pub fn project_panel_load(project_id u64, workspace_id u64, mut cx PanelContext) !ProjectPanel {
	if cx.workspace_snapshot(workspace_id) == none { return error('workspace has been released') }
	return project_panel_new(project_id, workspace_id, mut cx)
}

pub fn (mut panel ProjectPanel) focus_in(mut cx PanelContext) {
	if !cx.window.panel_contains_focus { panel.emit_event(Event{ kind: .focus }, mut cx) }
}

pub fn (panel &ProjectPanel) contains_focus(cx &PanelContext) bool {
	if cx.window.panel_contains_focus { return true }
	if menu := panel.context_menu_snapshot() { return cx.window.focused_id == menu.focus_handle }
	return false
}

pub fn (panel &ProjectPanel) focus_handle() u64 { return panel.focus_handle }

pub fn (mut panel ProjectPanel) on_git_event(event string, mut cx PanelContext) {
	if event in ['statuses_changed', 'repository_added', 'diff_base_changed', 'repository_removed'] {
		panel.update_visible_entries(none, false, false, mut cx)
		cx.notify(panel.id)
	}
}

pub fn (panel &ProjectPanel) on_file_icons_changed(mut cx PanelContext) { cx.notify(panel.id) }

pub fn (mut panel ProjectPanel) on_project_event(event string, worktree_id u64, entry_id ?u64, mut cx PanelContext) {
	match event {
		'active_entry_changed' {
			if id := entry_id {
				if cx.settings.auto_reveal_entries { panel.reveal_entry(id, true, mut cx) or {} }
			} else if !panel.active_diff_view(&cx) {
				panel.marked_entries.clear()
			}
		}
		'reveal_in_project_panel' {
			if id := entry_id {
				panel.reveal_entry(id, false, mut cx) or {
					cx.log(err.msg())
					return
				}
				panel.emit_event(Event{ kind: .activate }, mut cx)
			}
		}
		'activate_project_panel' { panel.emit_event(Event{ kind: .activate }, mut cx) }
		'disk_based_diagnostics_finished', 'diagnostics_updated' {
			if cx.settings.show_diagnostics != .off {
				old := panel.diagnostic_summary_update
				if id := old { panel.timers.delete(id) }
				panel.diagnostic_summary_update = panel.start_timer('diagnostics', 30, 0, 0, Point{}, 0, mut cx)
			}
		}
		'worktree_removed' {
			panel.state.expanded_dir_ids.delete(worktree_id)
			panel.update_visible_entries(none, false, false, mut cx)
			cx.notify(panel.id)
		}
		'worktree_updated_entries', 'worktree_added', 'worktree_order_changed' {
			panel.update_visible_entries(none, false, false, mut cx)
			cx.notify(panel.id)
		}
		'expanded_all_for_entry' {
			if id := entry_id {
				panel.synchronously_expand_all_directories(worktree_id, id, mut cx)
			}
		}
		else {}
	}
}

pub fn (mut panel ProjectPanel) on_editor_event(event string, text string, mut cx PanelContext) {
	match event {
		'buffer_edited' {
			panel.filename_text = text
			panel.populate_validation_error(mut cx)
			panel.autoscroll(mut cx)
		}
		'selections_changed' { panel.autoscroll(mut cx) }
		'blurred' {
			if !cx.window.active { return }
			if edit := panel.edit_snapshot() {
				if edit.processing_filename == none {
					if panel.confirm_edit(false, mut cx) == none {
						panel.discard_edit_state(mut cx)
					}
				}
			}
		}
		else {}
	}
}

pub fn (mut panel ProjectPanel) on_settings_changed(mut cx PanelContext) {
	old := panel.observed_settings
	new_settings := cx.settings
	if old == new_settings { return }
	// Separate source observer branches may restart the same task; their flags
	// are retained across replacement exactly as in update_visible_entries.
	if old.hide_gitignore != new_settings.hide_gitignore {
		panel.update_visible_entries(none, false, false, mut cx)
	}
	if old.hide_root != new_settings.hide_root {
		panel.update_visible_entries(none, false, false, mut cx)
	}
	if old.hide_hidden != new_settings.hide_hidden {
		panel.update_visible_entries(none, false, false, mut cx)
	}
	if old.sort_mode != new_settings.sort_mode {
		panel.update_visible_entries(none, false, false, mut cx)
	}
	if old.sort_order != new_settings.sort_order {
		panel.update_visible_entries(none, false, false, mut cx)
	}
	if old.sticky_scroll && !new_settings.sticky_scroll { panel.sticky_items_count = 0 }
	panel.observed_settings = new_settings
	panel.update_diagnostics(mut cx)
	cx.notify(panel.id)
}

pub fn (mut panel ProjectPanel) dispatch_workspace_action(action string, toggle_result ?bool, mut cx PanelContext) bool {
	return panel.dispatch_workspace_action_options(action, toggle_result, false, mut cx)
}

pub fn (mut panel ProjectPanel) dispatch_workspace_action_options(action string, toggle_result ?bool, skip_prompt bool, mut cx PanelContext) bool {
	match action {
		'ToggleFocus' {
			cx.emit(NativeEffect{ kind: .workspace_toggle_panel, id: panel.workspace, message: project_panel_key })
		}
		'Toggle' {
			if toggled := toggle_result {
				if !toggled {
					cx.emit(NativeEffect{ kind: .workspace_close_panel, id: panel.workspace, message: project_panel_key })
				}
			} else {
				cx.emit(NativeEffect{ kind: .workspace_toggle_panel, id: panel.workspace, message: project_panel_key })
			}
		}
		'ToggleHideGitIgnore' {
			cx.emit(NativeEffect{ kind: .settings_update, message: 'project_panel.hide_gitignore', flag: !cx.persisted_hide_gitignore() })
		}
		'ToggleHideHidden' {
			cx.emit(NativeEffect{ kind: .settings_update, message: 'project_panel.hide_hidden', flag: !cx.persisted_hide_hidden() })
		}
		'CollapseAllEntries' { panel.collapse_all_entries(mut cx) }
		'ExpandAllEntries' { panel.expand_all_entries(mut cx) }
		'Rename', 'Duplicate' {
			cx.emit(NativeEffect{ kind: .workspace_open_panel, id: panel.workspace, message: project_panel_key })
			if action == 'Rename' && panel.marked_entries.len > 0 {
				first := panel.marked_entries[0]
				panel.marked_entries.clear()
				panel.selection = first
			}
			panel.dispatch_action(action, false, none, mut cx)
		}
		'Delete' { panel.delete(skip_prompt, mut cx) }
		'FileHistory' { return panel.dispatch_action(action, false, none, mut cx) }
		else { return false }
	}
	return true
}

pub fn (mut panel ProjectPanel) start_native(kind string, request NativeRequest, mut cx PanelContext) u64 {
	mut value := request.clone()
	value.panel_id = panel.id
	value.project_id = panel.project
	value.workspace_id = panel.workspace
	if value.retained_ids.len == 0 { value.retained_ids = [panel.project] }
	id := cx.allocate_id()
	waiting := cx.request(value)
	panel.operations[id] = Operation{ id: id, kind: kind, waiting: [waiting] }
	return id
}

fn (mut panel ProjectPanel) continue_native(mut operation Operation, request NativeRequest, mut cx PanelContext) {
	mut value := request.clone()
	value.panel_id = panel.id
	value.project_id = panel.project
	value.workspace_id = panel.workspace
	if value.retained_ids.len == 0 { value.retained_ids = [panel.project] }
	operation.waiting = [cx.request(value)]
	panel.operations[operation.id] = operation.clone()
}

pub fn (mut panel ProjectPanel) record_changes(changes []Change, mut cx PanelContext) {
	panel.start_native('record', NativeRequest{ kind: .record_changes, entry_id: panel.undo_manager, changes: changes }, mut cx)
}

pub fn (mut panel ProjectPanel) complete_request(id u64, reply NativeReply, mut cx PanelContext) bool {
	if !cx.complete(id, reply) { return false }
	panel.advance(mut cx)
	return true
}

pub fn (mut panel ProjectPanel) start_timer(kind string, delay_ms i64, entry_id u64, worktree_id u64, point Point, number f32, mut cx PanelContext) u64 {
	id := cx.allocate_id()
	panel.timers[id] = TimerTask{ id: id, due_ms: cx.now_ms + delay_ms, kind: kind, entry_id: entry_id, worktree_id: worktree_id, point: point, number: number }
	return id
}

pub fn (panel &ProjectPanel) timer_snapshot(id u64) ?TimerTask {
	if value := panel.timers[id] { return value.clone() }
	return none
}

pub fn (mut panel ProjectPanel) advance(mut cx PanelContext) {
	if !panel.alive { return }
	for id in panel.timers.keys() {
		task := panel.timer_snapshot(id) or { continue }
		if task.due_ms > cx.now_ms { continue }
		panel.timers.delete(id)
		match task.kind {
			'diagnostics' {
				if panel.diagnostic_summary_update == ?u64(id) {
					panel.diagnostic_summary_update = none
					panel.update_diagnostics(mut cx)
					cx.notify(panel.id)
				}
			}
			'hover_expand' {
				if panel.hover_expand_task == ?u64(id) {
					panel.hover_expand_task = none
					if target := panel.drag_target_snapshot() {
						if !target.background && target.entry_id == task.entry_id && task.bounds.contains(cx.window.mouse_position) {
							panel.expand_entry(task.worktree_id, task.entry_id, mut cx)
							panel.update_visible_entries(SelectedEntry{task.worktree_id, task.entry_id}, false, false, mut cx)
							cx.notify(panel.id)
						}
					}
				}
			}
			'hover_scroll' {
				if panel.hover_scroll_task == ?u64(id) {
					panel.scroll_handle.offset.y += task.number
					cx.emit(NativeEffect{ kind: .set_scroll_offset, id: panel.scroll_handle.id, point: panel.scroll_handle.offset })
					// The pinned source returns after the first successful update.
					// Preserve its ready task handle until clear_drag_state takes it.
					cx.notify(panel.id)
				}
			}
			'rename_after_transfer' { panel.rename_impl(panel.filename_selection, mut cx) }
			'preload' { panel.preload_initial_entry_icons(mut cx) }
			else {}
		}
	}
	for id in panel.operations.keys() {
		mut operation := panel.operation_snapshot(id) or { continue }
		if operation.waiting.len == 0 { continue }
		// Rust awaits task vectors in source order even if later replies arrive first.
		for operation.waiting.len > 0 {
			reply := cx.take_reply(operation.waiting[0]) or { break }
			operation.waiting.delete(0)
			operation.results << reply
		}
		if operation.waiting.len > 0 {
			panel.operations[id] = operation
			continue
		}
		panel.operations.delete(id)
		retained := operation.retained_ids.clone()
		panel.finish_operation(mut operation, mut cx)
		if id !in panel.operations {
			for held in retained { cx.release_id(held) }
		}
	}
}

pub fn (mut panel ProjectPanel) release(mut cx PanelContext) {
	if !panel.alive || panel.owner_released { return }
	panel.owner_released = true
	cx.release_id(panel.id)
	panel.collect_released(mut cx)
}

pub fn (mut panel ProjectPanel) collect_released(mut cx PanelContext) {
	if !panel.alive || !panel.owner_released || cx.refs[panel.id] > 0 { return }
	for id in panel.operations.keys() {
		if operation := panel.operation_snapshot(id) {
			for request in operation.waiting { cx.cancel_request(request) }
			for held in operation.retained_ids { cx.release_id(held) }
		}
	}
	panel.operations.clear()
	panel.timers.clear()
	panel.pending_visibility = none
	panel.drop_context_menu(mut cx)
	for subscription in panel.subscriptions {
		cx.emit(NativeEffect{ kind: .unsubscribe, id: subscription })
	}
	panel.subscriptions.clear()
	for id in [panel.project, panel.fs, panel.focus_handle, panel.filename_editor,
		panel.scroll_handle.id, panel.undo_manager] {
		cx.release_id(id)
	}
	panel.alive = false
}

pub fn (panel &ProjectPanel) position(cx &PanelContext) DockPosition {
	return if cx.settings.dock == .right { .right } else { .left }
}

pub fn (panel &ProjectPanel) position_is_valid(position DockPosition) bool {
	return position in [.left, .right]
}

pub fn (mut panel ProjectPanel) set_position(position DockPosition, mut cx PanelContext) {
	cx.emit(NativeEffect{
		kind:    .settings_update
		message: 'project_panel.dock'
		text:    if position == .right {
			'right'
		} else {
			'left'
		}
	})
}

pub fn (panel &ProjectPanel) default_size(cx &PanelContext) f32 { return cx.settings.default_width }

pub fn (panel &ProjectPanel) icon(cx &PanelContext) ?string {
	if cx.settings.button { return 'FileTree' }
	return none
}

pub fn (panel &ProjectPanel) icon_tooltip() ?string { return 'Project Panel' }

pub fn (panel &ProjectPanel) toggle_action() string { return 'ToggleFocus' }

pub fn project_panel_persistent_name() string { return 'Project Panel' }

pub fn project_panel_panel_key() string { return project_panel_key }

pub fn (panel &ProjectPanel) starts_open(cx &PanelContext) bool {
	if !cx.settings.starts_open { return false }
	project := panel.project_snapshot(cx) or { return false }
	for tree in project.visible_worktrees() {
		if entry := tree.root_entry() {
			if entry.is_dir() { return true }
		}
	}
	return false
}

pub fn (mut panel ProjectPanel) set_active(active bool, mut cx PanelContext) {
	if active { panel.start_native('preload', NativeRequest{ kind: .defer }, mut cx) }
}

pub fn (panel &ProjectPanel) activation_priority() u32 { return 1 }

pub fn (panel &ProjectPanel) hide_button_setting() NativeEffect {
	return NativeEffect{ kind: .settings_update, message: 'project_panel.button', flag: false }
}
