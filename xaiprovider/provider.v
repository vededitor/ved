// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/language_models/src/provider/x_ai.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module xaiprovider

import os
import sync.arc

pub const provider_id = 'x_ai'
pub const provider_name = 'xAI'
pub const api_key_env_var_name = 'XAI_API_KEY'
pub const default_api_url = 'https://api.x.ai/v1'
pub enum ModelKind { grok43 grok45 grok46 grok47 grok420_reasoning grok420_non_reasoning other custom }
pub enum ReasoningEffort { none minimal low medium high xhigh max }
pub struct Header implements IClone { pub: name string value string }
pub struct AvailableModel implements IClone {
pub:
	name string
	display_name ?string
	max_tokens u64
	max_output_tokens ?u64
	max_completion_tokens ?u64
	supports_images bool
	supports_tools bool
	parallel_tool_calls bool
}
pub struct XAiSettings implements IClone {
pub:
	api_url string
	available_models []AvailableModel
	custom_headers []Header
}
pub struct Model implements IClone {
pub:
	kind ModelKind
	id string
	display_name string
	max_tokens u64
	max_output_tokens ?u64
	max_completion_tokens ?u64
	supports_images bool
	supports_tools bool
	parallel_tool_calls bool
	prompt_cache_key bool
}
pub struct EffortLevel { pub: name string value string is_default bool supports_disabling_thinking ?bool }
pub struct LanguageModel {
pub:
	id string
	name string
	provider_id string
	provider_name string
	telemetry_id string
	max_tokens u64
	max_output_tokens ?u64
	supports_tools bool
	supports_images bool
	supports_streaming_tools bool
	tool_choice_auto bool
	tool_choice_any bool
	tool_choice_none bool
	preserve_request_prefix bool
	supports_thinking bool
	effort_levels []EffortLevel
	supports_split_token_display bool
}
pub struct Request { pub: text string thinking_allowed bool thinking_effort ?string }
pub struct ChatRequest {
pub:
	request Request
	model string
	parallel_tool_calls bool
	prompt_cache_key bool
	max_tokens ?u64
	max_tokens_parameter string
	reasoning_effort ?ReasoningEffort
	extra_flag bool
}
pub struct ResponseEvent { pub: text string }
pub struct Completion { pub: events []string }
pub struct LoadedKey { pub: key ?string }
pub interface Runtime {
	load_api_key(url &string) !LoadedKey
	store_api_key(url &string, key ?string) !
	convert(request ChatRequest) !ChatRequest
	stream(request ChatRequest, url &string, key &string, headers &[]Header, limiter_id &string) ![]ResponseEvent
	map_events(events []ResponseEvent) !Completion
}
pub struct UnavailableRuntime {}
pub fn (host &UnavailableRuntime) load_api_key(url &string) !LoadedKey { return error('credentials adapter unavailable') }
pub fn (host &UnavailableRuntime) store_api_key(url &string, key ?string) ! { return error('credentials adapter unavailable') }
pub fn (host &UnavailableRuntime) convert(request ChatRequest) !ChatRequest { return error('OpenAI request conversion adapter unavailable') }
pub fn (host &UnavailableRuntime) stream(request ChatRequest, url &string, key &string, headers &[]Header, limiter_id &string) ![]ResponseEvent { return error('xAI streaming adapter unavailable') }
pub fn (host &UnavailableRuntime) map_events(events []ResponseEvent) !Completion { return error('completion event mapper adapter unavailable') }
pub struct RuntimeStorage { host Runtime }
struct KeyData { mut: api_url string key string has_key bool from_env bool loaded bool }
pub struct StateCell { runtime arc.Arc[RuntimeStorage] mut: data shared KeyData }
pub struct State implements IClone { owner arc.Arc[StateCell] }
pub fn (state &State) is_authenticated() bool { cell := state.owner.get(); rlock cell.data { return cell.data.has_key } }
pub struct KeyTask { state State url string key ?string load bool }
pub fn (state &State) set_api_key(api_key ?string, api_url &string) KeyTask { return KeyTask{state: state.clone(), url: api_url.clone(), key: api_key} }
pub fn (state &State) authenticate(api_url &string) KeyTask { return KeyTask{state: state.clone(), url: api_url.clone(), load: true} }
pub fn (task KeyTask) run() ! {
	cell := task.state.owner.get()
	if task.load {
		rlock cell.data { if cell.data.has_key && cell.data.api_url == task.url { return } }
		loaded := cell.runtime.get().host.load_api_key(&task.url)!
 has_key := loaded.key != none
 key := if value := loaded.key { value.clone() } else { '' }
		lock cell.data {
			if cell.data.api_url != task.url { return error('provider API URL changed') }
			cell.data.key = key.clone()
			cell.data.has_key = has_key
			cell.data.loaded = true
		}
		if !has_key { return error('CredentialsNotFound') }
	} else {
		has_key := task.key != none
 key := if value := task.key { value.clone() } else { '' }
 value := if has_key { ?string(key.clone()) } else { ?string(none) }
 cell.runtime.get().host.store_api_key(&task.url, value)!
		lock cell.data {
			if cell.data.api_url != task.url { return error('provider API URL changed') }
			cell.data.key = key.clone()
			cell.data.has_key = has_key
			cell.data.from_env = false
			cell.data.loaded = true
		}
	}
}
pub struct Provider {
	state State
	runtime arc.Arc[RuntimeStorage]
	builtins []Model
	default_id string
	fast_id string
mut:
	configuration XAiSettings
}
pub fn new_provider(runtime Runtime, configuration XAiSettings, builtins []Model, default_id string, fast_id string) Provider {
	runtime_owner := arc.new(RuntimeStorage{host: runtime})
	url := api_url(&configuration)
	environment_key := os.getenv_opt(api_key_env_var_name)
	data := KeyData{api_url: url, key: if value := environment_key { value.clone() } else { '' }, has_key: environment_key != none, from_env: environment_key != none}
	state := State{owner: arc.new(StateCell{runtime: runtime_owner.clone(), data: data})}
	return Provider{runtime: runtime_owner, state: state, configuration: configuration, builtins: builtins, default_id: default_id, fast_id: fast_id}
}

pub fn builtin_models() []Model {
 return [
  Model{kind: .grok43, id: 'grok-4.3', display_name: 'Grok 4.3', max_tokens: 1000000, max_output_tokens: 64000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
  Model{kind: .grok45, id: 'grok-4.5', display_name: 'Grok 4.5', max_tokens: 500000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
  Model{kind: .grok46, id: 'grok-4.6', display_name: 'Grok 4.6', max_tokens: 500000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
  Model{kind: .grok47, id: 'grok-4.7', display_name: 'Grok 4.7', max_tokens: 500000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
  Model{kind: .grok420_reasoning, id: 'grok-4.20-0309-reasoning', display_name: 'Grok 4.20 Reasoning', max_tokens: 2000000, max_output_tokens: 64000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
  Model{kind: .grok420_non_reasoning, id: 'grok-4.20-0309-non-reasoning', display_name: 'Grok 4.20 (Non-Reasoning)', max_tokens: 2000000, max_output_tokens: 64000, supports_images: true, supports_tools: true, parallel_tool_calls: true},
 ]
}
pub fn new_default_provider(runtime Runtime, configuration XAiSettings) Provider {
 return new_provider(runtime, configuration, builtin_models(), 'grok-4.7', 'grok-4.3')
}

pub fn settings(provider &Provider) XAiSettings { return provider.configuration.clone() }
pub fn api_url(settings &XAiSettings) string { return if settings.api_url.len == 0 { default_api_url } else { settings.api_url.clone() } }
pub fn (mut provider Provider) handle_settings_change(configuration XAiSettings) KeyTask {
	url := api_url(&configuration)
	cell := provider.state.owner.get()
	lock cell.data {
		if cell.data.api_url != url {
			cell.data.api_url = url.clone()
			if !cell.data.from_env { cell.data.key = ''; cell.data.has_key = false; cell.data.loaded = false }
		}
	}
	provider.configuration = configuration
	return provider.state.authenticate(&url)
}
pub fn (provider &Provider) x_ai_models() []Model {
	mut models := map[string]Model{}
	for model in provider.builtins { if model.kind != .custom { models[model.id] = model.clone() } }
	for model in provider.configuration.available_models {
		models[model.name] = Model{kind: .custom, id: model.name.clone(), display_name: if name := model.display_name { name.clone() } else { model.name.clone() },
			max_tokens: model.max_tokens, max_output_tokens: model.max_output_tokens, max_completion_tokens: model.max_completion_tokens,
			supports_images: model.supports_images, supports_tools: model.supports_tools, parallel_tool_calls: model.parallel_tool_calls}
	}
	mut keys := models.keys()
	keys.sort()
	mut ordered := []Model{}
	for key in keys { ordered << models[key].clone() }
	return ordered
}
pub fn (provider &Provider) config(model &LanguageModel) !Model {
	for config in provider.x_ai_models() { if config.id == model.id { return config.clone() } }
	return error('model ${model.id} is unavailable')
}
pub fn (provider &Provider) observable_entity() ?State { return provider.state.clone() }
pub fn (provider &Provider) id() string { return provider_id }
pub fn (provider &Provider) name() string { return provider_name }
pub fn (provider &Provider) icon() string { return 'AiXAi' }
pub fn (provider &Provider) default_model() ?LanguageModel {
	for model in provider.x_ai_models() { if model.id == provider.default_id { return language_model(&model) } }
	return none
}
pub fn (provider &Provider) default_fast_model() ?LanguageModel {
	for model in provider.x_ai_models() { if model.id == provider.fast_id { return language_model(&model) } }
	return none
}
pub fn (provider &Provider) provided_models() []LanguageModel {
	mut models := []LanguageModel{}
	for model in provider.x_ai_models() { models << language_model(&model) }
	return models
}
pub fn (provider &Provider) is_authenticated() bool { return provider.state.is_authenticated() }
pub fn (provider &Provider) authenticate() KeyTask { url := api_url(&provider.configuration); return provider.state.authenticate(&url) }
pub struct SettingsView { pub: has_key bool from_env bool env_var_name string url string }
pub fn (provider &Provider) settings_view() ?SettingsView {
	cell := provider.state.owner.get()
	rlock cell.data { return SettingsView{has_key: cell.data.has_key, from_env: cell.data.from_env, env_var_name: api_key_env_var_name, url: 'https://console.x.ai/team/default/api-keys'} }
}
pub fn (provider &Provider) set_api_key(key ?string) KeyTask { url := api_url(&provider.configuration); return provider.state.set_api_key(key, &url) }
pub struct ChatTask { runtime arc.Arc[RuntimeStorage] request ChatRequest url string key string has_key bool headers []Header limiter_id string }
pub fn (provider &Provider) stream_chat_completion(limiter_id &string, request ChatRequest) ChatTask {
	url := api_url(&provider.configuration)
	cell := provider.state.owner.get()
	mut key := ''
	mut has_key := false
	rlock cell.data { if cell.data.api_url == url { key = cell.data.key.clone(); has_key = cell.data.has_key } }
	return ChatTask{runtime: provider.runtime.clone(), request: request, url: url, key: key, has_key: has_key, headers: provider.configuration.custom_headers.clone(), limiter_id: limiter_id.clone()}
}
pub fn (task ChatTask) run() ![]ResponseEvent {
	if !task.has_key { return error('NoApiKey: xAI') }
	return task.runtime.get().host.stream(task.request, &task.url, &task.key, &task.headers, &task.limiter_id)
}
pub struct CompletionTask { runtime arc.Arc[RuntimeStorage] chat ?ChatTask failure string }
pub fn (provider &Provider) stream_completion(model &LanguageModel, request Request) CompletionTask {
	config := provider.config(model) or { return CompletionTask{runtime: provider.runtime.clone(), failure: err.msg()} }
	effort := reasoning_effort_for_request(&request, &config)
	chat_request := provider.runtime.get().host.convert(ChatRequest{request: request, model: config.id.clone(), parallel_tool_calls: config.parallel_tool_calls,
		prompt_cache_key: config.prompt_cache_key, max_tokens: config.max_output_tokens, max_tokens_parameter: 'MaxCompletionTokens', reasoning_effort: effort}) or {
		return CompletionTask{runtime: provider.runtime.clone(), failure: err.msg()}
	}
	return CompletionTask{runtime: provider.runtime.clone(), chat: provider.stream_chat_completion(&model.id, chat_request)}
}
pub fn (task CompletionTask) run() !Completion {
	if task.failure.len > 0 { return error(task.failure) }
	chat := task.chat or { return error('missing completion request') }
	return task.runtime.get().host.map_events(chat.run()!)
}
pub fn x_ai_reasoning_efforts(model &Model) []ReasoningEffort {
	return match model.kind {
		.grok43 { [.none, .low, .medium, .high] }
		.grok45 { [.low, .medium, .high] }
		.grok46, .grok47 { [.low, .medium, .high, .xhigh] }
		else { []ReasoningEffort{} }
	}
}
pub fn default_thinking_reasoning_effort(model &Model) ?ReasoningEffort {
	return match model.kind { .grok43 { ?ReasoningEffort(.low) } .grok45, .grok46, .grok47 { ?ReasoningEffort(.high) } else { none } }
}
pub fn reasoning_effort_for_request(request &Request, model &Model) ?ReasoningEffort {
	supported := x_ai_reasoning_efforts(model)
	if supported.len == 0 { return none }
	if request.thinking_allowed {
		if text := request.thinking_effort {
			for effort in supported { if effort != .none && effort.str() == text { return effort } }
		}
		return default_thinking_reasoning_effort(model)
	}
	if ReasoningEffort.none in supported { return .none }
	return none
}
pub fn supported_thinking_effort_levels(model &Model) []EffortLevel {
	default_effort := default_thinking_reasoning_effort(model)
	mut levels := []EffortLevel{}
	for effort in x_ai_reasoning_efforts(model) {
		if effort in [.none, .max] { continue } // Not supported by any xAI models
		name := match effort { .minimal { 'Minimal' } .low { 'Low' } .medium { 'Medium' } .high { 'High' } .xhigh { 'Extra High' } else { '' } }
		levels << EffortLevel{name: name, value: effort.str(), is_default: default_effort == ?ReasoningEffort(effort)}
	}
	return levels
}
pub fn language_model(model &Model) LanguageModel {
	return LanguageModel{id: model.id.clone(), name: model.display_name.clone(), provider_id: provider_id, provider_name: provider_name,
		telemetry_id: 'x_ai/${model.id}', max_tokens: model.max_tokens, max_output_tokens: model.max_output_tokens,
		supports_tools: model.supports_tools, supports_images: model.supports_images, supports_streaming_tools: true,
		tool_choice_auto: true, tool_choice_any: true, tool_choice_none: true, preserve_request_prefix: true,
		supports_thinking: x_ai_reasoning_efforts(model).len > 0, effort_levels: supported_thinking_effort_levels(model), supports_split_token_display: true}
}
