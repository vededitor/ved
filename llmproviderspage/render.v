// SPDX-License-Identifier: GPL-3.0-or-later
module llmproviderspage

import sync.arc

pub fn render_llm_provider_form_page(window &SettingsWindow, mut host Host) Element {
	if window.form.len == 0 { return Element{ kind: 'div' } }
	form := &window.form[0]
	mut footer := []Element{}
	if message := form.error_message { footer << render_form_error(message.clone()) }
	footer << render_form_actions()
	return Element{
		kind:     'v_flex'
		style:    'size_full'
		children: [
			Element{
				kind:     'v_flex'
				id:       'llm-provider-form-page'
				style:    'track_scroll;pt_2p5;px_8;pb_16;gap_4;overflow_y_scroll'
				children: [
					Element{ kind: 'label', text: if form.kind == .open_ai {
						'This provider will use an OpenAI-compatible API.'
					} else {
						'This provider will use an Anthropic Messages-compatible API.'
					} },
					Element{ kind: 'divider', style: 'horizontal;flex_shrink_0' },
					render_form_field('Provider Name', 'A unique name used to identify this provider.', &form.provider_name),
					render_form_field('API URL', 'The base URL for the compatible API.', &form.api_url),
					render_form_field('API Key', 'Stored in the system keychain, not in settings.json.', &form.api_key),
					render_models_section(form, mut host),
				]
			},
			Element{ kind: 'v_flex', style: 'px_8;py_2p5;gap_1;border_t_1;border_variant', children: footer },
		]
	}
}

pub fn render_form_field(title string, description string, editor &arc.Arc[Resource]) Element {
	return Element{
		kind:     'v_flex'
		style:    'w_full;gap_1p5'
		children: [
			Element{ kind: 'v_flex', style: 'gap_0p5', children: [
				Element{ kind: 'h_flex', style: 'gap_0p5', children: [
					Element{ kind: 'label', text: title },
					Element{ kind: 'label', text: '*', style: 'small;error;mb_2' },
				] },
				Element{ kind: 'label', text: description, style: 'small;muted' },
			] },
			Element{ kind: 'h_flex', style: 'w_full;min_w_64;h_8;px_2;rounded_md;border_1;border:theme.border;background:editor_background;track_focus:${editor.get().id};tab_index:0;tab_stop;focus_border:border_focused', children: [Element{ kind: 'editor', resources: [editor.clone()] }] },
		]
	}
}

pub fn render_models_section(form &LlmProviderForm, mut host Host) Element {
	mut children := [Element{ kind: 'h_flex', style: 'justify_between', children: [
		Element{ kind: 'label', text: 'Models' },
		Element{ kind: 'button', id: 'add-model', text: 'Add Model', style: 'start_icon:Plus:xsmall:muted;label_small', action: 'add_model' },
	] }]
	for index in 0 .. form.models.len {
		children << render_model(form.kind, &form.models[index], index, form.models.len, mut host)
	}
	return Element{ kind: 'v_flex', style: 'mt_1;gap_2', children: children }
}

pub fn render_model(kind CompatibleProviderKind, model &ModelInput, index int, count int, mut host Host) Element {
	mut children := [render_form_field('Model Name', "The model's name in the provider's API.", &model.name)]
	if kind == .open_ai {
		children << render_form_field('Max Completion Tokens', 'Maximum completion tokens for OpenAI-compatible requests.', &model.max_completion_tokens)
	}
	children << render_form_field('Max Output Tokens', 'The maximum number of tokens the model can output.', &model.max_output_tokens)
	children << render_form_field('Max Tokens', 'The model context window size.', &model.max_tokens)
	children << render_model_capabilities(kind, model, index, mut host)
	if count > 1 {
		children << Element{ kind: 'button', id: 'remove-model-${index}', text: 'Remove Model', index: index, action: 'remove_model', style: 'start_icon:Trash:xsmall:muted;label_small;outlined;full_width' }
	}
	return Element{ kind: 'v_flex', style: 'p_2;gap_2;rounded_sm;border_1;border_dashed;border:theme.border:0.6;background:element_active:0.15', children: children }
}

pub fn render_model_capabilities(kind CompatibleProviderKind, model &ModelInput, index int, mut host Host) Element {
	mut children := [
		render_capability_checkbox('supports-tools', index, 'Supports tools', model.supports_tools),
		render_capability_checkbox('supports-images', index, 'Supports images', model.supports_images),
	]
	if kind == .open_ai {
		children << render_capability_checkbox('supports-parallel-tool-calls', index, 'Supports parallel_tool_calls', model.supports_parallel_tool_calls)
		children << render_capability_checkbox('supports-prompt-cache-key', index, 'Supports prompt_cache_key', model.supports_prompt_cache_key)
		children << render_capability_checkbox('supports-chat-completions', index, 'Supports /chat/completions', model.supports_chat_completions)
		if model.supports_chat_completions {
			children << render_capability_checkbox('max-tokens-parameter', index, 'Uses max_tokens for output limit', model.max_tokens_parameter)
		}
		children << render_capability_checkbox('supports-thinking', index, 'Supports thinking', model.supports_thinking)
		if model.supports_thinking {
			children << render_reasoning_effort_selector(model.reasoning_effort, index, mut host)
			if model.supports_chat_completions {
				children << render_capability_checkbox('interleaved-reasoning', index, 'Preserves thinking in chat history', model.interleaved_reasoning)
			}
		}
	}
	return Element{ kind: 'v_flex', style: 'gap_1', children: children }
}

pub fn render_capability_checkbox(id string, index int, label string, checked bool) Element {
	return Element{ kind: 'checkbox', id: '${id}-${index}', text: label, index: index, selected: checked, action: 'capability', argument: id }
}

pub fn render_reasoning_effort_selector(selected ReasoningEffort, index int, mut host Host) Element {
	options := host.selectable_efforts()
	mut entries := []Element{}
	for option in options {
		entries << Element{ kind: 'context_menu_entry', text: option.label.clone(), style: 'toggleable:end', selected: option.value == selected, action: 'reasoning_effort', argument: option.value.str(), index: index }
	}
	return Element{ kind: 'v_flex', style: 'gap_1', children: [
		Element{ kind: 'label', text: 'Default reasoning effort', style: 'small' },
		Element{ kind: 'dropdown', id: 'reasoning-effort-selector-${index}', text: host.effort_label(selected), style: 'outlined;trigger_compact;full_width;aria:Default reasoning effort', children: entries },
	] }
}

pub fn render_form_error(message string) Element {
	return Element{ kind: 'h_flex', style: 'w_full;gap_2', children: [
		Element{ kind: 'icon', text: 'XCircle', style: 'small;error' },
		Element{ kind: 'label', text: message, style: 'small;error' },
	] }
}

pub fn render_form_actions() Element {
	return Element{ kind: 'h_flex', style: 'w_full;gap_1;justify_end', children: [
		Element{ kind: 'button', id: 'llm-provider-form-cancel', text: 'Cancel', action: 'cancel_form' },
		Element{ kind: 'button', id: 'llm-provider-form-save', text: 'Save Provider', style: 'filled', action: 'save_form' },
	] }
}
