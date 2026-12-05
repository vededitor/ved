// SPDX-License-Identifier: GPL-3.0-or-later
module opencodeprovider

import sync.arc

pub struct SettingsView implements Owned {
pub:
	description string = 'To use OpenCode models in Zed, you need an API key.'
	state CellHandle[State]
}

pub fn (provider &Provider) settings_view() ?SettingsView { return SettingsView{ state: provider.state.clone() } }
pub fn (view &SettingsView) create(mut host Host) CellHandle[ConfigurationView] { return new_configuration_view(view.state.clone(), mut host) }

pub struct ConfigurationView implements Drop {
pub:
	id u64
pub mut:
	api_key_editor arc.Arc[Resource]
	state CellHandle[State]
	load_credentials_task []arc.Arc[Resource]
}

@[markused]
fn (mut view ConfigurationView) drop() {
	view.api_key_editor.drop()
	view.state.drop()
	release_resources(mut view.load_credentials_task)
	unsafe { view.load_credentials_task.free() }
}

pub fn new_configuration_view(state CellHandle[State], mut host Host) CellHandle[ConfigurationView] {
	placeholder := 'sk-00000000000000000000000000000000'
	input_label := 'API key'
	input := host.new_input_field(&placeholder, &input_label)
	view := cell(ConfigurationView{ id: host.new_entity_id(), api_key_editor: input, state: state })
	mut guard := view.read()
	mut value := unsafe { guard.get() }
	host.observe_state(value.state.downgrade(), view.downgrade())
	work := ViewWork{ target: view.downgrade(), states: [value.state.clone()], kind: .load }
	value.load_credentials_task << host.spawn_in_window(Work(work))
	guard.drop()
	return view
}

pub fn state_changed(view &CellHandle[ConfigurationView], mut host Host) {
	mut guard := view.read()
	id := guard.get().id
	guard.drop()
	host.notify(id)
}

fn rust_trim(value &string) string {
	return value.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

pub fn save_api_key(view &CellHandle[ConfigurationView], mut host Host) {
	mut guard := view.read()
	value := guard.get()
	input := host.input_text(&value.api_key_editor)
	key := rust_trim(&input)
	if key.len == 0 { guard.drop(); return }
	host.set_input_text(&value.api_key_editor, '')
	work := ViewWork{ target: view.downgrade(), states: [value.state.clone()], kind: .set, key: some_text(key) }
	guard.drop()
	host.detach_native(host.spawn_in_window(Work(work)))
}

pub fn reset_api_key(view &CellHandle[ConfigurationView], mut host Host) {
	mut guard := view.read()
	value := guard.get()
	host.set_input_text(&value.api_key_editor, '')
	work := ViewWork{ target: view.downgrade(), states: [value.state.clone()], kind: .set }
	guard.drop()
	host.detach_native(host.spawn_in_window(Work(work)))
}

pub struct SettingsPatch implements Copy {
pub:
	subscription Subscription
	enabled bool
	create_language_models bool = true
	create_opencode bool = true
}

pub fn set_subscription_enabled(_ &CellHandle[ConfigurationView], subscription Subscription, is_enabled bool, mut host Host) {
	host.update_subscription_setting(host.global_fs(), SettingsPatch{ subscription: subscription, enabled: is_enabled })
}

pub fn should_render_editor(view &ConfigurationView, mut host Host) bool {
	mut guard := view.state.read()
	defer { guard.drop() }
	return !guard.get().is_authenticated(mut host)
}

pub enum ViewWorkKind { load set }
pub struct ViewWork implements Drop {
mut:
	target WeakCell[ConfigurationView]
	states []CellHandle[State]
	tasks []Task
	kind ViewWorkKind
	key Text
	started bool
	done bool
	released bool
}

fn state_at(states &'a []CellHandle[State]) &'a CellHandle[State] { return unsafe { &states[0] } }

pub fn (mut work ViewWork) poll(mut host Host) bool {
	if work.done { return true }
	if !work.started {
		work.tasks << if work.kind == .load { state_authenticate(state_at(&work.states), mut host) } else { set_api_key(state_at(&work.states), work.key.clone(), mut host) }
		work.started = true
	}
	outcome := work.tasks[0].poll(mut host)
	if outcome.state == .pending { return false }
	drop_owned(work.tasks.pop())
	if work.kind == .load {
		if mut view := work.target.upgrade() {
			mut guard := view.read()
			mut value := unsafe { guard.get() }
			release_resources(mut value.load_credentials_task)
			id := value.id
			guard.drop()
			view.drop()
			host.notify(id)
		} else { host.log_error(host.entity_dropped_error().full()) }
	} else if outcome.state == .failed { host.log_error(outcome.error_value.full()) }
	work.done = true
	return true
}

@[markused]
pub fn (mut work ViewWork) drop() {
	if work.released { return }
	work.released = true
	work.target.drop()
	for work.states.len > 0 { mut state := work.states.pop(); state.drop() }
	for work.tasks.len > 0 { drop_owned(work.tasks.pop()) }
	drop_owned(work.key)
	unsafe { work.states.free(); work.tasks.free() }
}

pub enum UiKind { v_flex label headline list bullet button_link input configured_card divider switch banner }
pub enum UiColor { default_ muted }
pub enum UiSize { default_ small }
pub enum Severity { none warning error }
pub enum Action { none save_key reset_key toggle_zen toggle_go }

pub struct UiNode implements Owned {
pub:
	kind UiKind
	id string
	text string
	url string
	tooltip string
	disabled bool
	selected bool
	full_width bool
	size_full bool
	label_at_start bool
	dashed bool
	color UiColor
	size UiSize
	gap f32
	margin_top f32
	severity Severity
	click Action
	confirm Action
	inputs []arc.Arc[Resource]
	children []UiNode
}

fn label(text string, muted bool) UiNode { return UiNode{ kind: .label, text: text, color: if muted { .muted } else { .default_ } } }

pub fn render(view &ConfigurationView, mut host Host) UiNode {
	mut state_guard := view.state.read()
	key_state := host.key_snapshot(&state_guard.get().api_key_state)
	mut errors := []UiNode{}
	for subscription in state_guard.get().discovered_models {
		if subscription.errors.len > 0 {
			errors << UiNode{ kind: .banner, severity: .error, children: [label('Failed to load OpenCode ${subscription.subscription.display_name()} models: ${subscription.errors[0].str()}', false)] }
		}
	}
	state_guard.drop()
	configured := settings(mut host)
	url := api_url(&configured)
	configured_label := if key_state.from_env { 'API key set in ${api_key_env_var_name} environment variable' } else if url == opencode_api_url { 'API key configured' } else { 'API key configured for ${url}' }
	editing := should_render_editor(view, mut host)
	control := if editing { UiNode{ kind: .input, inputs: [view.api_key_editor.clone()] } } else {
		UiNode{ kind: .configured_card, id: 'opencode-reset-key', text: configured_label, disabled: key_state.from_env, tooltip: if key_state.from_env { 'To reset your API key, unset the ${api_key_env_var_name} environment variable.' } else { '' }, click: .reset_key }
	}
	mut bullets := [UiNode{ kind: .bullet, children: [label('Sign in and get your key at', true), UiNode{ kind: .button_link, text: 'OpenCode Console', url: 'https://opencode.ai/auth' }] }]
	if editing { bullets << UiNode{ kind: .bullet, text: 'Paste your API key below and hit enter to start using OpenCode', color: .muted } }
	api_key_section := UiNode{ kind: .v_flex, confirm: .save_key, children: [label('To use OpenCode models in Zed, you need an API key:', true), UiNode{ kind: .list, children: bullets }, control, UiNode{ kind: .label, text: 'You can also set the ${api_key_env_var_name} environment variable and restart Zed.', size: .small, color: .muted, margin_top: 1.5 }] }
	if view.load_credentials_task.len > 0 { return label('Loading Credentials…', false) }
	toggles := UiNode{ kind: .v_flex, gap: 2, children: [label('Subscriptions', false), UiNode{ kind: .switch, id: 'opencode-show-zen-models', selected: configured.show_zen_models, full_width: true, text: 'Show Zen models', label_at_start: true, click: .toggle_zen }, UiNode{ kind: .divider, dashed: true }, UiNode{ kind: .switch, id: 'opencode-show-go-models', selected: configured.show_go_models, full_width: true, text: 'Show Go models', label_at_start: true, click: .toggle_go }] }
	mut children := [UiNode{ kind: .headline, text: 'OpenCode', size: .small }, api_key_section, UiNode{ kind: .divider }, toggles]
	if !configured.show_zen_models && !configured.show_go_models { children << UiNode{ kind: .banner, severity: .warning, children: [label('No subscriptions enabled. Enable at least one subscription to use OpenCode.', false)] } }
	for error_node in errors { children << error_node }
	return UiNode{ kind: .v_flex, size_full: true, gap: 2.5, children: children }
}

pub fn dispatch_action(view &CellHandle[ConfigurationView], action Action, selected bool, mut host Host) {
	match action {
		.save_key { save_api_key(view, mut host) }
		.reset_key { reset_api_key(view, mut host) }
		.toggle_zen { set_subscription_enabled(view, .zen, selected, mut host) }
		.toggle_go { set_subscription_enabled(view, .go, selected, mut host) }
		.none {}
	}
}
