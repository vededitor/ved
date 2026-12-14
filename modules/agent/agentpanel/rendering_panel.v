// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

pub struct PanelKeyContext implements IClone {
pub mut:
	platform_os string
	identifiers []string
}

// agent_panel.rs:6713
pub fn (panel &AgentPanel) key_context(cx &PanelContext) PanelKeyContext {
	return PanelKeyContext{ platform_os: cx.ui.platform_os.clone(), identifiers: ['AgentPanel'] }
}

// agent_panel.rs:6721
pub fn (mut panel AgentPanel) render(mut window conversation.Window, mut cx PanelContext) conversation.UiElement {
	// WARNING: Changes to this element hierarchy can have
	// non-obvious implications to the layout of children.
	//
	// If you need to change it, please confirm:
	// - The message editor expands (cmd-option-esc) correctly
	// - When expanded, the buttons at the bottom of the panel are displayed correctly
	// - Font size works as expected and can be changed with cmd-+/cmd-
	// - Scrolling in all views works as expected
	// - Files can be dropped into the panel
	key_context := panel.key_context(&cx)
	mut content := conversation.UiElement{ kind: 'v_flex', style: {
		'key_context':          key_context.identifiers.join(' ')
		'key_context_platform': key_context.platform_os.clone()
		'position':             'relative'
		'size':                 'full'
		'justify':              'between'
		'track_focus':          panel.focus_handle.clone()
		'background':           cx.ui.theme.panel_background.clone()
	}, actions: [ui_action('new_thread', {}), ui_action('new_terminal_thread', {}),
		ui_action('rename_selected_thread', {}), ui_action('open_configuration', {}),
		ui_action('open_active_thread_as_markdown', {}), ui_action('manage_skills', {}),
		ui_action('toggle_options_menu', {}), ui_action('increase_font_size', {}),
		ui_action('decrease_font_size', {}), ui_action('reset_font_size', {}),
		ui_action('toggle_zoom', {}), ui_action('toggle_terminal_thread_search', {}),
		ui_action('reauthenticate_agent', {}), ui_action('logout_agent', {})], children: [panel.render_toolbar(mut window, mut cx)] }
	if onboarding := panel.render_new_user_onboarding(mut window, mut cx) {
		content.children << onboarding
	}
	surface := panel.visible_surface()
	match surface.kind {
		.uninitialized {
			if !panel.has_open_project(&cx) {
				content.children << panel.render_no_project_state(&cx)
			}
		}
		.agent_thread {
			mut current := surface.conversation
			content.children << current.render(mut window, mut cx.conv)
			content.children << panel.render_drag_target(&cx)
		}
		.terminal {
			mut terminal_content := conversation.UiElement{ kind: 'v_flex', style: {
				'size': 'full'
			} }
			if terminal_id := panel.active_terminal_id() {
				if terminal := panel.terminals[terminal_id] {
					if search := terminal.search_bar {
						if search.visible {
							terminal_content.children << conversation.UiElement{ kind: 'v_flex', style: {
								'group':          'toolbar'
								'position':       'relative'
								'padding_y_rems': cx.ui.theme.base06_rems.str()
								'padding_x_rems': cx.ui.theme.base08_rems.str()
								'border_bottom':  '1'
								'border_color':   cx.ui.theme.border_variant.clone()
								'background':     cx.ui.theme.toolbar_background.clone()
							}, children: [conversation.UiElement{ kind: 'terminal_search_bar', id: search.id.clone(), style: {
								'focus_handle': search.focus_handle.clone()
							}, text: search.query.clone() }] }
						}
					}
				}
			}
			if view := surface.terminal {
				terminal_content.children << conversation.UiElement{ kind: 'terminal_view', id: view.id.clone(), style: {
					'focus_handle': view.focus_handle.clone()
				} }
			}
			content.children << terminal_content
			content.children << panel.render_drag_target(&cx)
		}
	}
	if upsell := panel.render_trial_end_upsell(mut window, mut cx) { content.children << upsell }
	if panel.visible_font_size() == .agent_font {
		return conversation.UiElement{ kind: 'with_rem_size', style: {
			'rem_size':    cx.ui.theme.agent_ui_font_size.str()
			'size':        'full'
			'font_family': cx.ui.theme.agent_ui_font_family.clone()
		}, children: [content.clone()] }
	}
	return content.clone()
}
