// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

fn ui_panel_for_workspace(workspace string, cx &PanelContext) ?&AgentPanel {
	if !cx.ui_workspace_live(workspace) { return none }
	if panel_id := cx.threads.workspace_panel_ids[workspace] {
		if panel := cx.panels[panel_id] { return panel }
	}
	for _, panel in cx.panels { if panel.workspace == workspace { return panel } }
	return none
}

// Executable continuations for every listener and closure attached to the
// translated panel tree. Source-local operations call their translated bodies;
// only window/application services are emitted to the integrating host.
pub fn (mut panel AgentPanel) dispatch_ui_action(action &conversation.UiAction, mut window conversation.Window, mut cx PanelContext) {
	match action.kind {
		'new_thread' { panel.new_thread(mut window, mut cx) }
		'new_terminal_thread' {
			cx.ui_effect(PanelUiEffect{ kind: .stop_propagation })
			panel.new_terminal(none, .agent_panel, mut window, mut cx)
		}
		'rename_selected_thread' {
			if id := panel.active_terminal_id() {
				panel.edit_terminal_title(id, mut window, mut cx)
			}
		}
		'open_configuration' { panel.open_configuration(mut window, mut cx) }
		'open_active_thread_as_markdown' {
			panel.open_active_thread_as_markdown(mut window, mut cx)
		}
		'manage_skills' { panel.manage_skills(mut window, mut cx) }
		'refresh_skills' { panel.refresh_skills(mut cx) }
		'expand_message_editor' { panel.expand_message_editor(mut window, mut cx) }
		'toggle_options_menu' { panel.toggle_options_menu(mut window, mut cx) }
		'toggle_new_thread_menu' { panel.toggle_new_thread_menu(mut window, mut cx) }
		'increase_font_size' {
			panel.increase_font_size(action.boolean || (action.payload['persist'] or { '' }) == 'true', mut cx)
		}
		'decrease_font_size' {
			panel.decrease_font_size(action.boolean || (action.payload['persist'] or { '' }) == 'true', mut cx)
		}
		'reset_font_size' {
			panel.reset_font_size(action.boolean || (action.payload['persist'] or { '' }) == 'true', mut cx)
		}
		'toggle_zoom' { panel.toggle_zoom(mut window, mut cx) }
		'toggle_terminal_thread_search' { panel.toggle_terminal_thread_search(mut window, mut cx) }
		'reauthenticate_agent' {
			if mut current := panel.active_conversation_view() {
				current.reauthenticate(mut window, mut cx.conv)
			}
		}
		'logout_agent' {
			if mut current := panel.active_conversation_view() {
				current.logout(mut window, mut cx.conv)
			}
		}
		'copy_thread_to_clipboard' { panel.copy_thread_to_clipboard(mut window, mut cx) }
		'load_thread_from_clipboard' { panel.load_thread_from_clipboard(mut window, mut cx) }
		'show_thread_metadata' { panel.show_thread_metadata(mut window, mut cx) }
		'show_all_sidebar_thread_metadata' {
			panel.show_all_sidebar_thread_metadata(mut window, mut cx)
		}
		'hide_agent_panel_status_item' { panel.apply_hide_button_setting(mut cx) }
		'title_editor_confirm', 'title_editor_cancel' {
			if current := ui_weak_conversation(&panel, action.payload['conversation'] or { '' }) {
				window.focus(current.activation_focus_handle(&cx.conv), mut cx.conv)
			}
		}
		'terminal_title_confirm', 'terminal_title_cancel' {
			panel.stop_editing_terminal_title(action.payload['terminal'] or { '' }, true, mut window, mut cx)
		}
		'edit_terminal_title' {
			panel.edit_terminal_title(action.payload['terminal'] or { '' }, mut window, mut cx)
		}
		'regenerate_thread_title' {
			id := action.payload['conversation'] or { '' }
			if current := cx.ui.callback_conversations[id] {
				handle_regenerate_thread_title(current, action.payload['workspace'] or { panel.workspace.clone() }, mut cx)
			}
		}
		'open_captured_thread_as_markdown' {
			workspace := action.payload['workspace'] or { panel.workspace.clone() }
			if cx.ui_workspace_live(workspace.clone()) {
				if thread_view := cx.ui.callback_threads[action.payload['session_id'] or { '' }] {
					thread_view.open_thread_as_markdown(workspace, mut window, mut cx.conv)
				}
			}
		}
		'reload_captured_agent' {
			if mut current := cx.ui.callback_conversations[action.payload['conversation'] or { '' }] {
				current.retry_connection(mut window, mut cx.conv)
			}
		}
		'open_global_rules', 'open_project_rules' {
			workspace_id := action.payload['workspace'] or { panel.workspace.clone() }
			if workspace := cx.workspaces[workspace_id] {
				if workspace.available {
					if action.kind == 'open_global_rules' {
						open_global_rules(workspace, mut window, mut cx)
					} else {
						open_project_rules(workspace, mut window, mut cx)
					}
				} else {
					cx.log_error('Workspace was released while opening rules')
				}
			} else {
				cx.log_error('Workspace was released while opening rules')
			}
		}
		'dispatch_window_action' {
			cx.ui_effect(PanelUiEffect{ kind: .dispatch_action, window: window.id.clone(), value: action.payload['action'] or { '' }, payload: action.payload.clone() })
		}
		'empty_state_open_project' {
			cx.ui_effect(PanelUiEffect{ kind: .telemetry, value: 'Agent Panel Add Project Clicked' })
			cx.ui_effect(PanelUiEffect{ kind: .dispatch_action, window: window.id.clone(), value: 'workspace.Open' })
		}
		'empty_state_clone_repo' {
			cx.ui_effect(PanelUiEffect{ kind: .telemetry, value: 'Agent Panel Clone Repo Clicked' })
			cx.ui_effect(PanelUiEffect{ kind: .dispatch_action, window: window.id.clone(), value: 'git.Clone' })
		}
		'select_native_agent' {
			workspace := action.payload['workspace'] or { panel.workspace.clone() }
			if mut target := ui_panel_for_workspace(workspace, &cx) {
				target.selected_agent = Agent{ kind: .native }
				target.activate_new_thread(true, .agent_panel, mut window, mut cx)
			}
		}
		'new_terminal_for_workspace' {
			workspace_id := action.payload['workspace'] or { panel.workspace.clone() }
			if workspace := cx.workspaces[workspace_id] {
				if mut target := ui_panel_for_workspace(workspace_id, &cx) {
					target.new_terminal(*workspace, .agent_panel, mut window, mut cx)
				}
			}
		}
		'new_external_agent_thread' {
			workspace := action.payload['workspace'] or { panel.workspace.clone() }
			if mut target := ui_panel_for_workspace(workspace, &cx) {
				if !target.project.via_collab {
					target.new_external_agent_thread(Agent{ kind: .external, external_id: action.payload['agent'] or { '' } }, mut window, mut cx)
				}
			}
		}
		'dismiss_ai_onboarding' { panel.dismiss_ai_onboarding(mut cx) }
		'dismiss_trial_end_upsell' { panel.dismiss_trial_end_upsell(mut cx) }
		'drop_dragged_tab' {
			id := action.payload['drop'] or { action.value.clone() }
			if tab := cx.ui.dragged_tabs[id] {
				panel.handle_dragged_tab_drop(&tab, mut window, mut cx)
			}
		}
		'drop_dragged_selection' {
			id := action.payload['drop'] or { action.value.clone() }
			if entries := cx.ui.dragged_selections[id] {
				panel.handle_dragged_selection_drop(entries.clone(), mut window, mut cx)
			}
		}
		'drop_external_paths' {
			id := action.payload['drop'] or { action.value.clone() }
			if paths := cx.ui.external_path_drops[id] {
				panel.handle_external_paths_drop(paths.clone(), mut window, mut cx)
			}
		}
		else {
			if mut current := panel.active_conversation_view() {
				current.dispatch_ui_action(action.clone(), mut window, mut cx.conv)
			}
		}
	}
}

pub fn (mut cx PanelContext) ui_account_status_changed(connection_id string, status ?AccountStatusSnapshot, receiver_closed bool) {
	mut labels := cx.ui.account_labels[connection_id] or { return }
	if snapshot := status {
		cx.ui.account_status[connection_id.clone()] = snapshot.clone()
		labels.account_status_changed(snapshot.clone(), receiver_closed, mut cx)
	} else {
		cx.ui.account_status.delete(connection_id)
		labels.account_status_changed(none, receiver_closed, mut cx)
	}
	cx.ui.account_labels[connection_id.clone()] = labels
}

// Rust drops the panel's menus and their captured entity handles on release.
// The independent clipboard, file-drop and settings futures retain their own
// captures in PanelContext and are allowed to finish after the panel closes.
pub fn (mut panel AgentPanel) release_ui_resources(mut cx PanelContext) {
	for id, owner in cx.ui.callback_conversation_owners.clone() {
		if owner != panel.id { continue }
		cx.ui.callback_conversations.delete(id.clone())
		cx.ui.callback_conversation_owners.delete(id)
	}
	for id, owner in cx.ui.callback_thread_owners.clone() {
		if owner != panel.id { continue }
		cx.ui.callback_threads.delete(id.clone())
		cx.ui.callback_thread_owners.delete(id)
	}
	for id, owner in cx.ui.account_label_owners.clone() {
		if owner != panel.id { continue }
		if labels := cx.ui.account_labels[id] {
			cx.effect(conversation.HostEffect{ kind: 'cancel_agent_account_status_watch', task_id: labels.watch_id })
		}
		cx.ui.account_labels.delete(id.clone())
		cx.ui.account_label_owners.delete(id)
	}
	panel.ui_state.pending_initial_terminals.clear()
}
