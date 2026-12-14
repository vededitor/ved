// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

// agent_panel.rs:5133
pub fn (panel &AgentPanel) focus_handle(cx &PanelContext) string {
	return panel.focus_handle.clone()
}

// agent_panel.rs:5138
pub fn agent_panel_dock_position(cx &PanelContext) string { return cx.settings.dock.clone() }

// agent_panel.rs:5154
pub fn AgentPanel.persistent_name() string { return 'AgentPanel' }

// agent_panel.rs:5158
pub fn (panel &AgentPanel) panel_key() string { return agent_panel_key }

// agent_panel.rs:5162
pub fn (panel &AgentPanel) activation_focus_handle(cx &PanelContext) string {
	match panel.base_view.kind {
		.uninitialized { return panel.focus_handle.clone() }
		.agent_thread { return panel.base_view.conversation.activation_focus_handle(&cx.conv) }
		.terminal {
			if terminal := panel.terminals[panel.base_view.terminal_id] {
				return terminal.view.focus_handle.clone()
			}
			return panel.focus_handle.clone()
		}
	}
}

// agent_panel.rs:5172
pub fn (panel &AgentPanel) position(cx &PanelContext) string {
	return agent_panel_dock_position(cx)
}

// agent_panel.rs:5176
pub fn (panel &AgentPanel) position_is_valid(position string) bool { return position != 'bottom' }

// agent_panel.rs:5180
pub fn (mut panel AgentPanel) set_position(position string, mut cx PanelContext) {
	side := if position == 'left' { 'left' } else { 'right' }
	cx.ui_effect(PanelUiEffect{ kind: .telemetry, value: 'Agent Panel Side Changed', payload: {
		'side': side
	} })
	cx.ui_effect(PanelUiEffect{ kind: .update_settings, value: 'agent.dock', payload: {
		'dock': position
	} })
}

// agent_panel.rs:5194
pub fn (panel &AgentPanel) default_size(cx &PanelContext) f64 {
	return if panel.position(cx) == 'bottom' {
		cx.settings.default_height
	} else {
		cx.settings.default_width
	}
}

// agent_panel.rs:5202
pub fn (panel &AgentPanel) min_size(cx &PanelContext) ?f64 {
	if panel.position(cx) == 'bottom' { return none }
	return min_panel_width
}

// agent_panel.rs:5209
pub fn (panel &AgentPanel) supports_flexible_size() bool { return true }

// agent_panel.rs:5213
pub fn (panel &AgentPanel) has_flexible_size(cx &PanelContext) bool { return cx.settings.flexible }

// agent_panel.rs:5217
pub fn (mut panel AgentPanel) set_flexible_size(flexible bool, mut cx PanelContext) {
	cx.ui_effect(PanelUiEffect{ kind: .update_settings, value: 'agent.flexible', payload: {
		'flexible': flexible.str()
	} })
}

// agent_panel.rs:5226
pub fn (mut panel AgentPanel) set_active(active bool, mut window conversation.Window, mut cx PanelContext) {
	panel.is_active = active
	if active { panel.ensure_thread_initialized(mut window, mut cx) }
}

// agent_panel.rs:5233
pub fn AgentPanel.remote_id() ?string { return 'assistant_panel' }

// agent_panel.rs:5237
pub fn (panel &AgentPanel) icon(cx &PanelContext) ?string {
	if panel.enabled(cx) && cx.settings.button { return 'zed_assistant' }
	return none
}

// agent_panel.rs:5241
pub fn (panel &AgentPanel) icon_tooltip() ?string { return 'Agent Panel' }

// agent_panel.rs:5245
pub fn (panel &AgentPanel) toggle_action() conversation.UiAction {
	return ui_action('toggle_focus', {})
}

// agent_panel.rs:5249
pub fn (panel &AgentPanel) activation_priority() u32 { return 0 }

// agent_panel.rs:5253
pub fn (panel &AgentPanel) enabled(cx &PanelContext) bool { return cx.settings.enabled }

// agent_panel.rs:5257
pub fn (panel &AgentPanel) hide_button_setting() ?conversation.UiAction {
	return ui_action('hide_agent_panel_status_item', {})
}

// The returned HideStatusItem callback mutates the settings file's agent section.
pub fn (panel &AgentPanel) apply_hide_button_setting(mut cx PanelContext) {
	cx.ui_effect(PanelUiEffect{ kind: .update_settings, value: 'agent.button', payload: {
		'button': 'false'
	} })
}

// agent_panel.rs:5263
pub fn (panel &AgentPanel) is_zoomed() bool { return panel.zoomed }

// agent_panel.rs:5267
pub fn (mut panel AgentPanel) set_zoomed(zoomed bool, mut cx PanelContext) {
	panel.zoomed = zoomed
	cx.notify()
}
