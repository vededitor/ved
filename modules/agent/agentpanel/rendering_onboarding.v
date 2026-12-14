// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

import modules.agent.conversation

pub const onboarding_upsell_dismissed_key = 'dismissed-trial-upsell'
pub const trial_end_upsell_dismissed_key = 'dismissed-trial-end-upsell'

// agent_panel.rs:6374
pub fn (panel &AgentPanel) should_render_trial_end_upsell(cx &PanelContext) bool {
	if cx.ui.trial_end_dismissed { return false }
	if panel.base_view.kind != .agent_thread { return false }
	if provider := cx.ui.default_model_provider {
		if provider != cx.ui.zed_cloud_provider_id { return false }
	}
	plan := cx.ui.plan or { return false }
	return plan == .zed_free && cx.ui.trial_started_at != none
}

// agent_panel.rs:6400
pub fn (mut panel AgentPanel) dismiss_ai_onboarding(mut cx PanelContext) {
	panel.new_user_onboarding_upsell_dismissed = true
	cx.root.onboarding_upsell_dismissed = true
	cx.ui.onboarding_persisted_dismissed = true
	cx.ui_effect(PanelUiEffect{
		kind:    .set_dismissed
		value:   onboarding_upsell_dismissed_key
		payload: {
			'dismissed': 'true'
		}
	})
	cx.notify()
}

// agent_panel.rs:6407
pub fn (mut panel AgentPanel) should_render_new_user_onboarding(mut cx PanelContext) bool {
	if panel.new_user_onboarding_upsell_dismissed { return false }
	if plan := cx.ui.plan {
		if plan == .zed_pro {
			if start := cx.ui.subscription_period_start {
				// checked_add_days(1) must not wrap at the timestamp limit.
				if start <= i64(9223372036854775807) - 86400 && start + 86400 < cx.ui.now {
					if !panel.new_user_onboarding_upsell_dismissed {
						panel.dismiss_ai_onboarding(mut cx)
					}
					return false
				}
			}
		}
	}
	mut configured_non_zed := false
	for provider in cx.ui.visible_providers {
		if provider.authenticated && provider.id != cx.ui.zed_cloud_provider_id {
			configured_non_zed = true
			break
		}
	}
	if panel.base_view.kind != .agent_thread { return false }
	if panel.base_view.conversation.as_native_thread(&cx.conv) != none {
		return cx.ui.thread_history_empty || !configured_non_zed
	}
	return false
}

// agent_panel.rs:6453
pub fn (mut panel AgentPanel) render_new_user_onboarding(mut window conversation.Window, mut cx PanelContext) ?conversation.UiElement {
	if !panel.should_render_new_user_onboarding(mut cx) { return none }
	view_id := if panel.root_state.onboarding_id != '' {
		panel.root_state.onboarding_id.clone()
	} else {
		cx.ui.onboarding_view_id.clone()
	}
	return conversation.UiElement{
		kind:     'div'
		style:    {
			'background': cx.ui.theme.editor_background.clone()
		}
		children: [conversation.UiElement{ kind: 'onboarding_upsell', id: view_id }]
	}
}

// agent_panel.rs:6469
pub fn (panel &AgentPanel) render_trial_end_upsell(mut window conversation.Window, mut cx PanelContext) ?conversation.UiElement {
	if !panel.should_render_trial_end_upsell(&cx) { return none }
	return conversation.UiElement{
		kind:     'v_flex'
		style:    {
			'position':                  'absolute'
			'inset':                     '0'
			'size':                      'full'
			'background':                cx.ui.theme.panel_background.clone()
			'opacity':                   '0.85'
			'block_mouse_except_scroll': 'true'
		}
		children: [conversation.UiElement{ kind: 'end_trial_upsell', actions: [ui_action('dismiss_trial_end_upsell', {})] }]
	}
}

pub fn (mut panel AgentPanel) dismiss_trial_end_upsell(mut cx PanelContext) {
	cx.ui.trial_end_dismissed = true
	cx.ui_effect(PanelUiEffect{
		kind:    .set_dismissed
		value:   trial_end_upsell_dismissed_key
		payload: {
			'dismissed': 'true'
		}
	})
	cx.notify()
}
