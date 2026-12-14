// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

pub fn (self &Workspace) key_context(cx &WorkspaceContext) KeyContext {
	mut context := KeyContext{
		flags:  ['Workspace']
		values: {
			'os':              cx.platform_os
			'keyboard_layout': cx.keyboard_layout
		}
	}
	if provider := self.debugger_provider {
		if status := cx.persistence.debugger_thread_states[provider] {
			match status {
				'running', 'stepping' { context.flags << 'debugger_running' }
				'stopped' { context.flags << 'debugger_stopped' }
				else {}
			}
			// The live-session flag includes running, stepping, and paused sessions;
			// debugger_running only means the debuggee is actually executing.
			if status in ['running', 'stepping', 'stopped'] { context.flags << 'debugger_session' }
		}
	}
	for dock in self.docks {
		if dock.open {
			if panel := dock.active_panel() {
				context.values['${dock.position}_dock'] = panel.key.clone()
			}
		}
	}
	return context
}

pub struct WorkspaceActionRequest implements IClone {
pub mut:
	kind         string
	sequence     []WorkspaceActionRequest
	save_intent  ?SaveIntent
	keys         string
	index        int
	direction    SplitDirection
	wrap_around  bool
	pixels       u32
	focus        bool = true
	clone_item   bool
	close_pinned bool
}

// MultiWorkspace uses this to add workspace action handling to its own element.
pub fn (self &Workspace) actions(div Element, mut window Window, mut cx WorkspaceContext) Element {
	mut result := self.add_workspace_actions_listeners(div, mut window, mut cx)
	mut names := ['ActionSequence', 'CloseInactiveTabsAndPanes', 'CloseAllItemsAndPanes',
		'CloseItemInAllPanes', 'SaveAll', 'SendKeystrokes', 'AddFolderToProject',
		'FollowNextCollaborator', 'ActivatePane', 'MoveItemToPane', 'MoveFocusedPanelToNextPosition',
		'ReopenLastPicker', 'ToggleEditPrediction', 'ToggleThemeMode', 'Unfollow', 'SaveAs',
		'ActivatePreviousPane', 'ActivateNextPane', 'ActivateLastPane', 'FocusNextPart',
		'FocusPreviousPart', 'ActivateNextWindow', 'ActivatePreviousWindow', 'ActivatePaneLeft',
		'ActivatePaneRight', 'ActivatePaneUp', 'ActivatePaneDown', 'MoveItemToPaneInDirection',
		'SwapPaneLeft', 'SwapPaneRight', 'SwapPaneUp', 'SwapPaneDown', 'SwapPaneAdjacent',
		'MovePaneLeft', 'MovePaneRight', 'MovePaneUp', 'MovePaneDown', 'ToggleLeftDock',
		'ToggleRightDock', 'ToggleBottomDock', 'CloseActiveDock', 'CloseAllDocks', 'ToggleAllDocks',
		'ClearAllNotifications', 'ClearNavigationHistory', 'SuppressNotification',
		'ToggleWorktreeSecurity', 'ClearTrustedWorktrees', 'ReopenClosedItem', 'ResetActiveDockSize',
		'ResetOpenDocksSize', 'ResetPaneSizes', 'IncreaseActiveDockSize', 'DecreaseActiveDockSize',
		'IncreaseOpenDocksSize', 'DecreaseOpenDocksSize', 'ToggleCenteredLayout', 'ToggleEditorZoom',
		'ActivateNextItem', 'ActivatePreviousItem', 'CloseActiveItem', 'ToggleReadOnlyFile',
		'FocusCenterPane', 'ClearBookmarks', 'Cancel']
	mut read_only := false
	if item := self.active_item() { read_only = !item.editable }
	if !read_only { names << ['Save', 'FormatAndSave', 'SaveWithoutFormat'] }
	result.properties['workspace_actions'] = names.join(',')
	result.properties['workspace_action_handler'] = 'Workspace.dispatch_workspace_action'
	return result
}

pub fn (mut self Workspace) dispatch_workspace_action(action WorkspaceActionRequest, mut window Window, mut cx WorkspaceContext) {
	match action.kind {
		'ActionSequence' {
			for next in action.sequence {
				cx.emit('window.dispatch_action', window.id, {
					'action': next.kind
				})
			}
		}
		'Save', 'FormatAndSave', 'SaveWithoutFormat', 'SaveAs' {
			if item := self.active_item() {
				if !item.editable && action.kind != 'SaveAs' { return }
			}
			intent := match action.kind {
				'FormatAndSave' { SaveIntent.format_and_save }
				'SaveWithoutFormat' { SaveIntent.save_without_format }
				'SaveAs' { SaveIntent.save_as }
				else { action.save_intent or { SaveIntent.save } }
			}
			task := self.save_active_item(intent, mut window, mut cx)
			cx.emit('task.prompt_error_on_failure', task, {
				'title':     'Failed to save'
				'window_id': window.id.str()
			})
		}
		'SaveAll' { self.save_all(SaveAll{ save_intent: action.save_intent }, mut window, mut cx) }
		'SendKeystrokes' { self.send_keystrokes_impl(action.keys.split(' '), mut window, mut cx) }
		'FollowNextCollaborator' { self.follow_next_collaborator(mut window, mut cx) }
		'Unfollow' { self.unfollow_in_pane(self.active_pane_id, mut window, mut cx) }
		'ReopenLastPicker' { self.reopen_last_picker(mut window, mut cx) }
		'ToggleEditPrediction' { self.toggle_edit_predictions_all_files(mut window, mut cx) }
		'ToggleThemeMode' { self.toggle_theme_mode(mut window, mut cx) }
		'FocusNextPart', 'FocusPreviousPart' {
			self.move_part_focus(action.kind == 'FocusNextPart', mut window, mut cx)
		}
		'ActivateNextWindow' { self.activate_next_window(mut cx) }
		'ActivatePreviousWindow' { self.activate_previous_window(mut cx) }
		'ActivatePreviousPane' { self.activate_previous_pane(mut window, mut cx) }
		'ActivateNextPane' { self.activate_next_pane(mut window, mut cx) }
		'ActivateLastPane' { self.activate_last_pane(mut window, mut cx) }
		'ActivatePaneLeft', 'ActivatePaneRight', 'ActivatePaneUp', 'ActivatePaneDown' {
			self.activate_pane_in_direction(action_direction(action.kind), mut window, mut cx)
		}
		'SwapPaneLeft', 'SwapPaneRight', 'SwapPaneUp', 'SwapPaneDown' {
			self.swap_pane_in_direction(action_direction(action.kind), mut cx)
		}
		'SwapPaneAdjacent' {
			for direction in [SplitDirection.down, .up, .right, .left] {
				if self.find_pane_in_direction(direction) != none {
					self.swap_pane_in_direction(direction, mut cx)
					opposite := match direction {
						.down { SplitDirection.up }
						.up { SplitDirection.down }
						.right { SplitDirection.left }
						.left { SplitDirection.right }
					}
					self.activate_pane_in_direction(opposite, mut window, mut cx)
					break
				}
			}
		}
		'MovePaneLeft', 'MovePaneRight', 'MovePaneUp', 'MovePaneDown' {
			self.move_pane_to_border(action_direction(action.kind), mut cx)
		}
		'ToggleLeftDock' { self.toggle_dock(.left, mut window, mut cx) }
		'ToggleRightDock' { self.toggle_dock(.right, mut window, mut cx) }
		'ToggleBottomDock' { self.toggle_dock(.bottom, mut window, mut cx) }
		'CloseActiveDock' {
			if !self.close_active_dock(mut window, mut cx) { cx.propagation_stopped = false }
		}
		'CloseAllDocks' { self.close_all_docks(mut window, mut cx) }
		'ToggleAllDocks' { self.toggle_all_docks(mut window, mut cx) }
		'ClearAllNotifications' {
			self.notifications.clear()
			cx.notify()
		}
		'ClearNavigationHistory' { self.clear_navigation_history(mut window, mut cx) }
		'SuppressNotification' {
			if self.notifications.len > 0 {
				notification := self.notifications.pop()
				self.suppressed_notifications[notification.id] = true
				cx.notify()
			}
		}
		'ToggleWorktreeSecurity' {
			self.show_worktree_trust_security_modal(true, mut window, mut cx)
		}
		'ClearTrustedWorktrees' { clear_trusted_worktrees(mut cx) }
		'ReopenClosedItem' { self.reopen_closed_item(mut window, mut cx) }
		'ResetActiveDockSize', 'ResetOpenDocksSize' {
			for mut dock in self.docks {
				if (action.kind == 'ResetActiveDockSize' && dock.contains_focus(window.focus_id)) || (action.kind == 'ResetOpenDocksSize' && dock.open && dock.active_panel_id != 0) {
					for mut panel in dock.panels { panel.size_state = PanelSizeState{} }
					dock.size = none
					cx.emit('dock.reset_panel_sizes', dock.id, {})
				}
			}
		}
		'ResetPaneSizes' { self.reset_pane_sizes(mut cx) }
		'IncreaseActiveDockSize', 'DecreaseActiveDockSize' {
			factor := if action.kind.starts_with('Decrease') { f32(-1) } else { f32(1) }
			adjust_active_dock_size_by_px(px_with_ui_font_fallback(action.pixels, cx) * factor, mut self, mut window, mut cx)
		}
		'IncreaseOpenDocksSize', 'DecreaseOpenDocksSize' {
			factor := if action.kind.starts_with('Decrease') { f32(-1) } else { f32(1) }
			adjust_open_docks_size_by_px(px_with_ui_font_fallback(action.pixels, cx) * factor, mut self, mut window, mut cx)
		}
		'ToggleCenteredLayout' { self.toggle_centered_layout(mut window, mut cx) }
		'ToggleEditorZoom' { self.toggle_editor_zoom(mut window, mut cx) }
		'ActivateNextItem', 'ActivatePreviousItem' {
			self.activate_item_from_dock(action.kind == 'ActivateNextItem', action.wrap_around, mut window, mut cx)
		}
		'CloseActiveItem' {
			if self.focused_panel_has_no_pane(window) {
				for pane in self.panes {
					if pane.id == self.active_pane_id {
						cx.emit('pane.close_active_item', pane.id, {})
					}
				}
			} else {
				cx.propagation_stopped = false
			}
		}
		'ToggleReadOnlyFile' {
			for mut pane in self.panes {
				if pane.id == self.active_pane_id {
					for mut item in pane.items {
						if item.id == pane.active_item_id {
							item.editable = !item.editable
							cx.emit('item.toggle_read_only', item.id, {})
						}
					}
				}
			}
		}
		'FocusCenterPane' { self.focus_center_pane(mut window, mut cx) }
		'ClearBookmarks' { self.clear_bookmarks(mut window, mut cx) }
		'Cancel' { self.cancel(mut window, mut cx) }
		'CloseInactiveTabsAndPanes' {
			self.close_inactive_items_and_panes(CloseInactiveTabsAndPanes{ save_intent: action.save_intent }, mut window, mut cx)
		}
		'CloseAllItemsAndPanes' {
			self.close_all_items_and_panes(CloseAllItemsAndPanes{ save_intent: action.save_intent }, mut window, mut cx)
		}
		'CloseItemInAllPanes' {
			self.close_item_in_all_panes(CloseItemInAllPanes{ save_intent: action.save_intent, close_pinned: action.close_pinned }, mut window, mut cx)
		}
		'AddFolderToProject' { self.add_folder_to_project(mut window, mut cx) }
		'ActivatePane' {
			self.activate_pane_at_index(ActivatePane{ index: action.index }, mut window, mut cx)
		}
		'MoveItemToPane' {
			self.move_item_to_pane_at_index(MoveItemToPane{ destination: action.index, focus: action.focus, clone: action.clone_item }, mut window, mut cx)
		}
		'MoveFocusedPanelToNextPosition' {
			self.move_focused_panel_to_next_position(mut window, mut cx)
		}
		'MoveItemToPaneInDirection' {
			self.move_item_to_pane_in_direction(MoveItemToPaneInDirection{ direction: action.direction, focus: action.focus, clone: action.clone_item }, mut window, mut cx)
		}
		else { cx.propagation_stopped = false }
	}
}

fn action_direction(action string) SplitDirection {
	if action.ends_with('Left') { return .left }
	if action.ends_with('Right') { return .right }
	if action.ends_with('Up') { return .up }
	return .down
}

pub fn clear_trusted_worktrees(mut cx WorkspaceContext) {
	if !cx.persistence.trusted_worktrees_available { return }
	if !cx.persistence.clear_trusted_started {
		cx.persistence.clear_trusted_started = true
		cx.persistence.clear_restricted_completed = false
		cx.persistence.clear_trusted_completed = false
		cx.persistence.trusted_paths.clear()
		cx.emit('trusted_worktrees.clear_trusted_paths', 0, {})
	}
	if !cx.persistence.clear_restricted_completed {
		cx.emit('database.clear_restricted_worktrees', 0, {})
		cx.persistence.pending_flows << PendingPersistenceFlow{ id: cx.allocate_id(), kind: 'clear_trusted', stage: 'clear_restricted' }
		return
	}
	if cx.persistence.clear_restricted_error != '' {
		cx.log_error(cx.persistence.clear_restricted_error)
	}
	if !cx.persistence.clear_trusted_completed {
		cx.emit('database.clear_trusted_worktrees', 0, {})
		cx.persistence.pending_flows << PendingPersistenceFlow{ id: cx.allocate_id(), kind: 'clear_trusted', stage: 'clear_trusted' }
		return
	}
	cx.persistence.clear_trusted_started = false
	if cx.persistence.clear_trusted_error == '' {
		reload(mut cx)
	} else {
		cx.log_error(cx.persistence.clear_trusted_error)
	}
}

fn (self &Workspace) focused_panel_has_no_pane(window Window) bool {
	for dock in self.docks {
		if dock.contains_focus(window.focus_id) {
			if panel := dock.active_panel() { return panel.pane_id == 0 }
		}
	}
	return false
}

fn (mut self Workspace) activate_item_from_dock(forward bool, wrap bool, mut window Window, mut cx WorkspaceContext) {
	if !self.focused_panel_has_no_pane(window) {
		cx.propagation_stopped = false
		return
	}
	mut recent_index := -1
	mut recent_timestamp := u64(0)
	for index, pane in self.panes {
		for entry in pane.activation_history {
			if entry.timestamp > recent_timestamp {
				recent_timestamp = entry.timestamp
				recent_index = index
			}
		}
	}
	if recent_index < 0 {
		cx.propagation_stopped = false
		return
	}
	mut pane := self.panes[recent_index].clone()
	if pane.items.len == 0 { return }
	current := pane.item_index(pane.active_item_id) or { 0 }
	mut next := current
	if forward {
		if current + 1 < pane.items.len {
			next++
		} else if wrap {
			next = 0
		} else {
			return
		}
	} else {
		if current > 0 {
			next--
		} else if wrap {
			next = pane.items.len - 1
		} else {
			return
		}
	}
	pane.active_item_id = pane.items[next].id
	self.panes[recent_index] = pane.clone()
	cx.emit('pane.activate_item', pane.id, {
		'index': next.str()
		'focus': 'false'
		'local': 'false'
	})
}
