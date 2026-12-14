// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

import modules.agent.acp.acpthread

// thread_view.rs:12910
pub fn provider_by_name(name string, cx &ViewContext) ?LanguageModelProviderSnapshot {
	for provider in cx.thread_controls.providers {
		if provider.name == name { return provider.clone() }
	}
	return none
}

pub fn (mut view ThreadView) render_thread_error(mut window Window, mut cx ViewContext) ?UiElement {
	err := view.thread_error or { return none }
	callout := match err.kind {
		.other { view.render_any_thread_error(err.message.clone(), mut window, mut cx) }
		.refusal { view.render_refusal_error(cx) }
		.data_retention_consent_required { view.render_data_retention_consent_error(cx) }
		.authentication_required {
			view.render_authentication_required_error(err.message.clone(), cx)
		}
		.zed_payment_required { view.render_zed_payment_required_error(cx) }
		.rate_limit_exceeded {
			view.render_error_callout('Rate Limit Reached', "${err.provider}'s rate limit was reached. Zed will retry automatically. You can also wait a moment and try again.", true, true, cx)
		}
		.server_overloaded {
			view.render_error_callout('Provider Unavailable', "${err.provider}'s servers are temporarily unavailable. Zed will retry automatically. If the problem persists, check the provider's status page.", true, true, cx)
		}
		.prompt_too_large { view.render_prompt_too_large_error(cx) }
		.no_credentials {
			message := if provider := provider_by_name(err.provider, cx) {
				provider.missing_credentials_message.clone()
			} else {
				'No credentials are configured for ${err.provider}.'
			}
			view.render_error_callout('Credentials Missing', message, false, true, cx)
		}
		.stream_error {
			view.render_error_callout('Connection Interrupted', "The connection to ${err.provider}'s API was interrupted. Zed will retry automatically. If the problem persists, check your network connection.", true, true, cx)
		}
		.authentication_failed {
			message := if provider := provider_by_name(err.provider, cx) {
				provider.authentication_error_message.clone()
			} else {
				'Could not authenticate with ${err.provider}.'
			}
			view.render_error_callout('Authentication Failed', message, false, false, cx)
		}
		.permission_denied {
			view.render_error_callout('Permission Denied', if err.message_present {
				err.message.clone()
			} else {
				'${err.provider} rejected the request due to insufficient permissions.'
			}, false, false, cx)
		}
		.provider_rejection {
			view.render_error_callout('Request Failed', err.message.clone(), true, false, cx)
		}
		.max_output_tokens {
			view.render_error_callout('Output Limit Reached', 'The model stopped because it reached its maximum output length. You can ask it to continue where it left off.', false, false, cx)
		}
		.no_model_selected {
			view.render_model_not_available_error(cx) or { view.render_error_callout('No Model Selected', 'Select a model from the model picker below to get started.', false, false, cx) }
		}
		.api_error {
			view.render_error_callout('API Error', "${err.provider}'s API returned an unexpected error. If the problem persists, try switching models or restarting Zed.", true, true, cx)
		}
	}
	return UiElement{ kind: 'div', children: [ctrl_with_border(callout, view.callout_border_position())] }
}

pub fn (view &ThreadView) render_refusal_error(cx &ViewContext) UiElement {
	message := '${view.current_model_name(cx)} refused to respond to this prompt. This can happen when a model believes the prompt violates its content policy or safety guidelines, so rephrasing it can sometimes address the issue.'
	return ctrl_callout('Request Refused', message, 'error', [
		view.create_copy_button(message.clone()),
		view.dismiss_error_button(cx),
	])
}

pub fn (view &ThreadView) render_authentication_required_error(error string, cx &ViewContext) UiElement {
	return ctrl_callout('Authentication Required', error, 'error', [
		view.authenticate_button(cx),
		view.create_copy_button(error.clone()),
		view.dismiss_error_button(cx),
	])
}

pub fn (view &ThreadView) render_zed_payment_required_error(cx &ViewContext) UiElement {
	message := 'You reached your free usage limit. Upgrade to Zed Pro for more prompts.'
	return ctrl_callout('Free Usage Exceeded', message, 'error', [
		view.upgrade_button(cx),
		view.create_copy_button(message.clone()),
		view.dismiss_error_button(cx),
	])
}

pub fn (view &ThreadView) render_error_callout(title string, message string, show_retry bool, show_copy bool, cx &ViewContext) UiElement {
	mut actions := []UiElement{}
	if show_retry && view.thread.can_retry(&cx.acp) { actions << view.retry_button(cx) }
	if show_copy { actions << view.create_copy_button(message.clone()) }
	actions << view.dismiss_error_button(cx)
	return ctrl_callout(title, message, 'error', actions)
}

pub fn (view &ThreadView) render_model_not_available_error(cx &ViewContext) ?UiElement {
	native := ctrl_native(view, cx) or { return none }
	if native.resolution == .ready { return none }
	mut authenticated := false
	for provider in cx.thread_controls.providers {
		if provider.authenticated {
			authenticated = true
			break
		}
	}
	mut title := 'No model selected'
	mut description := if authenticated {
		'Choose a different model or configure other providers to get started'
	} else {
		'Configure a provider to get started'
	}
	if native.resolution == .unresolved {
		mut found := false
		for provider in cx.thread_controls.providers {
			if provider.id != native.selected_provider_id { continue }
			found = true
			if !provider.authenticated {
				title = 'Failed to authenticate with ${provider.name} provider'
				description = 'Open the settings to configure the selected provider'
			} else {
				title = 'Model ${native.selected_model_id} was not found'
				description = 'You may need to reconfigure authentication for this provider'
			}
			break
		}
		if !found {
			title = 'Provider ${native.selected_provider_id} was not found'
			description = 'Open the settings to configure providers'
		}
	}
	mut actions := [view.open_llm_providers_settings_button(cx)]
	if authenticated { actions << view.open_model_selector_button(cx) }
	actions << view.dismiss_error_button(cx)
	return ctrl_callout(title, description, 'error', actions)
}

pub fn (view &ThreadView) open_llm_providers_settings_button(cx &ViewContext) UiElement {
	mut button := ctrl_button('configure-llm-provider', 'Configure Provider', 'configure_provider', {})
	button.style['button_style'] = 'filled'
	return button
}

pub fn (view &ThreadView) open_model_selector_button(cx &ViewContext) UiElement {
	mut button := ctrl_button('open-model-selector', 'Select Model', 'open_model_selector', {})
	button.style['button_style'] = 'filled'
	button.style['keybinding'] = 'ToggleModelSelector'
	return button
}

pub fn (view &ThreadView) render_prompt_too_large_error(cx &ViewContext) UiElement {
	message := "This conversation is too long for the model's context window. Start a new thread or remove some attached files to continue."
	return ctrl_callout('Context Too Large', message, 'error', [
		view.new_thread_button(cx),
		view.create_copy_button(message.clone()),
		view.dismiss_error_button(cx),
	])
}

pub fn (view &ThreadView) retry_button(cx &ViewContext) UiElement {
	return ctrl_button('retry', 'Retry', 'retry_generation', {})
}

pub fn (view &ThreadView) new_thread_button(cx &ViewContext) UiElement {
	return ctrl_button('new_thread', 'New Thread', 'new_thread', {})
}

pub fn (view &ThreadView) upgrade_button(cx &ViewContext) UiElement {
	mut button := ctrl_button('upgrade', 'Upgrade', 'upgrade', {})
	button.style['button_style'] = 'tinted_accent'
	return button
}

pub fn (view &ThreadView) authenticate_button(cx &ViewContext) UiElement {
	return UiElement{ kind: 'div', id: 'authenticate-submission', children: [ctrl_button('authenticate', 'Authenticate', 'authenticate', {})] }
}

pub fn (mut view ThreadView) authenticate_failed_submission(mut window Window, mut cx ViewContext) {
	view.clear_thread_error(mut cx)
	if !view.thread.uses_reported_activity() {
		if message := view.in_flight_prompt(cx) {
			if !thread_content_editable(&message) || view.message_editor.read_only {
				view.handle_thread_error(ExternalError{ message: 'This saved submission cannot be restored into the composer. The original submission and draft have been kept.' }, mut cx)
				return
			}
			if id := view.current_submission {
				if record := view.thread.submission(id) {
					if record.state in [.completed, .failed, .cancelled] {
						view.thread.forget_submission(id, mut cx.acp)
						view.current_submission = none
					}
				}
			}
			view.message_editor.set_thread_message(message.clone())
			cx.effect(HostEffect{
				kind:       'message_editor.set_message'
				session_id: view.session_id.clone()
				content:    message.clone()
				payload:    {
					'editor': view.message_editor.focus_handle.clone()
					'window': window.id.clone()
				}
			})
		}
	}
	view.dispatch_parent_thread_action('authenticate', {}, mut window, mut cx)
}

pub fn (view &ThreadView) current_model_name(cx &ViewContext) string {
	if view.as_native_connection(cx) != none {
		if view.model_selector {
			return view.core.connection.active_model_names[view.session_id] or { view.active_model_name or { 'The model' } }
		}
		return 'The model'
	}
	return view.agent_id.clone()
}

pub fn (mut view ThreadView) render_any_thread_error(error string, mut window Window, mut cx ViewContext) UiElement {
	markdown := if existing := view.thread_error_markdown {
		existing
	} else {
		acpthread.new_markdown(error.clone())
	}
	view.thread_error_markdown = markdown
	mut style := themed_markdown_style(&window, cx)
	style.text_color = cx.ui.theme.text_muted.clone()
	mut children := [UiElement{ kind: 'description_slot', children: [view.render_markdown(markdown, style, cx)] }]
	if view.thread.can_retry(&cx.acp) {
		mut retry := ctrl_button('retry', '', 'retry_generation', {})
		retry.style['icon'] = 'rotate_cw'
		retry.tooltip = 'Retry Generation'
		children << retry
	}
	children << view.create_copy_button(error.clone())
	children << view.dismiss_error_button(cx)
	return ctrl_callout('An Error Happened', '', 'error', children)
}

pub fn (view &ThreadView) render_markdown(markdown &acpthread.Markdown, style MarkdownStyle, cx &ViewContext) UiElement {
	mut element := render_agent_markdown(markdown, style, view.workspace.clone(), &view.code_span_resolver, cx)
	element.actions << ctrl_action('mermaid_zoom', {})
	return element
}

pub fn (view &ThreadView) create_copy_button(message string) UiElement {
	mut button := ctrl_button('copy-error-message', '', 'copy_error', {
		'message': message
	})
	button.style['icon'] = 'copy'
	button.tooltip = 'Copy Error Message'
	return button
}

pub fn (view &ThreadView) dismiss_error_button(cx &ViewContext) UiElement {
	mut button := ctrl_button('dismiss', '', 'dismiss_error', {})
	button.style['icon'] = 'close'
	button.tooltip = 'Dismiss'
	return button
}
