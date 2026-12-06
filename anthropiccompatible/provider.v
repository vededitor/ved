// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/language_models/src/provider/anthropic_compatible.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module anthropiccompatible

import sync.arc

pub const api_key_placeholder = 'sk-ant-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx'
pub enum ModeKind { default_mode thinking adaptive }
pub enum Effort { low medium high xhigh max }
pub enum CacheMode { disabled legacy }
pub struct Mode { pub: kind ModeKind budget_tokens u64 }
pub struct Capabilities { pub: tools bool images bool prompt_caching bool }
pub struct Header implements IClone { pub: name string value string }
pub struct AvailableModel implements IClone {
pub:
	name string
	display_name ?string
	max_tokens u64
	max_output_tokens ?u64
	default_temperature ?f32
	mode ?Mode
	capabilities Capabilities
	tool_override ?string
	extra_beta_headers []string
}
pub struct Settings implements IClone { pub: url string available_models []AvailableModel custom_headers []Header }
pub fn (settings &Settings) api_url() string { return settings.url.clone() }
pub struct Model implements IClone {
pub:
	id string
	display_name string
	max_input_tokens u64
	max_output_tokens u64
	default_temperature f32
	mode Mode
	thinking_types ?string
	supports_thinking bool
	supports_adaptive_thinking bool
	supports_images bool
	supports_speed bool
	supports_compaction bool
	supported_effort_levels []Effort
	tool_override ?string
	extra_beta_headers []string
}
pub struct EffortLevel { pub: name string value string is_default bool supports_disabling_thinking ?bool }
pub struct LanguageModel {
pub:
	id string
	name string
	provider_id string
	provider_name string
	telemetry_id string
	max_input_tokens u64
	max_output_tokens ?u64
	supports_tools bool
	supports_images bool
	supports_streaming_tools bool
	tool_choice_auto bool
	tool_choice_any bool
	tool_choice_none bool
	supports_thinking bool
	effort_levels []EffortLevel
}
pub fn available_model_to_anthropic_model(available &AvailableModel) Model {
	mode := available.mode or { Mode{} }
	thinking := mode.kind in [.thinking, .adaptive]
	adaptive := mode.kind == .adaptive
	return Model{id: available.name.clone(), display_name: if name := available.display_name { name.clone() } else { available.name.clone() },
		max_input_tokens: available.max_tokens, max_output_tokens: available.max_output_tokens or { u64(4096) },
		default_temperature: available.default_temperature or { f32(1.0) }, mode: mode,
		supports_thinking: thinking, supports_adaptive_thinking: adaptive, supports_images: available.capabilities.images,
		supported_effort_levels: if adaptive { [Effort.low, .medium, .high, .xhigh, .max] } else { []Effort{} },
		tool_override: if value := available.tool_override { ?string(value.clone()) } else { ?string(none) }, extra_beta_headers: available.extra_beta_headers.clone()}
}
pub struct Request { pub: text string tools []string }
pub struct ConversionInput {
pub:
	request Request
	request_id string
	temperature f32
	max_output_tokens u64
	mode Mode
	cache_mode CacheMode
	provider_id string
	thinking_budget_override ?u64
	extra_flag bool
}
pub struct WireRequest { pub: input ConversionInput pub mut: speed ?string }
pub struct Event { pub: text string }
pub struct Completion { pub: events []string }
pub struct LoadedKey { pub: key ?string }
pub interface Runtime {
	load_api_key(url &string) !LoadedKey
	store_api_key(url &string, key ?string) !
	request_id(model &Model, has_tools bool) string
	beta_headers(model &Model) []string
	convert(input ConversionInput) !WireRequest
	stream(request WireRequest, url &string, key &string, beta_headers []string, extra_headers &[]Header, limiter_id &string) ![]Event
	map_events(events []Event, provider_name &string, provider_id &string) !Completion
}
pub struct UnavailableRuntime {}
pub fn (host &UnavailableRuntime) load_api_key(url &string) !LoadedKey { return error('credentials adapter unavailable') }
pub fn (host &UnavailableRuntime) store_api_key(url &string, key ?string) ! { return error('credentials adapter unavailable') }
pub fn (host &UnavailableRuntime) request_id(model &Model, has_tools bool) string { return model.id.clone() }
pub fn (host &UnavailableRuntime) beta_headers(model &Model) []string { return model.extra_beta_headers.clone() }
pub fn (host &UnavailableRuntime) convert(input ConversionInput) !WireRequest { return error('Anthropic conversion adapter unavailable') }
pub fn (host &UnavailableRuntime) stream(request WireRequest, url &string, key &string, beta_headers []string, extra_headers &[]Header, limiter_id &string) ![]Event { return error('Anthropic streaming adapter unavailable') }
pub fn (host &UnavailableRuntime) map_events(events []Event, provider_name &string, provider_id &string) !Completion { return error('Anthropic event mapper adapter unavailable') }
pub struct RuntimeStorage { host Runtime }
struct StateData { mut: settings Settings key string has_key bool }
pub struct StateCell { runtime arc.Arc[RuntimeStorage] mut: data shared StateData }
pub struct State implements IClone { owner arc.Arc[StateCell] }
pub struct Provider { provider_id string provider_name string state State runtime arc.Arc[RuntimeStorage] }
pub fn new_provider(id string, settings Settings, runtime Runtime) Provider {
	runtime_owner := arc.new(RuntimeStorage{host: runtime})
	return Provider{provider_id: id.clone(), provider_name: id, runtime: runtime_owner.clone(), state: State{owner: arc.new(StateCell{runtime: runtime_owner, data: StateData{settings: settings}})}}
}
pub fn (provider &Provider) available_models() []AvailableModel {
	cell := provider.state.owner.get()
	rlock cell.data { return cell.data.settings.available_models.clone() }
}
pub fn (provider &Provider) update_settings(settings Settings) {
	cell := provider.state.owner.get()
	lock cell.data {
		if cell.data.settings.url != settings.url { cell.data.key = ''; cell.data.has_key = false }
		cell.data.settings = settings
	}
}
pub fn (provider &Provider) create_language_model(available &AvailableModel) LanguageModel {
	model := available_model_to_anthropic_model(available)
	mut levels := []EffortLevel{}
	for effort in model.supported_effort_levels {
		name := match effort { .low { 'Low' } .medium { 'Medium' } .high { 'High' } .xhigh { 'XHigh' } .max { 'Max' } }
		levels << EffortLevel{name: name, value: effort.str(), is_default: effort == .high}
	}
	tools := available.capabilities.tools
	return LanguageModel{id: model.id.clone(), name: model.display_name.clone(), provider_id: provider.provider_id.clone(), provider_name: provider.provider_name.clone(),
		telemetry_id: 'anthropic/${model.id}', max_input_tokens: model.max_input_tokens, max_output_tokens: model.max_output_tokens,
		supports_tools: tools, supports_images: available.capabilities.images, supports_streaming_tools: tools,
		tool_choice_auto: tools, tool_choice_any: tools, tool_choice_none: true, supports_thinking: model.supports_thinking, effort_levels: levels}
}
pub struct Configuration { pub: model Model cache_mode CacheMode }
pub fn (provider &Provider) config(model &LanguageModel) !Configuration {
	for available in provider.available_models() {
		if available.name == model.id {
			return Configuration{model: available_model_to_anthropic_model(&available), cache_mode: if available.capabilities.prompt_caching { .legacy } else { .disabled }}
		}
	}
	return error('model ${model.id} is unavailable')
}
pub fn (provider &Provider) observable_entity() ?State { return provider.state.clone() }
pub fn (provider &Provider) id() string { return provider.provider_id.clone() }
pub fn (provider &Provider) name() string { return provider.provider_name.clone() }
pub fn (provider &Provider) icon() string { return 'AiAnthropicCompat' }
pub fn (provider &Provider) default_model() ?LanguageModel {
	models := provider.available_models()
	if models.len == 0 { return none }
	return provider.create_language_model(&models[0])
}
pub fn (provider &Provider) default_fast_model() ?LanguageModel { return none }
pub fn (provider &Provider) provided_models() []LanguageModel {
	mut output := []LanguageModel{}
	for model in provider.available_models() { output << provider.create_language_model(&model) }
	return output
}
pub fn (provider &Provider) is_authenticated() bool { cell := provider.state.owner.get(); rlock cell.data { return cell.data.has_key } }
pub struct KeyTask { state State key ?string load bool }
pub fn (provider &Provider) authenticate() KeyTask { return KeyTask{state: provider.state.clone(), load: true} }
pub fn (provider &Provider) set_api_key(key ?string) KeyTask { return KeyTask{state: provider.state.clone(), key: key} }
pub fn (task KeyTask) run() ! {
	cell := task.state.owner.get()
	mut url := ''
	rlock cell.data { if task.load && cell.data.has_key { return }; url = cell.data.settings.url.clone() }
	mut has_key := false
	mut key := ''
	if task.load {
		loaded := cell.runtime.get().host.load_api_key(&url)!
		has_key = loaded.key != none
		if value := loaded.key { key = value.clone() }
	} else {
		has_key = task.key != none
		if value := task.key { key = value.clone() }
		cell.runtime.get().host.store_api_key(&url, if has_key { ?string(key.clone()) } else { ?string(none) })!
	}
	lock cell.data { if cell.data.settings.url == url { cell.data.key = key; cell.data.has_key = has_key } }
	if task.load && !has_key { return error('CredentialsNotFound') }
}
pub struct SettingsView { pub: state State title string key_placeholder string }
pub fn (provider &Provider) settings_view() ?SettingsView { return SettingsView{state: provider.state.clone(), title: 'Anthropic', key_placeholder: api_key_placeholder} }
pub struct AnthropicTask { runtime arc.Arc[RuntimeStorage] provider_name string request WireRequest url string key string has_key bool beta_headers []string headers []Header limiter_id string }
pub fn (provider &Provider) stream_anthropic_request(config &Model, request WireRequest, limiter_id &string) AnthropicTask {
	cell := provider.state.owner.get()
	mut url := ''
	mut key := ''
	mut has_key := false
	mut headers := []Header{}
	rlock cell.data { url = cell.data.settings.url.clone(); key = cell.data.key.clone(); has_key = cell.data.has_key; headers = cell.data.settings.custom_headers.clone() }
	return AnthropicTask{runtime: provider.runtime.clone(), provider_name: provider.provider_name.clone(), request: request, url: url, key: key, has_key: has_key,
		beta_headers: provider.runtime.get().host.beta_headers(config), headers: headers, limiter_id: limiter_id.clone()}
}
pub fn (task AnthropicTask) run() ![]Event {
	if !task.has_key { return error('NoApiKey: ${task.provider_name}') }
	return task.runtime.get().host.stream(task.request, &task.url, &task.key, task.beta_headers, &task.headers, &task.limiter_id) or { return error('${task.provider_name}: ${err.msg()}') }
}
pub struct CompletionTask { runtime arc.Arc[RuntimeStorage] task ?AnthropicTask provider_id string provider_name string failure string }
pub fn (provider &Provider) stream_completion(model &LanguageModel, request Request) CompletionTask {
	configuration := provider.config(model) or { return CompletionTask{runtime: provider.runtime.clone(), failure: err.msg()} }
	config := configuration.model
	has_tools := request.tools.len > 0
	request_id := provider.runtime.get().host.request_id(&config, has_tools)
	mut wire := provider.runtime.get().host.convert(ConversionInput{request: request, request_id: request_id, temperature: config.default_temperature,
		max_output_tokens: config.max_output_tokens, mode: config.mode, cache_mode: configuration.cache_mode, provider_id: provider.provider_id.clone()}) or {
		return CompletionTask{runtime: provider.runtime.clone(), failure: err.msg()}
	}
	if !config.supports_speed { wire.speed = none }
	return CompletionTask{runtime: provider.runtime.clone(), task: provider.stream_anthropic_request(&config, wire, &model.id), provider_id: provider.provider_id.clone(), provider_name: provider.provider_name.clone()}
}
pub fn (task CompletionTask) run() !Completion {
	if task.failure.len > 0 { return error(task.failure) }
	pending := task.task or { return error('missing Anthropic request') }
	return task.runtime.get().host.map_events(pending.run()!, &task.provider_name, &task.provider_id)
}
