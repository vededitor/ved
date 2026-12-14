// SPDX-License-Identifier: GPL-3.0-or-later
module lmstudioprovider

import sync.arc

pub struct InputField implements Owned {
pub:
	placeholder string
	label       string
pub mut:
	text string
}

pub struct ConfigurationView implements Owned {
	state          SharedCell[State]
	api_key_editor SharedCell[InputField]
	api_url_editor SharedCell[InputField]
mut:
	self_weak []WeakCell[ConfigurationView]
}

pub fn new_configuration_view(state SharedCell[State]) SharedCell[ConfigurationView] {
	mut read := read_recover(&state)
	url := api_url(&read.get().settings_value)
	services := read.get().services.clone()
	read.drop()
	key_editor := shared_cell(InputField{ placeholder: 'sk-...', label: 'API key' })
	url_editor := shared_cell(InputField{ placeholder: lmstudio_api_url, label: 'API URL', text: url })
	view := shared_cell(ConfigurationView{ state: state, api_key_editor: key_editor, api_url_editor: url_editor })
	mut write := write_recover(&view)
	mut data := unsafe { write.get() }
	data.self_weak << view.downgrade()
	write.drop()
	mut owner := read_recover(&view)
	state_weak := owner.get().state.downgrade()
	owner.drop()
	services.get().api.observe_state(state_weak, view.downgrade())
	return view
}

fn (view &ConfigurationView) services() arc.Arc[ServiceBox] {
	mut guard := read_recover(&view.state)
	defer { guard.drop() }
	return guard.get().services.clone()
}

fn input_text(input &SharedCell[InputField]) string {
	mut guard := read_recover(input)
	defer { guard.drop() }
	return guard.get().text.clone()
}

fn set_input_text(input &SharedCell[InputField], value string) {
	mut guard := write_recover(input)
	defer { guard.drop() }
	mut data := unsafe { guard.get() }
	data.text = value
}

pub fn (view &ConfigurationView) set_key_text(value string) {
	set_input_text(&view.api_key_editor, value)
}

pub fn (view &ConfigurationView) set_url_text(value string) {
	set_input_text(&view.api_url_editor, value)
}

fn rust_trim(value &string) string {
	return value.trim('\t\n\v\f\r \u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}

pub fn (view &ConfigurationView) retry_connection() {
	mut read := read_recover(&view.state)
	has_url := has_custom_url(&read.get().settings_value)
	has_key := read.get().api_key_state[0].snapshot().key != none
	read.drop()
	if !has_url { view.save_api_url() }
	if !has_key { view.save_api_key() }
	state_restart_fetch_models(&view.state)
}

pub fn (view &ConfigurationView) save_api_key() {
	text := input_text(&view.api_key_editor)
	key := rust_trim(&text)
	if key.len == 0 { return }
	set_input_text(&view.api_key_editor, '')
	service := view.services()
	service.get().api.detach_key_change(KeyChangeTask{ state: view.state.clone(), key: key })
}

pub fn (view &ConfigurationView) reset_api_key() {
	set_input_text(&view.api_key_editor, '')
	service := view.services()
	service.get().api.detach_key_change(KeyChangeTask{ state: view.state.clone() })
	service.get().api.notify()
}

pub fn (view &ConfigurationView) save_api_url() {
	text := input_text(&view.api_url_editor)
	url := rust_trim(&text)
	mut read := read_recover(&view.state)
	current := api_url(&read.get().settings_value)
	read.drop()
	if url.len > 0 && url != current {
		task := state_set_api_key(&view.state, none)
		service := view.services()
		service.get().api.detach_key(task)
		service.get().api.update_settings_file(SettingsPatch{ api_url: url, create_missing: true })
	}
}

pub fn (view &ConfigurationView) reset_api_url() {
	set_input_text(&view.api_url_editor, '')
	task := state_set_api_key(&view.state, none)
	service := view.services()
	service.get().api.detach_key(task)
	service.get().api.update_settings_file(SettingsPatch{ api_url: lmstudio_api_url, create_missing: false })
	service.get().api.notify()
}

pub enum UiKind {
	v_flex
	h_flex
	input_field
	label
	headline
	list
	bullet
	divider
	button
	button_like
	icon
	icon_button
	configured_api_card
}

pub enum UiColor {
	default_
	muted
	success
}

pub enum UiSize {
	default_
	xsmall
	small
	medium
}

pub enum ButtonStyle {
	default_
	outlined_ghost
	outlined
}

pub struct UiStyle implements Copy {
pub:
	gap             f32
	margin_bottom   f32
	margin_left     f32
	padding_top     f32
	width_full      bool
	justify_between bool
	color           UiColor
	size            UiSize
	button_style    ButtonStyle
	inline_code     bool
}

pub enum ActionKind {
	save_key
	reset_key
	save_url
	reset_url
	retry
	refresh
	open_site
	open_download
	open_catalog
}

pub enum UiEvent {
	click
	confirm
}

pub enum UiSlot {
	content
	start_icon
	end_icon
}

pub struct Callback implements Owned {
	services arc.Arc[ServiceBox]
	view     []WeakCell[ConfigurationView]
pub:
	action ActionKind
}

pub fn (callback &Callback) invoke() {
	url := match callback.action {
		.open_site { lmstudio_site }
		.open_download { lmstudio_download_url }
		.open_catalog { lmstudio_catalog_url }
		else { '' }
	}
	if url.len > 0 {
		callback.services.get().api.open_url(&url)
		return
	}
	if callback.view.len == 0 { return }
	view_owner := callback.view[0].upgrade() or { return }
	mut guard := read_recover(&view_owner)
	view := guard.get()
	match callback.action {
		.save_key { view.save_api_key() }
		.reset_key { view.reset_api_key() }
		.save_url {
			view.save_api_url()
			callback.services.get().api.notify()
		}
		.reset_url { view.reset_api_url() }
		.retry { view.retry_connection() }
		.refresh {
			mut write := write_recover(&view.state)
			mut state := unsafe { write.get() }
			state.available_models.clear()
			write.drop()
			view.retry_connection()
		}
		else {}
	}
	guard.drop()
	drop_owned(view_owner)
}

pub struct UiBinding implements Owned {
pub:
	event    UiEvent
	callback Callback
}

pub struct UiNode implements Owned {
pub:
	kind     UiKind
	slot     UiSlot
	id       string
	text     string
	icon     string
	style    UiStyle
	disabled bool
	tooltip  ?string
	input    []SharedCell[InputField]
	bindings []UiBinding
	children []UiNode
}

fn (view &ConfigurationView) binding(action ActionKind, event UiEvent) UiBinding {
	return UiBinding{ event: event, callback: Callback{ services: view.services(), view: [view.self_weak[0].clone()], action: action } }
}

pub fn (view &ConfigurationView) render_api_url_editor() UiNode {
	mut read := read_recover(&view.state)
	url := api_url(&read.get().settings_value)
	read.drop()
	if url != lmstudio_api_url {
		return UiNode{ kind: .configured_api_card, id: 'reset-api-url', text: url, bindings: [view.binding(.reset_url, .click)] }
	}
	return UiNode{ kind: .v_flex, bindings: [view.binding(.save_url, .confirm)], children: [UiNode{ kind: .input_field, input: [view.api_url_editor.clone()] }] }
}

pub fn (view &ConfigurationView) render_api_key_editor() UiNode {
	mut read := read_recover(&view.state)
	snapshot := read.get().api_key_state[0].snapshot()
	env := snapshot.from_env
	has_key := snapshot.key != none
	read.drop()
	label := if env {
		'API key set in ${api_key_env_var_name} environment variable.'
	} else {
		'API key configured'
	}
	control := if !has_key {
		UiNode{ kind: .input_field, input: [view.api_key_editor.clone()] }
	} else {
		UiNode{
			kind:     .configured_api_card
			id:       'lmstudio-reset-key'
			text:     label
			disabled: env
			tooltip:  if env {
				?string('To reset your API key, unset the ${api_key_env_var_name} environment variable.')
			} else {
				none
			}
			bindings: [view.binding(.reset_key, .click)]
		}
	}
	hint := UiNode{ kind: .label, text: 'You can also set the ${api_key_env_var_name} environment variable and restart Zed.', style: UiStyle{ size: .small, color: .muted } }
	return UiNode{
		kind:     .v_flex
		style:    UiStyle{ gap: 1.5, margin_bottom: 2 }
		bindings: [view.binding(.save_key, .confirm)]
		children: [
			control,
			hint,
		]
	}
}

fn external_button(view &ConfigurationView, id string, label string, action ActionKind) UiNode {
	return UiNode{ kind: .button, id: id, text: label, style: UiStyle{ button_style: .outlined_ghost, size: .medium }, bindings: [view.binding(action, .click)], children: [UiNode{ kind: .icon, slot: .end_icon, icon: 'ArrowUpRight', style: UiStyle{ size: .small, color: .muted } }] }
}

pub fn (view &ConfigurationView) render() UiNode {
	mut read := read_recover(&view.state)
	authenticated := read.get().is_authenticated()
	read.drop()
	header := UiNode{
		kind:     .v_flex
		style:    UiStyle{ gap: 1 }
		children: [
			UiNode{ kind: .headline, text: 'LM Studio', style: UiStyle{ size: .small } },
			UiNode{ kind: .label, text: 'Run local LLMs like Llama, Phi, and Qwen.', style: UiStyle{ color: .muted } },
			UiNode{
				kind:     .list
				children: [
					UiNode{ kind: .bullet, text: 'LM Studio needs to be running with at least one model downloaded.', style: UiStyle{ color: .muted } },
					UiNode{
						kind:     .bullet
						children: [
							UiNode{ kind: .label, text: 'To get your first model, try running', style: UiStyle{ color: .muted } },
							UiNode{ kind: .label, text: 'lms get qwen2.5-coder-7b', style: UiStyle{ color: .muted, inline_code: true, margin_left: 1 } },
						]
					},
				]
			},
			UiNode{ kind: .label, text: 'Alternatively, you can connect to an LM Studio server by specifying its URL and API key (may not be required):', style: UiStyle{ color: .muted } },
		]
	}
	site := if authenticated {
		external_button(view, 'lmstudio-site', 'LM Studio', .open_site)
	} else {
		external_button(view, 'download_lmstudio_button', 'Download LM Studio', .open_download)
	}
	catalog := external_button(view, 'view-models', 'Model Catalog', .open_catalog)
	links := UiNode{
		kind:     .h_flex
		style:    UiStyle{ width_full: true, gap: 1 }
		children: [
			site,
			catalog,
		]
	}
	connection := if authenticated {
		UiNode{
			kind:     .button_like
			id:       'connected'
			style:    UiStyle{ size: .medium }
			children: [
				UiNode{
					kind:     .h_flex
					style:    UiStyle{ gap: 1 }
					children: [
						UiNode{ kind: .icon, icon: 'Check', style: UiStyle{ color: .success } },
						UiNode{ kind: .label, text: 'Connected' },
					]
				},
				UiNode{ kind: .icon_button, id: 'refresh-models', icon: 'RotateCcw', tooltip: 'Refresh Models', style: UiStyle{ size: .small }, bindings: [view.binding(.refresh, .click)] },
			]
		}
	} else {
		UiNode{ kind: .button, id: 'retry_lmstudio_models', text: 'Connect', style: UiStyle{ button_style: .outlined, size: .medium }, bindings: [view.binding(.retry, .click)], children: [UiNode{ kind: .icon, slot: .start_icon, icon: 'PlayFilled', style: UiStyle{ size: .xsmall } }] }
	}
	footer := UiNode{
		kind:     .h_flex
		style:    UiStyle{ padding_top: 2, width_full: true, justify_between: true, gap: 1 }
		children: [
			links,
			connection,
		]
	}
	return UiNode{
		kind:     .v_flex
		style:    UiStyle{ gap: 2 }
		children: [header, view.render_api_url_editor(), view.render_api_key_editor(),
			UiNode{ kind: .divider }, footer]
	}
}
