// SPDX-License-Identifier: GPL-3.0-or-later
module llmproviderspage

import sync.arc

pub enum CompatibleProviderKind {
	open_ai
	anthropic
}

pub fn (kind CompatibleProviderKind) label() string {
	return if kind == .open_ai { 'OpenAI' } else { 'Anthropic' }
}

pub fn (kind CompatibleProviderKind) default_api_url() string {
	return if kind == .open_ai { 'https://api.openai.com/v1' } else { 'https://api.anthropic.com' }
}

pub enum ReasoningEffort {
	none
	minimal
	low
	medium
	high
	xhigh
	max
}

pub struct EffortOption implements IClone {
pub:
	value ReasoningEffort
	label string
}

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

pub struct Provider implements IClone, Drop {
pub:
	id           string
	name         string
	icon         string
	external_svg bool
pub mut:
	native arc.Arc[Resource]
}

pub fn (provider &Provider) clone() Provider {
	return Provider{ id: provider.id.clone(), name: provider.name.clone(), icon: provider.icon.clone(), external_svg: provider.external_svg, native: provider.native.clone() }
}

@[markused]
pub fn (mut provider Provider) drop() {
	provider.native.drop()
	unsafe {
		provider.id.free()
		provider.name.free()
		provider.icon.free()
	}
}

pub enum SettingsViewKind {
	none
	api_key
	inline_view
	subpage
}

pub struct Description implements IClone {
pub:
	api_key_url bool
	text        string
}

pub struct ProviderSettings implements IClone {
pub:
	kind            SettingsViewKind
	title           ?string
	description     ?Description
	has_key         bool
	is_from_env_var bool
	env_var_name    string
	api_key_url     string
}

pub struct OpenAiCapabilities implements Copy {
pub:
	tools                 bool
	images                bool
	parallel_tool_calls   bool
	prompt_cache_key      bool
	chat_completions      bool
	interleaved_reasoning bool
	max_tokens_parameter  bool
}

pub struct AnthropicCapabilities implements Copy {
pub:
	tools          bool
	images         bool
	prompt_caching bool
}

pub struct OpenAiModel implements IClone {
pub:
	name                  string
	display_name          ?string
	max_completion_tokens ?u64
	max_output_tokens     ?u64
	max_tokens            u64
	reasoning_effort      ?ReasoningEffort
	capabilities          OpenAiCapabilities
}

pub struct AnthropicModel implements IClone {
pub:
	name                string
	display_name        ?string
	max_tokens          u64
	tool_override       ?string
	max_output_tokens   ?u64
	default_temperature ?f64
	extra_beta_headers  []string
	mode                ?string
	capabilities        AnthropicCapabilities
}

pub struct ParsedModels implements Owned {
pub:
	kind      CompatibleProviderKind
	open_ai   []OpenAiModel
	anthropic []AnthropicModel
}

pub struct ModelValues implements IClone {
pub:
	name                         string
	max_completion_tokens        string
	max_output_tokens            string
	max_tokens                   string
	reasoning_effort             ReasoningEffort = .medium
	supports_tools               bool
	supports_images              bool
	supports_parallel_tool_calls bool
	supports_prompt_cache_key    bool
	supports_chat_completions    bool
	supports_thinking            bool
	interleaved_reasoning        bool
	max_tokens_parameter         bool
}

pub struct LlmProviderFormValues implements Owned {
pub:
	kind          CompatibleProviderKind
	provider_name string
	api_url       string
	api_key       string
	models        []ModelValues
}

pub struct ValidatedForm implements Owned {
pub:
	provider_name string
	api_url       string
	api_key       string
	models        ParsedModels
}

pub struct ProviderContent implements Owned {
pub:
	kind           CompatibleProviderKind
	provider_name  string
	api_url        string
	models         ParsedModels
	custom_headers ?map[string]string
}

pub struct ModelInput implements Drop {
pub mut:
	name                         arc.Arc[Resource]
	max_completion_tokens        arc.Arc[Resource]
	max_output_tokens            arc.Arc[Resource]
	max_tokens                   arc.Arc[Resource]
	reasoning_effort             ReasoningEffort = .medium
	supports_tools               bool
	supports_images              bool
	supports_parallel_tool_calls bool
	supports_prompt_cache_key    bool
	supports_chat_completions    bool
	supports_thinking            bool
	interleaved_reasoning        bool
	max_tokens_parameter         bool
}

@[markused]
pub fn (mut model ModelInput) drop() {
	model.name.drop()
	model.max_completion_tokens.drop()
	model.max_output_tokens.drop()
	model.max_tokens.drop()
}

pub struct LlmProviderForm implements Drop {
pub mut:
	kind          CompatibleProviderKind
	provider_name arc.Arc[Resource]
	api_url       arc.Arc[Resource]
	api_key       arc.Arc[Resource]
	models        []ModelInput
	error_message ?string
}

@[markused]
pub fn (mut form LlmProviderForm) drop() {
	form.provider_name.drop()
	form.api_url.drop()
	form.api_key.drop()
	for form.models.len > 0 {
		mut model := form.models.pop()
		model.drop()
	}
	drop_owned(form.error_message)
	unsafe { form.models.free() }
}

pub struct SettingsWindow implements Drop {
pub mut:
	identity                     arc.Arc[Resource]
	provider_configuration_views map[string]arc.Arc[Resource]
	configuring_provider         ?string
	form                         []LlmProviderForm
}

@[markused]
pub fn (mut window SettingsWindow) drop() {
	window.identity.drop()
	window.provider_configuration_views.clear()
	for window.form.len > 0 {
		mut form := window.form.pop()
		form.drop()
	}
	drop_owned(window.configuring_provider)
	unsafe {
		window.provider_configuration_views.free()
		window.form.free()
	}
}

// The tree owns all native view/provider captures until the corresponding
// element or callback is dropped by the GPUI adapter.
pub struct Element implements Drop {
pub:
	kind     string
	id       string
	text     string
	style    string
	action   string
	argument string
	index    int
	selected bool
	disabled bool
pub mut:
	children  []Element
	providers []Provider
	resources []arc.Arc[Resource]
}

@[markused]
pub fn (mut element Element) drop() {
	for element.children.len > 0 {
		mut child := element.children.pop()
		child.drop()
	}
	for element.providers.len > 0 {
		mut provider := element.providers.pop()
		provider.drop()
	}
	for element.resources.len > 0 {
		mut owner := element.resources.pop()
		owner.drop()
	}
	unsafe {
		element.children.free()
		element.providers.free()
		element.resources.free()
		element.kind.free()
		element.id.free()
		element.text.free()
		element.style.free()
		element.action.free()
		element.argument.free()
	}
}

pub enum PollState {
	pending
	ready
	failed
	canceled
}

pub struct OperationPoll implements IClone {
pub:
	state         PollState
	error_message string
}

// Required native boundaries: GPUI entities/editors, the language-model registry,
// settings file completion, credentials and scheduling. Every operation owner
// releases/cancels its native work on final Drop; register_wake must repoll it.
pub interface Host {
mut:
	visible_providers() []Provider
	providers() []Provider
	provider(id &string) ?Provider
	provider_settings(provider &Provider) ProviderSettings
	create_configuration_view(provider &Provider) arc.Arc[Resource]
	defer_cache(window arc.Weak[Resource], provider_id string, view arc.Arc[Resource])
	new_editor(placeholder string, initial ?string, masked bool) arc.Arc[Resource]
	editor_text(editor &Resource) string
	default_open_ai_capabilities() OpenAiCapabilities
	selectable_efforts() []EffortOption
	effort_label(effort ReasoningEffort) string
	push_subpage(window &Resource, title string, parent &string, selection &string, scroll bool, render_id &string)
	pop_subpage(window &Resource)
	notify(window_id u64)
	begin_settings_write(content ProviderContent) arc.Arc[Resource]
	begin_set_key(provider &Provider, key ?string) arc.Arc[Resource]
	poll_operation(operation &Resource) OperationPoll
	register_wake(operation &Resource)
	schedule_save(task SaveTask)
	detach_key_operation(provider Provider, operation arc.Arc[Resource])
	finish_save(window &Resource, provider_id string, error_message ?string)
	open_url(url &string)
}
