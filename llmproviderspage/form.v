// SPDX-License-Identifier: GPL-3.0-or-later
module llmproviderspage

import sync.arc

pub fn new_input(placeholder &string, initial ?string, masked bool, mut host Host) arc.Arc[Resource] {
	return host.new_editor(placeholder.clone(), initial, masked)
}

pub fn new_model_input(_ int, mut host Host) ModelInput {
	defaults := host.default_open_ai_capabilities()
	name_placeholder := 'e.g. gpt-5, claude-opus-4, gemini-2.5-pro'
	completion_placeholder := '200000'
	output_placeholder := 'Max Output Tokens'
	max_placeholder := 'Max Tokens'
	return ModelInput{
		name:                         new_input(&name_placeholder, none, false, mut host)
		max_completion_tokens:        new_input(&completion_placeholder, '200000', false, mut host)
		max_output_tokens:            new_input(&output_placeholder, '32000', false, mut host)
		max_tokens:                   new_input(&max_placeholder, '200000', false, mut host)
		supports_tools:               defaults.tools
		supports_images:              defaults.images
		supports_parallel_tool_calls: defaults.parallel_tool_calls
		supports_prompt_cache_key:    defaults.prompt_cache_key
		supports_chat_completions:    defaults.chat_completions
		interleaved_reasoning:        defaults.interleaved_reasoning
		max_tokens_parameter:         defaults.max_tokens_parameter
	}
}

pub fn new_form(kind CompatibleProviderKind, mut host Host) LlmProviderForm {
	label := kind.label()
	url := kind.default_api_url()
	key_placeholder := '000000000000000000000000000000000000000000000000'
	return LlmProviderForm{
		kind:          kind
		provider_name: new_input(&label, none, false, mut host)
		api_url:       new_input(&url, none, false, mut host)
		api_key:       new_input(&key_placeholder, none, true, mut host)
		models:        [new_model_input(0, mut host)]
	}
}

pub fn open_llm_provider_form(mut window SettingsWindow, kind CompatibleProviderKind, mut host Host) {
	window.form.clear()
	window.form << new_form(kind, mut host)
	parent := 'Agent Configuration'
	selection := 'llm_providers'
	render := 'llm_provider_form_page'
	host.push_subpage(window.identity.get(), 'Add ${kind.label()}-Compatible Provider', &parent, &selection, true, &render)
}

pub fn parse_u64_field(value &string, name &string) !u64 {
	mut position := 0
	if value.len > 0 && (*value)[0] == `+` { position++ }
	if position == value.len { return error('${*name} must be a number') }
	mut number := u64(0)
	for position < value.len {
		c := (*value)[position]
		if c < `0` || c > `9` { return error('${*name} must be a number') }
		digit := u64(c - `0`)
		if number > (u64(18446744073709551615) - digit) / 10 {
			return error('${*name} must be a number')
		}
		number = number * 10 + digit
		position++
	}
	return number
}

pub fn parse_model_name(model &ModelValues) !string {
	if model.name.len == 0 { return error('Model Name cannot be empty') }
	return model.name.clone()
}

pub fn parse_open_ai_model(model &ModelValues) !OpenAiModel {
	completion_label := 'Max Completion Tokens'
	output_label := 'Max Output Tokens'
	max_label := 'Max Tokens'
	return OpenAiModel{
		name:                  parse_model_name(model)!
		max_completion_tokens: parse_u64_field(&model.max_completion_tokens, &completion_label)!
		max_output_tokens:     parse_u64_field(&model.max_output_tokens, &output_label)!
		max_tokens:            parse_u64_field(&model.max_tokens, &max_label)!
		reasoning_effort:      if model.supports_thinking {
			?ReasoningEffort(model.reasoning_effort)
		} else {
			none
		}
		capabilities:          OpenAiCapabilities{
			tools:                 model.supports_tools
			images:                model.supports_images
			parallel_tool_calls:   model.supports_parallel_tool_calls
			prompt_cache_key:      model.supports_prompt_cache_key
			chat_completions:      model.supports_chat_completions
			interleaved_reasoning: model.supports_thinking && model.supports_chat_completions && model.interleaved_reasoning
			max_tokens_parameter:  model.supports_chat_completions && model.max_tokens_parameter
		}
	}
}

pub fn parse_anthropic_model(model &ModelValues) !AnthropicModel {
	output_label := 'Max Output Tokens'
	max_label := 'Max Tokens'
	return AnthropicModel{
		name:              parse_model_name(model)!
		max_tokens:        parse_u64_field(&model.max_tokens, &max_label)!
		max_output_tokens: parse_u64_field(&model.max_output_tokens, &output_label)!
		capabilities:      AnthropicCapabilities{ tools: model.supports_tools, images: model.supports_images, prompt_caching: false }
	}
}

pub fn validate_llm_provider_form(values &LlmProviderFormValues, providers &[]Provider) !ValidatedForm {
	if values.provider_name.len == 0 { return error('Provider Name cannot be empty') }
	for provider in providers {
		if provider.id == values.provider_name || provider.name == values.provider_name {
			return error('Provider Name is already taken by another provider')
		}
	}
	if values.api_url.len == 0 { return error('API URL cannot be empty') }
	if values.api_key.len == 0 { return error('API Key cannot be empty') }
	mut names := map[string]bool{}
	mut open_ai := []OpenAiModel{}
	mut anthropic := []AnthropicModel{}
	// Parse every model before checking uniqueness, matching the Rust error order.
	for model in values.models {
		if values.kind == .open_ai {
			open_ai << parse_open_ai_model(&model)!
		} else {
			anthropic << parse_anthropic_model(&model)!
		}
	}
	for model in values.models {
		if model.name in names { return error('Model Names must be unique') }
		names[model.name] = true
	}
	return ValidatedForm{
		provider_name: values.provider_name.clone()
		api_url:       values.api_url.clone()
		api_key:       values.api_key.clone()
		models:        ParsedModels{ kind: values.kind, open_ai: open_ai, anthropic: anthropic }
	}
}

fn read_form(form &LlmProviderForm, mut host Host) LlmProviderFormValues {
	mut models := []ModelValues{}
	for i in 0 .. form.models.len {
		model := &form.models[i]
		models << ModelValues{
			name:                         host.editor_text(model.name.get())
			max_completion_tokens:        host.editor_text(model.max_completion_tokens.get())
			max_output_tokens:            host.editor_text(model.max_output_tokens.get())
			max_tokens:                   host.editor_text(model.max_tokens.get())
			reasoning_effort:             model.reasoning_effort
			supports_tools:               model.supports_tools
			supports_images:              model.supports_images
			supports_parallel_tool_calls: model.supports_parallel_tool_calls
			supports_prompt_cache_key:    model.supports_prompt_cache_key
			supports_chat_completions:    model.supports_chat_completions
			supports_thinking:            model.supports_thinking
			interleaved_reasoning:        model.interleaved_reasoning
			max_tokens_parameter:         model.max_tokens_parameter
		}
	}
	return LlmProviderFormValues{ kind: form.kind, provider_name: host.editor_text(form.provider_name.get()), api_url: host.editor_text(form.api_url.get()), api_key: host.editor_text(form.api_key.get()), models: models }
}

pub struct SaveTask implements Drop {
mut:
	window      arc.Weak[Resource]
	content     ProviderContent
	provider_id string
	api_key     string
	operation   []arc.Arc[Resource]
	provider    []Provider
	stage       int
	finished    bool
}

@[markused]
pub fn (mut task SaveTask) drop() {
	task.window.drop()
	for task.operation.len > 0 {
		mut owner := task.operation.pop()
		owner.drop()
	}
	for task.provider.len > 0 {
		mut provider := task.provider.pop()
		provider.drop()
	}
	drop_owned(task.content)
	unsafe {
		task.operation.free()
		task.provider.free()
		task.provider_id.free()
		task.api_key.free()
	}
}

pub fn save_llm_provider_form(mut window SettingsWindow, mut host Host) {
	if window.form.len == 0 { return }
	values := read_form(&window.form[0], mut host)
	providers := host.providers()
	validated := validate_llm_provider_form(&values, &providers) or {
		window.form[0].error_message = err.msg()
		host.notify(window.identity.get().id)
		return
	}
	name := validated.provider_name.clone()
	content := ProviderContent{ kind: values.kind, provider_name: validated.provider_name, api_url: validated.api_url, models: validated.models }
	host.schedule_save(SaveTask{ window: window.identity.downgrade(), content: content, provider_id: name, api_key: validated.api_key })
}

fn (mut task SaveTask) finish(message ?string, mut host Host) {
	task.finished = true
	task.operation.clear()
	if window := task.window.upgrade() {
		host.finish_save(window.get(), task.provider_id.clone(), message)
	}
}

pub fn (mut task SaveTask) poll(mut host Host) bool {
	if task.finished { return true }
	if task.stage == 0 {
		content := task.content
		task.content = ProviderContent{}
		task.operation << host.begin_settings_write(content)
		task.stage = 1
	}
	result := host.poll_operation(task.operation[0].get())
	if result.state == .pending {
		host.register_wake(task.operation[0].get())
		return false
	}
	if result.state == .canceled {
		task.finish('Settings update was canceled', mut host)
		return true
	}
	if result.state == .failed {
		task.finish(result.error_message, mut host)
		return true
	}
	task.operation.clear()
	if task.stage == 1 {
		provider := host.provider(&task.provider_id) or {
			task.finish('Provider was not registered', mut host)
			return true
		}
		key := task.api_key
		task.api_key = ''
		task.operation << host.begin_set_key(&provider, key)
		task.provider << provider
		task.stage = 2
		host.register_wake(task.operation[0].get())
		return false
	}
	task.finish(none, mut host)
	return true
}

pub fn finish_save(mut window SettingsWindow, provider_id string, message ?string, mut host Host) {
	if text := message {
		if window.form.len > 0 { window.form[0].error_message = text }
		host.notify(window.identity.get().id)
		return
	}
	window.provider_configuration_views.delete(provider_id)
	window.form.clear()
	host.pop_subpage(window.identity.get())
}
