// SPDX-License-Identifier: GPL-3.0-or-later
module cloudprovider

import sync.arc

pub enum UiKind {
	column
	label
	text
	button
	young_account_banner
	example
}

pub enum UiActionKind {
	none
	sign_in
	account
	start_trial
	upgrade
}

pub struct UiStyle implements Copy {
pub:
	gap_rem       f32
	padding_rem   f32
	full_width    bool
	small_text    bool
	medium_button bool
	tinted_accent bool
}

pub struct SignInCallback implements Owned {
	states []StateHandle
}

pub fn (callback &SignInCallback) invoke(mut runtime Runtime) {
	if callback.states.len == 0 { return }
	mut guard := callback.states[0].borrow()
	defer { guard.drop() }
	state := guard.state()
	runtime.detach_sign_in(state.sign_in(mut runtime))
}

pub struct UiAction implements Owned {
pub:
	kind      UiActionKind
	callbacks []arc.Arc[SignInCallback]
}

pub fn (action &UiAction) invoke(mut runtime Runtime) {
	match action.kind {
		.none {}
		.account { runtime.open_account_url() }
		.start_trial { runtime.open_start_trial_url() }
		.upgrade { runtime.open_upgrade_url() }
		.sign_in {
			for i in 0 .. action.callbacks.len { action.callbacks[i].get().invoke(mut runtime) }
		}
	}
}

pub struct UiNode implements Owned {
pub:
	kind           UiKind
	id             string
	text           string
	icon           string
	small_icon     bool
	muted_icon     bool
	debug_selector string
	style          UiStyle
	action         UiAction
	children       []UiNode
}

pub struct ZedAiConfiguration implements Owned {
pub:
	is_connected                  bool
	plan                          ?Plan
	is_zed_model_provider_enabled bool = true
	eligible_for_trial            bool
	account_too_young             bool
	compact                       bool
	sign_in_callback              arc.Arc[SignInCallback]
}

pub fn zed_ai_description(is_connected bool, plan ?Plan, is_enabled bool, eligible bool) string {
	if !is_connected {
		return "Sign in to have access to Zed's complete agentic experience with hosted models."
	}
	if some := plan {
		match some {
			.zed_pro { return "You have access to Zed's hosted models through your Pro subscription." }
			.zed_pro_trial {
				return 'Your Pro trial includes $5 of GPT Luna and unlimited edit predictions for 14 days from trial start.'
			}
			.zed_student { return 'Your Student subscription includes hosted AI access to GPT Luna.' }
			.zed_business {
				if is_enabled {
					return "You have access to Zed's hosted models through your organization."
				}
				return "Zed's hosted models are disabled by your organization's configuration."
			}
			.zed_vip { return "You have access to Zed's hosted models through your VIP subscription." }
			.zed_free {}
		}
	}
	if eligible {
		return 'Start a free trial with $5 of GPT Luna and unlimited edit predictions for 14 days from trial start.'
	}
	return "Subscribe for access to Zed's hosted models."
}

pub fn (config ZedAiConfiguration) render() UiNode {
	has_paid := if plan := config.plan {
		plan in [.zed_pro, .zed_student, .zed_business, .zed_vip]
	} else {
		false
	}
	description := zed_ai_description(config.is_connected, config.plan, config.is_zed_model_provider_enabled, config.eligible_for_trial)
	mut manage := UiNode{}
	style := UiStyle{ full_width: !config.compact, small_text: !config.compact, medium_button: config.compact, tinted_accent: true }
	if has_paid {
		manage = UiNode{ kind: .button, id: 'manage_settings', text: 'Manage Subscription', style: style, action: UiAction{ kind: .account } }
	} else if config.plan == none || config.eligible_for_trial {
		manage = UiNode{ kind: .button, id: 'start_trial', text: 'Start Free Trial', style: style, action: UiAction{ kind: .start_trial } }
	} else {
		manage = UiNode{ kind: .button, id: 'upgrade', text: 'Upgrade to Pro', style: style, action: UiAction{ kind: .upgrade } }
	}
	mut children := []UiNode{}
	if !config.is_connected {
		if !config.compact { children << UiNode{ kind: .label, text: description.clone() } }
		children << UiNode{ kind: .button, id: 'sign_in', text: 'Sign In to use Zed AI', icon: 'Github', small_icon: true, muted_icon: true, style: UiStyle{ full_width: !config.compact }, action: UiAction{ kind: .sign_in, callbacks: [config.sign_in_callback.clone()] } }
		return UiNode{ kind: .column, style: UiStyle{ gap_rem: 0.5 }, children: children }
	}
	if config.account_too_young {
		children << UiNode{ kind: .young_account_banner }
		children << UiNode{ kind: .button, id: 'upgrade', text: 'Upgrade to Pro', style: UiStyle{ tinted_accent: true, full_width: !config.compact }, action: UiAction{ kind: .upgrade } }
	} else {
		if !config.compact { children << UiNode{ kind: .text, text: description.clone() } }
		children << manage
	}
	return UiNode{ kind: .column, debug_selector: 'zed-ai-configuration', style: UiStyle{ gap_rem: 0.5, full_width: !config.compact || config.account_too_young, small_text: !config.compact && !config.account_too_young }, children: children }
}

pub struct ConfigurationView implements Owned {
pub:
	state            StateHandle
	compact          bool
	sign_in_callback arc.Arc[SignInCallback]
}

pub fn new_configuration_view(state StateHandle, compact bool) ConfigurationView {
	callback := arc.new(SignInCallback{ states: [state.clone()] })
	return ConfigurationView{ state: state, compact: compact, sign_in_callback: callback }
}

pub fn (view &ConfigurationView) render(mut runtime Runtime) ZedAiConfiguration {
	mut guard := view.state.borrow()
	defer { guard.drop() }
	state := guard.state()
	user := runtime.user_snapshot(&state.user_store)
	return ZedAiConfiguration{ is_connected: !state.is_signed_out(mut runtime), plan: user.plan, is_zed_model_provider_enabled: user.provider_enabled or { true }, eligible_for_trial: !user.trial_started, account_too_young: user.account_too_young, compact: view.compact, sign_in_callback: view.sign_in_callback.clone() }
}

pub struct InlineSettings implements Owned {
pub:
	title       ?string
	description string
	state       StateHandle
}

pub fn (settings &InlineSettings) create_view() ConfigurationView {
	return new_configuration_view(settings.state.clone(), true)
}

pub fn (p &CloudLanguageModelProvider) settings_view(mut runtime Runtime) ?InlineSettings {
	mut guard := p.state.borrow()
	defer { guard.drop() }
	state := guard.state()
	user := runtime.user_snapshot(&state.user_store)
	signed_out := state.is_signed_out(mut runtime)
	description := zed_ai_description(!signed_out, user.plan, user.provider_enabled or { true }, !user.trial_started)
	mut title := ?string(none)
	if !signed_out {
		if plan := user.plan {
			title = match plan {
				.zed_pro { ?string('Subscribed to Pro') }
				.zed_pro_trial { ?string('Subscribed to Pro Trial') }
				.zed_student { ?string('Subscribed to Student') }
				.zed_business { ?string('Subscribed to Business') }
				.zed_vip { ?string('Subscribed to VIP') }
				.zed_free { none }
			}
		}
	}
	return InlineSettings{ title: title, description: description, state: p.state.clone() }
}

pub fn configuration_name() string { return 'AI Configuration Content' }

pub fn configuration_sort_name() string { return 'AI Configuration Content' }

pub fn configuration_scope() string { return 'Onboarding' }

pub fn configuration_description() string {
	return "The configuration surface for Zed's hosted AI models, showing the user's connection status, current plan, trial eligibility, and entry points for enabling the Zed model provider."
}

fn configuration_example(title string, plan ?Plan, connected bool, enabled bool, eligible bool) UiNode {
	content := ZedAiConfiguration{ plan: plan, is_connected: connected, is_zed_model_provider_enabled: enabled, eligible_for_trial: eligible, sign_in_callback: arc.new(SignInCallback{}) }.render()
	return UiNode{ kind: .example, text: title, children: [content] }
}

pub fn configuration_preview() UiNode {
	return UiNode{
		kind:     .column
		style:    UiStyle{ padding_rem: 1, gap_rem: 1 }
		children: [
			configuration_example('Not connected', none, false, true, false),
			configuration_example('Accept Terms of Service', none, true, true, true),
			configuration_example('No Plan - Not eligible for trial', none, true, true, false),
			configuration_example('No Plan - Eligible for trial', none, true, true, true),
			configuration_example('Free Plan', Plan.zed_free, true, true, true),
			configuration_example('Zed Pro Trial Plan', Plan.zed_pro_trial, true, true, true),
			configuration_example('Zed Pro Plan', Plan.zed_pro, true, true, true),
			configuration_example('Business Plan - Zed models enabled', Plan.zed_business, true, true, false),
			configuration_example('Business Plan - Zed models disabled', Plan.zed_business, true, false, false),
		]
	}
}
