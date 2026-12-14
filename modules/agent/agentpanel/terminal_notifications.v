// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// Rust AgentPanel::mark_terminal_notification, agent_panel.rs:2769.
pub fn (mut panel AgentPanel) mark_terminal_notification(terminal_id string, mut window conversation.Window, mut cx PanelContext) {
	if panel.active_terminal_visible(terminal_id.clone(), window, cx) { return }
	mut terminal := panel.terminals[terminal_id] or { return }
	newly_notified := !terminal.has_notification
	terminal.has_notification = true
	if newly_notified {
		cx.emit(AgentPanelEvent{ kind: .entry_changed })
		cx.notify()
		if cx.conv.ui.settings.audio_enabled {
			panel.play_terminal_notification_sound(panel.terminal_status_visible(terminal_id.clone(), window, cx), mut cx)
		}
		panel.show_terminal_notification(terminal_id.clone(), mut window, mut cx)
	}
}

// Rust AgentPanel::show_terminal_notification, agent_panel.rs:2801.
pub fn (mut panel AgentPanel) show_terminal_notification(terminal_id string, mut window conversation.Window, mut cx PanelContext) {
	terminal := panel.terminals[terminal_id] or { return }
	if terminal.notification_windows.len > 0 { return }
	title := terminal.title(cx)
	if panel.terminal_status_visible(terminal_id.clone(), window, cx) { return }
	match cx.conv.ui.settings.notify_when_agent_waiting {
		.primary_screen {
			cx.effect(conversation.HostEffect{
				kind:    'request_window_attention'
				payload: {
					'window': window.id.clone()
				}
			})
			if primary := cx.conv.ui.primary_display {
				panel.pop_up_terminal_notification(terminal_id.clone(), title.clone(), primary.id.clone(), mut window, mut cx)
			}
		}
		.all_screens {
			cx.effect(conversation.HostEffect{
				kind:    'request_window_attention'
				payload: {
					'window': window.id.clone()
				}
			})
			displays := cx.conv.ui.displays.clone()
			for display in displays {
				panel.pop_up_terminal_notification(terminal_id.clone(), title.clone(), display.id.clone(), mut window, mut cx)
			}
		}
		.never {}
	}
}

// Rust AgentPanel::pop_up_terminal_notification, agent_panel.rs:2835. Opening
// the external notification window is resumed by complete_terminal_popup.
pub fn (mut panel AgentPanel) pop_up_terminal_notification(terminal_id string, title string, display_id string, mut window conversation.Window, mut cx PanelContext) u64 {
	mut project_name := ?string(none)
	if workspace := cx.workspaces[panel.workspace] {
		if workspace.available && workspace.project.visible_worktrees.len > 0 {
			project_name = workspace.project.visible_worktrees[0].root_name.clone()
		}
	}
	task_id := cx.allocate_task_id()
	request := TerminalPopupRequest{
		task_id:                 task_id
		terminal_id:             terminal_id.clone()
		display_id:              display_id.clone()
		title:                   title.clone()
		project_name:            project_name
		source_window_id:        window.id.clone()
		observe_multi_workspace: window.multi_workspace != none
	}
	cx.terminal_host.pending_popups[task_id] = request.clone()
	cx.terminal_host.popup_requests << request
	return task_id
}

pub fn (mut panel AgentPanel) complete_terminal_popup(task_id u64, completion TerminalPopupCompletion, mut cx PanelContext) {
	request := cx.terminal_host.pending_popups[task_id] or { return }
	cx.terminal_host.pending_popups.delete(task_id)
	if completion.error_message != none || !completion.entity_available { return }
	mut subscriptions := []u64{}
	for kind in ['notification_event', 'window_activation', 'agent_panel_event'] {
		subscription := cx.allocate_task_id()
		subscriptions << subscription
		cx.effect(conversation.HostEffect{
			kind:    'subscribe_terminal_notification'
			payload: {
				'kind':         kind
				'subscription': subscription.str()
				'notification': completion.window_id.clone()
				'window':       request.source_window_id.clone()
				'terminal_id':  request.terminal_id.clone()
			}
		})
	}
	if request.observe_multi_workspace {
		subscription := cx.allocate_task_id()
		subscriptions << subscription
		cx.effect(conversation.HostEffect{
			kind:    'subscribe_terminal_notification'
			payload: {
				'kind':         'multi_workspace'
				'subscription': subscription.str()
				'notification': completion.window_id.clone()
				'window':       request.source_window_id.clone()
				'terminal_id':  request.terminal_id.clone()
			}
		})
	}
	mut terminal := panel.terminals[request.terminal_id] or {
		cx.effect(conversation.HostEffect{
			kind:    'remove_window'
			payload: {
				'window':       completion.window_id.clone()
				'ignore_error': 'true'
			}
		})
		for subscription in subscriptions {
			cx.effect(conversation.HostEffect{
				kind:    'unsubscribe'
				payload: {
					'subscription': subscription.str()
				}
			})
		}
		return
	}
	cx.terminal_host.popups[completion.window_id.clone()] = TerminalPopup{
		id:                      completion.window_id.clone()
		terminal_id:             request.terminal_id.clone()
		display_id:              request.display_id.clone()
		observe_multi_workspace: request.observe_multi_workspace
	}
	terminal.notification_windows << completion.window_id.clone()
	terminal.notification_subscriptions << subscriptions
}

// Accepted and Dismissed subscription branches from pop_up_terminal_notification.
pub fn (mut panel AgentPanel) handle_terminal_notification_event(terminal_id string, event TerminalNotificationEvent, mut window conversation.Window, mut cx PanelContext) {
	match event {
		.accepted {
			if window.multi_workspace == none {
				cx.log_error('root view should be a MultiWorkspace')
				return
			}
			cx.effect(conversation.HostEffect{
				kind:    'activate_application'
				payload: {
					'ignoring_other_apps': 'true'
				}
			})
			task_id := cx.allocate_task_id()
			cx.terminal_host.deferred_activations[task_id] = DeferredTerminalActivation{
				task_id:     task_id
				terminal_id: terminal_id.clone()
				workspace:   panel.workspace.clone()
				window_id:   window.id.clone()
			}
			cx.effect(conversation.HostEffect{
				kind:    'defer_terminal_notification_activation'
				payload: {
					'task_id': task_id.str()
				}
			})
			panel.dismiss_terminal_notifications(terminal_id.clone(), mut cx)
		}
		.dismissed { panel.dismiss_terminal_notifications(terminal_id.clone(), mut cx) }
	}
}

// The accepted popup's deferred MultiWorkspace update. External window update
// failures are logged; a released workspace ends the update after activation.
pub fn (mut panel AgentPanel) complete_terminal_notification_activation(task_id u64, error_message ?string, mut window conversation.Window, mut cx PanelContext) {
	complete_terminal_notification_activation(task_id, error_message, mut window, mut cx)
}

pub fn complete_terminal_notification_activation(task_id u64, error_message ?string, mut window conversation.Window, mut cx PanelContext) {
	request := cx.terminal_host.deferred_activations[task_id] or { return }
	cx.terminal_host.deferred_activations.delete(task_id)
	if failure := error_message {
		cx.log_error(failure)
		return
	}
	window.active = true
	cx.effect(conversation.HostEffect{
		kind:    'activate_window'
		payload: {
			'window': request.window_id.clone()
		}
	})
	mut workspace := cx.workspaces[request.workspace] or { return }
	if !workspace.available { return }
	if mut multi := window.multi_workspace {
		multi.workspace_id = request.workspace.clone()
		window.multi_workspace = multi
	}
	cx.effect(conversation.HostEffect{
		kind:    'activate_workspace'
		payload: {
			'workspace': request.workspace.clone()
			'window':    request.window_id.clone()
		}
	})
	workspace.panel_visible = true
	cx.effect(conversation.HostEffect{
		kind:    'reveal_agent_panel'
		payload: {
			'workspace': request.workspace.clone()
		}
	})
	if mut panel := workspace_panel(request.workspace.clone(), cx) {
		panel.activate_terminal(request.terminal_id.clone(), true, mut window, mut cx)
	}
	cx.effect(conversation.HostEffect{
		kind:    'focus_agent_panel'
		payload: {
			'workspace': request.workspace.clone()
		}
	})
}

// Window activation, MultiWorkspace observation, and the two relevant panel
// events share the source's weak-popup visibility callback.
pub fn (mut panel AgentPanel) handle_terminal_notification_visibility_event(event TerminalVisibilityEvent, mut window conversation.Window, mut cx PanelContext) {
	if event == .other { return }
	popups := cx.terminal_host.popups.values().clone()
	for popup in popups {
		if event == .multi_workspace && !popup.observe_multi_workspace { continue }
		panel.dismiss_terminal_pop_up_if_visible(popup.terminal_id.clone(), popup.id.clone(), mut window, mut cx)
	}
}

pub fn (mut panel AgentPanel) dismiss_terminal_notifications(terminal_id string, mut cx PanelContext) {
	mut terminal := panel.terminals[terminal_id] or { return }
	windows := terminal.notification_windows.clone()
	terminal.notification_windows.clear()
	for subscription in terminal.notification_subscriptions {
		cx.effect(conversation.HostEffect{
			kind:    'unsubscribe'
			payload: {
				'subscription': subscription.str()
			}
		})
	}
	terminal.notification_subscriptions.clear()
	for popup_window in windows {
		cx.terminal_host.popups.delete(popup_window.clone())
		cx.effect(conversation.HostEffect{
			kind:    'remove_window'
			payload: {
				'window':       popup_window.clone()
				'ignore_error': 'true'
			}
		})
	}
}

pub fn (mut panel AgentPanel) dismiss_all_terminal_notifications(mut cx PanelContext) {
	for terminal_id in panel.terminals.keys() {
		panel.dismiss_terminal_notifications(terminal_id, mut cx)
	}
}

pub fn (mut panel AgentPanel) dismiss_all_notifications(mut cx PanelContext) bool {
	mut dismissed := false
	for view in panel.conversation_views() {
		mut current := view
		view_dismissed := current.dismiss_notifications(mut cx.conv)
		dismissed = dismissed || view_dismissed
	}
	mut had_terminal_notifications := false
	for _, terminal in panel.terminals {
		if terminal.notification_windows.len > 0 {
			had_terminal_notifications = true
			break
		}
	}
	if had_terminal_notifications {
		panel.dismiss_all_terminal_notifications(mut cx)
		dismissed = true
	}
	return dismissed
}

pub fn (panel &AgentPanel) active_terminal_visible(terminal_id string, window &conversation.Window, cx &PanelContext) bool {
	if !window.active || !panel.terminal_surface_visible(terminal_id) { return false }
	workspace := cx.workspaces[panel.workspace] or { return false }
	if !workspace.available { return false }
	if multi := window.multi_workspace {
		if multi.workspace_id != workspace.id { return false }
	}
	return is_visible(workspace.id, cx)
}

pub fn (panel &AgentPanel) terminal_surface_visible(terminal_id string) bool {
	active_id := panel.active_terminal_id() or { return false }
	return active_id == terminal_id && panel.visible_surface().kind == .terminal
}

pub fn (panel &AgentPanel) terminal_status_visible(terminal_id string, window &conversation.Window, cx &PanelContext) bool {
	if !window.active { return false }
	if multi := window.multi_workspace {
		if multi.sidebar_open && multi.threads_list_view_active { return true }
		workspace := cx.workspaces[panel.workspace] or { return false }
		return workspace.available && multi.workspace_id == workspace.id
			&& panel.terminal_surface_visible(terminal_id) && is_visible(workspace.id, cx)
	}
	workspace := cx.workspaces[panel.workspace] or { return false }
	return workspace.available && panel.terminal_surface_visible(terminal_id) && is_visible(workspace.id, cx)
}

pub fn (mut panel AgentPanel) dismiss_terminal_pop_up_if_visible(terminal_id string, popup_id string, mut window conversation.Window, mut cx PanelContext) {
	if !panel.terminal_status_visible(terminal_id.clone(), window, cx) { return }
	if panel.active_terminal_visible(terminal_id.clone(), window, cx) {
		if mut terminal := panel.terminals[terminal_id] {
			if terminal.has_notification {
				terminal.has_notification = false
				cx.emit(AgentPanelEvent{ kind: .entry_changed })
				cx.notify()
			}
		}
	}
	if popup := cx.terminal_host.popups[popup_id] {
		if popup.available {
			cx.effect(conversation.HostEffect{
				kind:    'dismiss_agent_notification'
				payload: {
					'notification': popup_id.clone()
					'terminal_id':  terminal_id.clone()
				}
			})
		}
	}
}

pub fn (panel &AgentPanel) play_terminal_notification_sound(visible bool, mut cx PanelContext) {
	should_play := match cx.conv.ui.settings.play_sound_when_agent_done {
		.always { true }
		.when_hidden { !visible }
		.never { false }
	}
	if should_play {
		cx.effect(conversation.HostEffect{
			kind:    'play_sound'
			payload: {
				'sound': 'agent_done'
			}
		})
	}
}
