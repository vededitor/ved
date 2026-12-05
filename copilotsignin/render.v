// SPDX-License-Identifier: GPL-3.0-or-later
module copilotsignin

import sync.arc

pub enum ElementKind {
	div
	vflex
	hflex
	label
	headline
	button
	button_like
	icon
	vector
	configured_api_card
}

pub enum Color {
	normal
	muted
	warning
	accent
	theme_icon
}

pub enum ButtonStyle {
	normal
	outlined
	tinted_accent
}

pub enum Event {
	click
	cancel_action
	mouse_down
}

pub enum ActionKind {
	copy_code
	connect_code
	connect_chat
	dismiss
	focus
	open_url
	reinstall
	prediction_sign_in
	chat_sign_in
	global_reinstall
	prediction_sign_out
	chat_sign_out
}

pub struct Style {
pub:
	full_width         bool
	full_size          bool
	flex_1             bool
	gap                f32
	padding            f32
	padding_top        f32
	padding_x          f32
	padding_y          f32
	items_center       bool
	text_center        bool
	justify_center     bool
	justify_between    bool
	max_width_half     bool
	elevation          int
	color              Color
	medium             bool
	small              bool
	large              bool
	button_style       ButtonStyle
	disabled           bool
	loading            bool
	tab_index          ?int
	rotate_seconds     int
	vector_width_rems  f32
	vector_height_rems f32
}

pub struct Callback implements Owned {
pub:
	kind     ActionKind
	text     string
	models   []Entity
	commands []Command
	owners   []WeakEntity
}

pub struct Binding implements Owned {
pub:
	event  Event
	action arc.Arc[Callback] @[required]
}

pub struct Element implements Owned {
pub:
	kind         ElementKind
	id           string
	text         string
	button_label string
	icon         string
	icon_small   bool
	icon_muted   bool
	style        Style
	focus        []Entity
	handlers     []Binding
pub mut:
	children []Element
}

fn binding(kind ActionKind, owner &Entity, event Event) Binding {
	return Binding{ event: event, action: arc.new(Callback{ kind: kind, owners: [owner.downgrade()] }) }
}

fn label(text string, color Color) Element {
	return Element{ kind: .label, text: text, style: Style{ color: color } }
}

fn headline(text string) Element {
	return Element{ kind: .headline, text: text, style: Style{ large: true } }
}

fn dismiss_button(id string, text string, outlined bool, owner &Entity) Element {
	return Element{ kind: .button, id: id, text: text, style: Style{ full_width: true, medium: true, button_style: if outlined {
		.outlined
	} else {
		.normal
	} }, handlers: [binding(.dismiss, owner, .click)] }
}

pub fn render_code_device_code(data &PromptUserDeviceFlow, mut host Host) Element {
	return device_code(data.user_code.clone(), mut host)
}

pub fn render_chat_device_code(user_code string, mut host Host) Element {
	return device_code(user_code, mut host)
}

fn device_code(user_code string, mut host Host) Element {
	copied := if clipboard := host.read_clipboard() { clipboard == user_code } else { false }
	return Element{ kind: .button_like, id: 'copy-button', style: Style{ full_width: true, button_style: .tinted_accent, medium: true }, children: [Element{ kind: .hflex, style: Style{ full_width: true, padding: 1, justify_between: true }, children: [
		label(user_code.clone(), .normal),
		label(if copied { 'Copied!' } else { 'Copy' }, .normal),
	] }], handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .copy_code, text: user_code }) }] }
}

pub fn (view &CopilotCodeVerification) render_prompting_modal(data &PromptUserDeviceFlow, mut host Host) Element {
	connect_label := if view.connect_clicked {
		'Waiting for connection…'
	} else {
		'Connect to GitHub'
	}
	return Element{
		kind:     .vflex
		style:    Style{ flex_1: true, gap: 2.5, items_center: true, text_center: true }
		children: [
			headline('Use GitHub Copilot Edit Predictions in Zed'),
			label('Using Copilot edit predictions requires an active subscription on GitHub.', .muted),
			render_code_device_code(data, mut host),
			label('Paste this code into GitHub after clicking the button below.', .muted),
			Element{
				kind:     .vflex
				style:    Style{ full_width: true, gap: 1 }
				children: [
					Element{ kind: .button, id: 'connect-button', text: connect_label, style: Style{ full_width: true, button_style: .outlined, medium: true }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .connect_code, models: [view.copilot.clone()], commands: [data.command.clone()], owners: [view.identity.downgrade()] }) }] },
					dismiss_button('copilot-enable-cancel-button', 'Cancel', false, &view.identity),
				]
			},
		]
	}
}

pub fn (view &CopilotCodeVerification) render_enabled_modal() Element {
	return Element{ kind: .vflex, style: Style{ gap: 2, text_center: true, justify_center: true }, children: [
		headline('Copilot Edit Predictions Enabled!'),
		label("You're all set to use Copilot edit predictions.", .muted),
		dismiss_button('copilot-enabled-done-button', 'Done', true, &view.identity),
	] }
}

pub fn (view &CopilotCodeVerification) render_unauthorized_modal() Element {
	url := view.sign_up_url or { copilot_sign_up_url }
	return Element{
		kind:     .vflex
		style:    Style{ gap: 2, text_center: true, justify_center: true }
		children: [
			headline('You must have an active GitHub Copilot subscription.'),
			label('Enable Copilot edit predictions by connecting your existing license once you have subscribed or renewed your subscription.', .warning),
			Element{ kind: .button, id: 'copilot-subscribe-button', text: 'Subscribe on GitHub', style: Style{ full_width: true, button_style: .outlined, medium: true }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .open_url, text: url.clone() }) }] },
			dismiss_button('copilot-subscribe-cancel-button', 'Cancel', false, &view.identity),
		]
	}
}

pub fn (view &CopilotCodeVerification) render_error_modal() Element {
	return Element{
		kind:     .vflex
		style:    Style{ gap: 2, text_center: true, justify_center: true }
		children: [
			headline('An Error Happened'),
			label(error_label, .muted),
			Element{ kind: .button, id: 'copilot-subscribe-button', text: 'Reinstall Copilot Edit Predictions and Sign In', icon: 'Download', icon_small: true, icon_muted: true, style: Style{ full_width: true, button_style: .outlined, medium: true }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .reinstall, models: [view.copilot.clone()] }) }] },
		]
	}
}

pub fn (mut view CopilotCodeVerification) render(mut host Host) Element {
	mut prompt := Element{}
	match view.status.kind {
		.signing_in {
			if view.status.prompts.len == 0 {
				prompt = spinner()
			} else {
				prompt = view.render_prompting_modal(&view.status.prompts[0], mut host)
			}
		}
		.unauthorized {
			view.connect_clicked = false
			prompt = view.render_unauthorized_modal()
		}
		.authorized {
			view.connect_clicked = false
			prompt = view.render_enabled_modal()
		}
		.error { prompt = view.render_error_modal() }
		else {}
	}
	return verification_shell('copilot_code_verification', &view.identity, &view.focus, prompt)
}

pub fn (view &CopilotChatCodeVerification) render_prompting_modal(data &DeviceFlow, mut host Host) Element {
	connect_label := if view.connect_clicked {
		'Waiting for connection…'
	} else {
		'Connect to GitHub'
	}
	return Element{
		kind:     .vflex
		style:    Style{ flex_1: true, gap: 2.5, items_center: true, text_center: true }
		children: [
			headline('Use GitHub Copilot Chat in Zed'),
			label('Using Copilot Chat requires an active subscription on GitHub.', .muted),
			render_chat_device_code(data.user_code.clone(), mut host),
			label('Paste this code into GitHub after clicking the button below.', .muted),
			Element{
				kind:     .vflex
				style:    Style{ full_width: true, gap: 1 }
				children: [
					Element{ kind: .button, id: 'connect-button', text: connect_label, style: Style{ full_width: true, button_style: .outlined, medium: true }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .connect_chat, text: data.verification_uri.clone(), owners: [view.identity.downgrade()] }) }] },
					dismiss_button('copilot-chat-enable-cancel-button', 'Cancel', false, &view.identity),
				]
			},
		]
	}
}

pub fn (view &CopilotChatCodeVerification) render_enabled_modal() Element {
	return Element{ kind: .vflex, style: Style{ gap: 2, text_center: true, justify_center: true }, children: [
		headline('Copilot Chat Enabled!'),
		label("You're all set to use Copilot Chat.", .muted),
		dismiss_button('copilot-chat-enabled-done-button', 'Done', true, &view.identity),
	] }
}

pub fn (view &CopilotChatCodeVerification) render_error_modal(message string) Element {
	return Element{ kind: .vflex, style: Style{ gap: 2, text_center: true, justify_center: true }, children: [
		headline('An Error Happened'),
		label(message, .muted),
		dismiss_button('copilot-chat-error-cancel-button', 'Cancel', true, &view.identity),
	] }
}

pub fn (mut view CopilotChatCodeVerification) render(mut host Host) Element {
	mut prompt := Element{}
	match view.status.kind {
		.starting, .signed_out { prompt = spinner() }
		.signing_in { prompt = view.render_prompting_modal(&view.status.device_flow, mut host) }
		.authorized {
			view.connect_clicked = false
			prompt = view.render_enabled_modal()
		}
		.error {
			view.connect_clicked = false
			prompt = view.render_error_modal(view.status.message.clone())
		}
	}
	return verification_shell('copilot_chat_code_verification', &view.identity, &view.focus, prompt)
}

fn spinner() Element {
	return Element{ kind: .icon, icon: 'ArrowCircle', style: Style{ color: .muted, rotate_seconds: 2 } }
}

fn verification_shell(id string, owner &Entity, focus &Entity, prompt Element) Element {
	return Element{ kind: .vflex, id: id, focus: [focus.clone()], style: Style{ full_size: true, padding_x: 4, padding_y: 8, gap: 2, items_center: true, justify_center: true, elevation: 3 }, handlers: [
		binding(.dismiss, owner, .cancel_action),
		binding(.focus, owner, .mouse_down),
	], children: [
		Element{ kind: .vector, icon: 'ZedXCopilot', style: Style{ vector_width_rems: 8, vector_height_rems: 4, color: .theme_icon } },
		prompt,
	] }
}

pub fn (callback &Callback) fire_global(window WindowHandle, mut host Host) bool {
	match callback.kind {
		.copy_code {
			host.write_clipboard(callback.text.clone())
			host.refresh(window)
		}
		.open_url { host.open_url(callback.text.clone()) }
		.reinstall { reinstall_and_sign_in(callback.models[0].clone(), window, mut host) }
		.prediction_sign_in, .global_reinstall {
			mut state := host.global_app_state()
			defer { state.drop() }
			if model := host.try_get_or_init_copilot(&state) {
				if callback.kind == .prediction_sign_in {
					initiate_sign_in(model, window, mut host)
				} else {
					reinstall_and_sign_in(model, window, mut host)
				}
			}
		}
		.chat_sign_in {
			if mut chat := host.global_chat() {
				host.chat_sign_in(&chat)
				open_copilot_chat_code_verification_window(&chat, window, mut host)
				chat.drop()
			}
		}
		.prediction_sign_out {
			if model := host.try_global_copilot() { initiate_sign_out(model, window, mut host) }
		}
		.chat_sign_out {
			if mut chat := host.global_chat() {
				host.detach_task(host.chat_sign_out(&chat), true)
				chat.drop()
			}
		}
		else { return false }
	}
	return true
}

fn (callback &Callback) matches(owner &Entity) bool {
	if callback.owners.len == 0 { return false }
	mut actual := callback.owners[0].upgrade() or { return false }
	defer { actual.drop() }
	return actual.get().id == owner.id()
}

pub fn (callback &Callback) fire_code(mut view CopilotCodeVerification, mut host Host) {
	if callback.fire_global(view.window, mut host) { return }
	if !callback.matches(&view.identity) { return }
	match callback.kind {
		.dismiss { host.emit_dismiss(&view.identity) }
		.focus { host.focus(view.window, &view.focus) }
		.connect_code {
			model := &callback.models[0]
			timeout := host.request_timeout_ms()
			if server := host.language_server(model) {
				host.spawn_execute(ExecuteContinuation{ models: [model.clone()], servers: [server], command: callback.commands[0].clone(), timeout_ms: timeout })
			}
			view.connect_clicked = true
		}
		else {}
	}
}

pub fn (callback &Callback) fire_chat(mut view CopilotChatCodeVerification, mut host Host) {
	if callback.fire_global(view.window, mut host) { return }
	if !callback.matches(&view.identity) { return }
	match callback.kind {
		.dismiss { host.emit_dismiss(&view.identity) }
		.focus { host.focus(view.window, &view.focus) }
		.connect_chat {
			host.open_url(callback.text.clone())
			view.connect_clicked = true
		}
		else {}
	}
}

pub fn (view &ConfigurationView) render_loading_button(text string, edit_prediction bool) Element {
	return Element{ kind: .button, id: 'loading_button', text: text, style: Style{ medium: edit_prediction || view.is_compact, full_width: !edit_prediction && !view.is_compact, disabled: true, loading: true, button_style: .outlined } }
}

pub fn (view &ConfigurationView) render_sign_in_button(edit_prediction bool) Element {
	return Element{ kind: .button, id: 'sign_in', text: if edit_prediction {
		'Sign in to GitHub'
	} else {
		'Sign In'
	}, style: Style{ medium: edit_prediction || view.is_compact, full_width: !edit_prediction && !view.is_compact, button_style: .outlined, tab_index: if edit_prediction {
		?int(0)
	} else {
		none
	} }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: if edit_prediction {
		.prediction_sign_in
	} else {
		.chat_sign_in
	} }) }] }
}

pub fn (view &ConfigurationView) render_reinstall_button(edit_prediction bool) Element {
	return Element{ kind: .button, id: 'reinstall_and_sign_in', text: if edit_prediction {
		'Reinstall and Sign in'
	} else {
		'Reinstall Copilot and Sign in'
	}, icon: 'Download', icon_small: true, icon_muted: true, style: Style{ medium: edit_prediction || view.is_compact, full_width: !edit_prediction && !view.is_compact, button_style: .outlined }, handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: .global_reinstall }) }] }
}

fn prediction_container(description string, action Element) Element {
	return Element{ kind: .hflex, style: Style{ padding_top: 2.5, full_width: true, justify_between: true }, children: [
		Element{ kind: .vflex, style: Style{ full_width: true, max_width_half: true }, children: [
			label('Authenticate To Use', .normal),
			Element{ kind: .label, text: description, style: Style{ color: .muted, small: true } },
		] },
		action,
	] }
}

pub fn (view &ConfigurationView) render_for_edit_prediction() Element {
	start_label := 'To use Copilot for edit predictions, you need to be logged in to GitHub. Note that your GitHub account must have an active Copilot subscription.'
	no_status_label := 'Copilot Edit Predictions requires an active GitHub Copilot subscription. Please ensure Copilot Edit Predictions is configured and try again, or use a different edit predictions provider.'
	if message := view.loading_message() {
		return prediction_container(start_label, view.render_loading_button(message, true))
	}
	if view.is_error() {
		return prediction_container(error_label, view.render_reinstall_button(true))
	}
	if view.has_no_status() {
		return prediction_container(no_status_label, view.render_sign_in_button(true))
	}
	return prediction_container(start_label, view.render_sign_in_button(true))
}

pub fn (view &ConfigurationView) render_for_chat() Element {
	start_label := "To use Zed's agent with GitHub Copilot Chat, you need to be logged in to GitHub. Note that your GitHub account must have an active Copilot Chat subscription."
	no_status_label := 'Copilot Chat requires an active GitHub Copilot subscription. Please ensure Copilot Chat is configured and try again, or use a different LLM provider.'
	mut text := start_label
	mut button := Element{}
	if message := view.loading_message() {
		button = view.render_loading_button(message, false)
	} else if view.is_error() {
		text = 'Copilot Chat had an issue signing in. Please try again.'
		button = view.render_sign_in_button(false)
	} else if view.has_no_status() {
		text = no_status_label
		button = view.render_sign_in_button(false)
	} else {
		button = view.render_sign_in_button(false)
	}
	mut children := []Element{}
	if !view.is_compact { children << label(text.clone(), .normal) }
	children << button
	return Element{ kind: .vflex, style: Style{ gap: 2 }, children: children }
}

pub fn (view &ConfigurationView) render(mut host Host) Element {
	if view.is_authenticated.call(view.is_authenticated.environment.borrowed_resource(), mut host) {
		return Element{ kind: .configured_api_card, id: 'copilot-authorized', text: 'Authorized', button_label: 'Sign Out', handlers: [Binding{ event: .click, action: arc.new(Callback{ kind: if view.edit_prediction {
			.prediction_sign_out
		} else {
			.chat_sign_out
		} }) }] }
	}
	return if view.edit_prediction {
		view.render_for_edit_prediction()
	} else {
		view.render_for_chat()
	}
}
