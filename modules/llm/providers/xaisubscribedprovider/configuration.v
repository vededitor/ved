// SPDX-License-Identifier: GPL-3.0-or-later
module xaisubscribedprovider

import modules.llm.providers.xaisubscribed as xai

pub struct ConfigurationView implements Owned, Drop {
mut:
	state xai.StateHandle
pub:
	/// When `true`, the description is rendered elsewhere (the settings row's
	/// left column), so it's omitted here to avoid duplication.
	compact bool
}

pub fn configuration_view(state xai.StateHandle, compact bool) ConfigurationView {
	return ConfigurationView{state: state, compact: compact}
}

@[markused]
fn (mut view ConfigurationView) drop() { view.state.drop() }

pub enum ButtonAction {
	sign_in
	sign_out
}

// Owning callback capture: rendering borrows the view and clones its Entity.
// The source listener remains alive when its parent view is dropped.
pub struct ConfigurationButton implements Owned, Drop {
pub:
	id string
	label string
	action ButtonAction
	full_width bool
	style string
	size string
	loading bool
	disabled bool
mut:
	state xai.StateHandle
}

pub fn (button &ConfigurationButton) click(mut host xai.Host, mut services ProviderServices) {
	if button.disabled { return }
	match button.action {
		.sign_in { button.state.sign_in(mut host) }
		.sign_out { services.detach_and_log_error(button.state.sign_out(mut host)) }
	}
}

@[markused]
fn (mut button ConfigurationButton) drop() {
	button.state.drop()
	unsafe {
		button.id.free()
		button.label.free()
		button.style.free()
		button.size.free()
	}
}

pub struct AuthErrorElement implements Owned {
pub:
	text string
	row_direction string = 'horizontal'
	gap int = 1
	justify string = 'center'
	icon string = 'XCircle'
	icon_color string = 'Error'
	icon_size string = 'Small'
	text_color string = 'Muted'
}

// A typed render tree consumed by the native GPUI attachment. No authentication
// branch or event callback is deferred to the renderer.
pub struct ConfigurationElement implements Owned {
pub:
	direction string = 'vertical'
	gap int = 2
	description ?string
	configured_card bool
	configured_label string
	button ConfigurationButton
	errors []AuthErrorElement
}

pub fn (view &ConfigurationView) render() ConfigurationElement {
	mut guard := view.state.read()
	state := guard.get()
	if state.is_authenticated() {
		label := if email := state.email() { 'Signed in as ${*email}' } else { 'Signed in'.to_owned() }
		guard.drop()
		return ConfigurationElement{
			configured_card: true
			configured_label: label
			button: ConfigurationButton{id: 'x-ai-subscribed-sign-out'.to_owned(), label: 'Sign Out'.to_owned(), action: .sign_out, state: view.state.clone()}
		}
	}
	mut errors := []AuthErrorElement{}
	last_errors := state.last_auth_error()
	for index in 0 .. last_errors.len { errors << AuthErrorElement{text: last_errors[index].str()} }
	is_signing_in := state.is_signing_in()
	guard.drop()
	return ConfigurationElement{
		description: if view.compact { none } else { subscription_description.to_owned() }
		button: ConfigurationButton{
			id: 'sign-in'.to_owned()
			label: if is_signing_in { 'Signing in…'.to_owned() } else { 'Sign In'.to_owned() }
			action: .sign_in
			full_width: !view.compact
			style: 'Outlined'.to_owned()
			size: 'Medium'.to_owned()
			loading: is_signing_in
			disabled: is_signing_in
			state: view.state.clone()
		}
		errors: errors
	}
}
