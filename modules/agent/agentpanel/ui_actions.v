// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:3674
pub fn (panel &AgentPanel) manage_skills(mut window conversation.Window, mut cx PanelContext) {
	cx.ui_effect(PanelUiEffect{
		kind:    .dispatch_action
		window:  window.id.clone()
		value:   'OpenSettingsAt'
		payload: {
			'path': 'agent.skills'
		}
	})
}

// agent_panel.rs:3689
pub fn (panel &AgentPanel) refresh_skills(mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	panel.ensure_native_agent_connection(mut cx)
	entry := cx.ui.native_connection_entry or { return }
	id := cx.allocate_task_id()
	cx.ui.skill_refresh_requests[id] = panel.project.id.clone()
	cx.ui_effect(PanelUiEffect{ kind: .wait_native_connection, task_id: id, value: entry.key.clone() })
}

pub fn (mut cx PanelContext) complete_refresh_skills_connection(task_id u64, connection ?&conversation.AgentConnection, failure ?string) ! {
	project_id := cx.ui.skill_refresh_requests[task_id] or { return error('Unknown skills refresh connection wait') }
	cx.ui.skill_refresh_requests.delete(task_id)
	if message := failure {
		cx.log_error(message)
		return
	}
	if ready := connection {
		if ready.native {
			cx.ui_effect(PanelUiEffect{
				kind:    .refresh_project_skills
				task_id: task_id
				value:   ready.id.clone()
				payload: {
					'project': project_id.clone()
				}
			})
		}
	}
}

// agent_panel.rs:3717
pub fn (mut panel AgentPanel) expand_message_editor(mut window conversation.Window, mut cx PanelContext) {
	current := panel.active_conversation_view() or { return }
	mut thread_view := current.root_thread_view() or { return }
	thread_view.expand_message_editor(mut cx.conv)
	window.focus(thread_view.activation_focus_handle(), mut cx.conv)
}

// agent_panel.rs:3732
pub fn (mut panel AgentPanel) toggle_options_menu(mut window conversation.Window, mut cx PanelContext) {
	window.focus(panel.focus_handle.clone(), mut cx.conv)
	panel.ui_state.options_menu_open = !panel.ui_state.options_menu_open
	cx.ui_effect(PanelUiEffect{
		kind:    .toggle_menu
		window:  window.id.clone()
		value:   'agent-options-menu'
		payload: {
			'open': panel.ui_state.options_menu_open.str()
		}
	})
}

// agent_panel.rs:3742
pub fn (mut panel AgentPanel) toggle_new_thread_menu(mut window conversation.Window, mut cx PanelContext) {
	if !panel.has_open_project(&cx) { return }
	panel.ui_state.new_thread_menu_open = !panel.ui_state.new_thread_menu_open
	cx.ui_effect(PanelUiEffect{
		kind:    .toggle_menu
		window:  window.id.clone()
		value:   'new_thread_menu'
		payload: {
			'open': panel.ui_state.new_thread_menu_open.str()
		}
	})
}

// agent_panel.rs:3755
pub fn (mut panel AgentPanel) increase_font_size(persist bool, mut cx PanelContext) {
	panel.handle_font_size_action(1.0, persist, mut cx)
}

// agent_panel.rs:3764
pub fn (mut panel AgentPanel) decrease_font_size(persist bool, mut cx PanelContext) {
	panel.handle_font_size_action(-1.0, persist, mut cx)
}

fn panel_clamp_font_size(value f64) f64 {
	return if value < 6.0 {
		6.0
	} else if value > 100.0 {
		100.0
	} else {
		value
	}
}

// agent_panel.rs:3773
pub fn (mut panel AgentPanel) handle_font_size_action(delta f64, persist bool, mut cx PanelContext) {
	if panel.visible_font_size() != .agent_font {
		cx.ui_effect(PanelUiEffect{ kind: .propagate_action })
		return
	}
	if persist {
		id := cx.allocate_task_id()
		cx.ui.font_settings_requests[id] = UiFontSettingsRequest{ kind: .adjust, delta: delta }
		cx.ui_effect(PanelUiEffect{
			kind:    .update_settings
			task_id: id
			value:   'agent_font_sizes'
			payload: {
				'operation': 'adjust'
				'delta':     delta.str()
			}
		})
	} else {
		cx.ui.theme.agent_ui_font_size = panel_clamp_font_size(cx.ui.theme.agent_ui_font_size + delta)
		cx.ui.theme.agent_buffer_font_size = panel_clamp_font_size(cx.ui.theme.agent_buffer_font_size + delta)
		cx.ui.theme.agent_ui_font_override = cx.ui.theme.agent_ui_font_size
		cx.ui.theme.agent_buffer_font_override = cx.ui.theme.agent_buffer_font_size
		cx.ui_effect(PanelUiEffect{
			kind:    .adjust_agent_fonts
			payload: {
				'delta':  delta.str()
				'ui':     cx.ui.theme.agent_ui_font_size.str()
				'buffer': cx.ui.theme.agent_buffer_font_size.str()
			}
		})
		cx.ui_effect(PanelUiEffect{ kind: .refresh_windows })
	}
}

// This callback reads the latest theme snapshot, matching update_settings_file's
// delayed closure instead of retaining a font size from the initiating action.
pub fn (mut cx PanelContext) complete_font_settings_update(task_id u64, failure ?string) ! {
	request := cx.ui.font_settings_requests[task_id] or { return error('Unknown font settings update') }
	cx.ui.font_settings_requests.delete(task_id)
	if message := failure {
		cx.log_error(message)
		return
	}
	if request.kind == .reset {
		cx.ui.persisted_agent_ui_font_size = none
		cx.ui.persisted_agent_buffer_font_size = none
		cx.ui_effect(PanelUiEffect{
			kind:    .update_settings
			value:   'apply_agent_font_sizes'
			payload: {
				'ui':     'null'
				'buffer': 'null'
			}
		})
	} else {
		ui_size := panel_clamp_font_size(cx.ui.theme.agent_ui_font_size + request.delta)
		buffer_size := panel_clamp_font_size(cx.ui.theme.agent_buffer_font_size + request.delta)
		cx.ui.persisted_agent_ui_font_size = ui_size
		cx.ui.persisted_agent_buffer_font_size = buffer_size
		cx.ui_effect(PanelUiEffect{
			kind:    .update_settings
			value:   'apply_agent_font_sizes'
			payload: {
				'ui':     ui_size.str()
				'buffer': buffer_size.str()
			}
		})
	}
}

// agent_panel.rs:3806
pub fn (mut panel AgentPanel) reset_font_size(persist bool, mut cx PanelContext) {
	if panel.visible_font_size() != .agent_font {
		cx.ui_effect(PanelUiEffect{ kind: .propagate_action })
		return
	}
	if persist {
		id := cx.allocate_task_id()
		cx.ui.font_settings_requests[id] = UiFontSettingsRequest{ kind: .reset }
		cx.ui_effect(PanelUiEffect{
			kind:    .update_settings
			task_id: id
			value:   'agent_font_sizes'
			payload: {
				'operation': 'reset'
			}
		})
	} else {
		panel.reset_agent_zoom(mut cx)
	}
}

// agent_panel.rs:3832
pub fn (mut panel AgentPanel) reset_agent_zoom(mut cx PanelContext) {
	cx.ui.theme.agent_ui_font_override = none
	cx.ui.theme.agent_buffer_font_override = none
	cx.ui.theme.agent_ui_font_size = cx.ui.theme.default_agent_ui_font_size
	cx.ui.theme.agent_buffer_font_size = cx.ui.theme.default_agent_buffer_font_size
	cx.ui_effect(PanelUiEffect{ kind: .reset_agent_fonts })
	cx.ui_effect(PanelUiEffect{ kind: .refresh_windows })
}

// agent_panel.rs:3837
pub fn (mut panel AgentPanel) toggle_zoom(mut window conversation.Window, mut cx PanelContext) {
	if panel.zoomed {
		cx.ui_effect(PanelUiEffect{ kind: .panel_zoom_out, workspace: panel.workspace.clone() })
	} else {
		if !window.contains_focused(panel.focus_handle) {
			window.focus(panel.activation_focus_handle(&cx), mut cx.conv)
		}
		cx.ui_effect(PanelUiEffect{ kind: .panel_zoom_in, workspace: panel.workspace.clone() })
	}
}

// agent_panel.rs:3848
pub fn (panel &AgentPanel) open_configuration(mut window conversation.Window, mut cx PanelContext) {
	cx.ui_effect(PanelUiEffect{
		kind:    .dispatch_action
		window:  window.id.clone()
		value:   'OpenSettingsPage'
		payload: {
			'page': 'AI'
		}
	})
}

// agent_panel.rs:5711
pub fn show_no_thread_summary_model_toast(workspace string, mut cx PanelContext) {
	toast := UiToast{ workspace: workspace.clone(), message: 'No model is configured for summarizing thread titles.', id: 'status_toast', autohide: false, icon: 'warning', dismiss_button: true }
	cx.ui.toasts << toast
	cx.ui_effect(PanelUiEffect{
		kind:      .show_toast
		workspace: workspace
		value:     'No model is configured for summarizing thread titles.'
		payload:   {
			'toggle':         'true'
			'icon':           'warning'
			'icon_color':     'warning'
			'icon_size':      'small'
			'dismiss_button': 'true'
		}
	})
}

// agent_panel.rs:5729
pub fn handle_regenerate_thread_title(view &conversation.ConversationView, workspace string, mut cx PanelContext) {
	result := regenerate_conversation_thread_title(view, mut cx)
	if result == .no_model && cx.ui_workspace_live(workspace) {
		show_no_thread_summary_model_toast(workspace, mut cx)
	}
}
