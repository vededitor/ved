// SPDX-License-Identifier: GPL-3.0-or-later
module llmproviderspage

import sync.arc

pub fn render_llm_providers_page(window &SettingsWindow, mut host Host) Element {
	providers := host.visible_providers()
	mut children := []Element{}
	for index, provider in providers {
		children << render_provider_section(window, &provider, index == 0, mut host)
	}
	return Element{ kind: 'v_flex', id: 'llm-providers-page', style: 'size_full;px_8;pb_16;track_scroll;overflow_y_scroll', children: children }
}

pub fn render_add_llm_provider_popover() Element {
	return Element{
		kind:     'popover'
		id:       'add-llm-provider-popover'
		style:    'anchor:top_right;offset:0,2px'
		children: [
			Element{ kind: 'button', id: 'add-llm-provider', text: 'Add Provider', style: 'outlined;tab_index:0;tab_stop;label_small;start_icon:Plus:small:muted' },
			Element{
				kind:     'context_menu'
				text:     'Compatible APIs'
				children: [
					Element{ kind: 'entry', text: 'OpenAI', action: 'open_form', argument: 'open_ai' },
					Element{ kind: 'entry', text: 'Anthropic', action: 'open_form', argument: 'anthropic' },
				]
			},
		]
	}
}

pub fn render_provider_section(window &SettingsWindow, provider &Provider, first bool, mut host Host) Element {
	settings := host.provider_settings(provider)
	body := match settings.kind {
		.api_key { render_api_key_providers_item(provider, provider.name.clone(), settings) }
		.inline_view {
			view := get_or_create_configuration_view(window, provider, mut host)
			render_inline_body(provider.name.clone(), settings.title, settings.description, Element{ kind: 'view', resources: [view] })
		}
		.subpage { render_subpage_item(provider, settings.description) }
		.none { Element{ kind: 'div' } }
	}
	return Element{ kind: 'v_flex', style: 'min_w_0;${if first { 'pt_4' } else { 'pt_8' }};gap_1p5', children: [
		render_provider_header(provider.name.clone(), &provider.icon, provider.external_svg),
		body,
	] }
}

/// An icon + name header with a faded divider, mirroring `SettingsSectionHeader`
/// but able to render providers' external SVG icons.
pub fn render_provider_header(provider_name string, icon &string, external_svg bool) Element {
	return Element{
		kind:     'v_flex'
		style:    'w_full;gap_1p5'
		children: [
			Element{ kind: 'h_flex', style: 'gap_1p5', children: [
				Element{ kind: if external_svg { 'external_svg' } else { 'icon' }, text: icon.clone(), style: 'muted' },
				Element{ kind: 'label', text: provider_name, style: 'small;muted;buffer_font' },
			] },
			Element{ kind: 'divider', style: 'horizontal;border_faded' },
		]
	}
}

pub fn render_api_key_providers_item(provider &Provider, provider_name string, config ProviderSettings) Element {
	if config.has_key {
		return Element{
			kind:     'v_flex'
			style:    'gap_2'
			children: [Element{
				kind:      'configured_api_card'
				id:        'reset-api-key-${provider.id}'
				text:      if config.is_from_env_var {
					'API Key Set in Environment Variable'
				} else {
					'API Key Configured'
				}
				style:     'button:Reset Key;tab_index:0;tooltip:${if config.is_from_env_var {
					'To reset your API key, unset the ${config.env_var_name} environment variable.'
				} else {
					''
				}}'
				disabled:  config.is_from_env_var
				action:    'reset_key'
				providers: [provider.clone()]
			}]
		}
	}
	return Element{
		kind:     'v_flex'
		style:    'gap_2'
		children: [Element{
			kind:     'h_flex'
			style:    'pt_2p5;w_full;min_w_0;gap_4;justify_between'
			children: [
				Element{
					kind:     'v_flex'
					style:    'w_full;min_w_0;max_w_1_2;gap_0p5'
					children: [
						Element{ kind: 'label', text: 'API Key' },
						Element{ kind: 'h_flex', style: 'w_full;min_w_0;flex_wrap;gap_0p5', children: [
							Element{ kind: 'label', text: 'Visit the', style: 'small;muted' },
							Element{ kind: 'link', text: '${provider_name} dashboard', argument: config.api_key_url, action: 'open_url', style: 'no_icon;small;muted' },
							Element{ kind: 'label', text: 'to generate an API key.', style: 'small;muted' },
						] },
						Element{ kind: 'label', text: 'Or set the ${config.env_var_name} env var and restart Zed for it to take effect.', style: 'xsmall;muted' },
					]
				},
				Element{ kind: 'settings_input', id: '${provider.id}-api-key-input', text: '${provider_name} API Key', style: 'tab_index:0;placeholder:xxxxxxxxxxxxxxxxxxxx', action: 'confirm_key', providers: [provider.clone()] },
			]
		}]
	}
}

pub fn render_inline_body(provider_name string, title ?string, description ?Description, view Element) Element {
	if title == none && description == none {
		return Element{ kind: 'v_flex', style: 'pt_1;w_full;min_w_0', children: [view] }
	}
	mut labels := []Element{}
	if heading := title { labels << Element{ kind: 'label', text: heading } }
	if detail := description { labels << render_inline_description(provider_name, detail) }
	return Element{
		kind:     'h_flex'
		style:    'pt_2p5;w_full;min_w_0;gap_4;justify_between'
		children: [
			Element{ kind: 'v_flex', style: 'w_full;min_w_0;max_w_1_2;debug_selector:inline-provider-description', children: labels },
			Element{ kind: 'h_flex', style: 'min_w_0;max_w_1_2;flex_1;justify_end', children: [view] },
		]
	}
}

pub fn render_subpage_item(provider &Provider, description ?Description) Element {
	mut labels := [Element{ kind: 'label', text: 'Configure Provider' }]
	if detail := description { labels << render_inline_description(provider.name.clone(), detail) }
	return Element{
		kind:     'h_flex'
		style:    'pt_2p5;w_full;min_w_0;gap_4;justify_between'
		children: [
			Element{ kind: 'v_flex', style: 'w_full;min_w_0;max_w_1_2;gap_0p5', children: labels },
			Element{ kind: 'button', id: 'configure-${provider.id}', text: 'Configure', style: 'outlined_ghost;medium;end_icon:ChevronRight:small:muted;tab_index:0', action: 'configure_provider', argument: provider.id.clone() },
		]
	}
}

pub fn render_inline_description(provider_name string, description Description) Element {
	if description.api_key_url {
		return Element{ kind: 'h_flex', style: 'gap_0p5', children: [
			Element{ kind: 'label', text: 'To find an API key, visit the', style: 'small;muted' },
			Element{ kind: 'link', text: '${provider_name} dashboard.', argument: description.text, action: 'open_url', style: 'small' },
		] }
	}
	return Element{ kind: 'label', text: description.text, style: 'small;muted' }
}

pub fn open_provider_configuration(mut window SettingsWindow, provider_id string, mut host Host) {
	title := if provider := host.provider(&provider_id) {
		provider.name.clone()
	} else {
		provider_id.clone()
	}
	window.configuring_provider = provider_id
	parent := 'Agent Configuration'
	selection := 'llm_providers'
	render := 'provider_config_sub_page'
	host.push_subpage(window.identity.get(), title, &parent, &selection, true, &render)
}

pub fn render_provider_config_sub_page(window &SettingsWindow, mut host Host) Element {
	id := window.configuring_provider or { return Element{ kind: 'div' } }
	provider := host.provider(&id) or { return Element{ kind: 'div' } }
	settings := host.provider_settings(&provider)
	if settings.kind !in [.inline_view, .subpage] { return Element{ kind: 'div' } }
	view := get_or_create_configuration_view(window, &provider, mut host)
	return Element{ kind: 'v_flex', id: 'provider-config-sub-page', style: 'size_full;pt_2p5;px_8;pb_16;track_scroll;overflow_y_scroll', children: [Element{ kind: 'view', resources: [view] }] }
}

pub fn get_or_create_configuration_view(window &SettingsWindow, provider &Provider, mut host Host) arc.Arc[Resource] {
	if provider.id in window.provider_configuration_views {
		return window.provider_configuration_views[provider.id].clone()
	}
	view := host.create_configuration_view(provider)
	// Store the view for future renders by deferring a mutation
	host.defer_cache(window.identity.downgrade(), provider.id.clone(), view.clone())
	return view
}

pub fn cache_configuration_view(mut window SettingsWindow, provider_id string, view arc.Arc[Resource]) {
	window.provider_configuration_views[provider_id] = view
}

pub fn dispatch_element(mut window SettingsWindow, element &Element, input ?string, checked bool, mut host Host) ! {
	if element.disabled { return }
	match element.action {
		'reset_key' {
			if element.providers.len == 0 { return error('Missing provider capture') }
			op := host.begin_set_key(&element.providers[0], none)
			host.detach_key_operation(element.providers[0].clone(), op)
		}
		'confirm_key' {
			if key := input {
				if key.len > 0 {
					if element.providers.len == 0 { return error('Missing provider capture') }
					op := host.begin_set_key(&element.providers[0], key)
					host.detach_key_operation(element.providers[0].clone(), op)
				}
			}
		}
		'open_url' { host.open_url(&element.argument) }
		'configure_provider' {
			open_provider_configuration(mut window, element.argument.clone(), mut host)
		}
		'open_form' {
			open_llm_provider_form(mut window, if element.argument == 'anthropic' {
				CompatibleProviderKind.anthropic
			} else {
				CompatibleProviderKind.open_ai
			}, mut host)
		}
		'add_model' {
			if window.form.len > 0 {
				window.form[0].models << new_model_input(window.form[0].models.len, mut host)
			}
			host.notify(window.identity.get().id)
		}
		'remove_model' {
			if window.form.len > 0 && element.index >= 0 && element.index < window.form[0].models.len {
				window.form[0].models.delete(element.index)
			}
			host.notify(window.identity.get().id)
		}
		'capability', 'reasoning_effort' {
			if window.form.len > 0 && element.index >= 0 && element.index < window.form[0].models.len {
				mut model := &window.form[0].models[element.index]
				if element.action == 'reasoning_effort' {
					model.reasoning_effort = match element.argument {
						'none' { .none }
						'minimal' { .minimal }
						'low' { .low }
						'medium' { .medium }
						'high' { .high }
						'xhigh' { .xhigh }
						'max' { .max }
						else { return error('Unknown reasoning effort') }
					}
				} else {
					match element.argument {
						'supports-tools' { model.supports_tools = checked }
						'supports-images' { model.supports_images = checked }
						'supports-parallel-tool-calls' {
							model.supports_parallel_tool_calls = checked
						}
						'supports-prompt-cache-key' { model.supports_prompt_cache_key = checked }
						'supports-chat-completions' { model.supports_chat_completions = checked }
						'supports-thinking' { model.supports_thinking = checked }
						'interleaved-reasoning' { model.interleaved_reasoning = checked }
						'max-tokens-parameter' { model.max_tokens_parameter = checked }
						else { return error('Unknown capability') }
					}
				}
			}
			host.notify(window.identity.get().id)
		}
		'cancel_form' {
			window.form.clear()
			host.pop_subpage(window.identity.get())
		}
		'save_form' { save_llm_provider_form(mut window, mut host) }
		else { return error('Unknown provider action: ${element.action}') }
	}
}
