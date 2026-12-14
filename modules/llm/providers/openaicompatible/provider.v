// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompatible

import modules.llm.providers.openaicompletion as completion
import sync.arc

pub struct OpenAiCompatibleLanguageModelProvider {
	provider_id arc.Arc[string]
	provider_name arc.Arc[string]
	http_client arc.Arc[Resource]
	state StateHandle
	request_limiters arc.Arc[Resource]
}
pub fn new_provider(id arc.Arc[string], http_client arc.Arc[Resource], credentials_provider arc.Arc[Resource], mut host Host) OpenAiCompatibleLanguageModelProvider {
	// The state factory looks up AllLanguageModelSettings.openai_compatible by
	// the shared identifier, preserving the source's settings lookup closure.
	state := host.new_api_state(id.clone(), credentials_provider)
	return OpenAiCompatibleLanguageModelProvider{ provider_id: id.clone(), provider_name: id,
		http_client: http_client, state: state, request_limiters: host.new_limiter_registry() }
}
/// Every model this provider offers, in settings order.
pub fn (provider &OpenAiCompatibleLanguageModelProvider) available_models(mut host Host) ModelCatalog {
	return ModelCatalog{ owner: host.state_snapshot(&provider.state) }
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) language_model(model &AvailableModel) LanguageModel {
	return LanguageModel{
		id: model.name.clone()
		name: if value := model.display_name { value.clone() } else { model.name.clone() }
		provider_id: provider.provider_id.clone()
		provider_name: provider.provider_name.clone()
		telemetry_id: 'openai/${model.name}'
		max_token_count: model.max_tokens
		max_output_tokens: model.max_output_tokens
		supports_tools: model.capabilities.tools
		supports_images: model.capabilities.images
		tool_choice_auto: model.capabilities.tools
		tool_choice_any: model.capabilities.tools
		tool_choice_none: true
		prompt_compaction_strategy: .rebuild_prompt
		supports_streaming_tools: true
		supports_thinking: default_thinking_reasoning_effort(model) != none
		supported_effort_levels: supported_thinking_effort_levels(model)
		supports_split_token_display: true
	}
}
/// The current configuration of model, if this provider still offers it.
pub fn (provider &OpenAiCompatibleLanguageModelProvider) config(model &LanguageModel, mut host Host) !AvailableModel {
	catalog := provider.available_models(mut host)
	for available in *catalog.models() { if available.name == model.id { return available.clone() } }
	return CompletionError{ kind: .model_unavailable, provider: model.provider_name.get().clone(), model: model.id.clone() }
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) observable_entity() ?StateHandle { return provider.state.clone() }
pub fn (provider &OpenAiCompatibleLanguageModelProvider) id() arc.Arc[string] { return provider.provider_id.clone() }
pub fn (provider &OpenAiCompatibleLanguageModelProvider) name() arc.Arc[string] { return provider.provider_name.clone() }
pub fn (_ &OpenAiCompatibleLanguageModelProvider) icon() string { return 'AiOpenAiCompat' }
pub fn (provider &OpenAiCompatibleLanguageModelProvider) default_model(mut host Host) ?LanguageModel {
	catalog := provider.available_models(mut host)
	models := catalog.models()
	if models.len == 0 { return none }
	return provider.language_model(&(*models)[0])
}
pub fn (_ &OpenAiCompatibleLanguageModelProvider) default_fast_model() ?LanguageModel { return none }
pub fn (provider &OpenAiCompatibleLanguageModelProvider) provided_models(mut host Host) []LanguageModel {
	catalog := provider.available_models(mut host)
	mut result := []LanguageModel{}
	for model in *catalog.models() { result << provider.language_model(&model) }
	return result
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) is_authenticated(mut host Host) bool {
	return host.state_snapshot(&provider.state).get().authenticated
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) authenticate(mut host Host) ApiTask { return host.authenticate(&provider.state) }
pub fn (provider &OpenAiCompatibleLanguageModelProvider) settings_view() ?SettingsPage {
	return SettingsPage{ state: provider.state.clone(), provider_label: 'OpenAI', key_placeholder: api_key_placeholder }
}
pub fn (provider &OpenAiCompatibleLanguageModelProvider) set_api_key(api_key ?string, mut host Host) ApiTask { return host.set_api_key(&provider.state, api_key) }

pub fn default_thinking_reasoning_effort(model &AvailableModel) ?completion.ReasoningEffort {
	if effort := model.reasoning_effort { if effort != .none { return effort } }
	return none
}
pub fn supported_thinking_effort_levels(model &AvailableModel) []EffortLevel {
	default_effort := default_thinking_reasoning_effort(model) or { return []EffortLevel{} }
	mut result := []EffortLevel{}
	for effort in [completion.ReasoningEffort.minimal, .low, .medium, .high, .xhigh, .max] {
		label := match effort { .minimal { 'Minimal' } .low { 'Low' } .medium { 'Medium' } .high { 'High' } .xhigh { 'Extra High' } .max { 'Max' } .none { 'None' } }
		result << EffortLevel{ name: label, value: effort.str(), is_default: effort == default_effort }
	}
	return result
}
pub fn selected_thinking_reasoning_effort(request &completion.LanguageModelRequest) ?completion.ReasoningEffort {
	if text := request.thinking_effort {
		return match text {
			'minimal' { completion.ReasoningEffort.minimal }
			'low' { completion.ReasoningEffort.low }
			'medium' { completion.ReasoningEffort.medium }
			'high' { completion.ReasoningEffort.high }
			'xhigh' { completion.ReasoningEffort.xhigh }
			'max' { completion.ReasoningEffort.max }
			else { none }
		}
	}
	return none
}
pub fn chat_completion_max_tokens_parameter(model &AvailableModel) completion.ChatCompletionMaxTokensParameter {
	return if model.capabilities.max_tokens_parameter { .max_tokens } else { .max_completion_tokens }
}
pub fn supports_none_reasoning_effort(model &AvailableModel) bool { return model.reasoning_effort != none }
pub fn chat_completion_reasoning_effort(request &completion.LanguageModelRequest, model &AvailableModel) ?completion.ReasoningEffort {
	if model.reasoning_effort == ?completion.ReasoningEffort(.none) { return completion.ReasoningEffort.none }
	if request.thinking_allowed {
		if selected := selected_thinking_reasoning_effort(request) { return selected }
		return default_thinking_reasoning_effort(model)
	}
	if supports_none_reasoning_effort(model) { return completion.ReasoningEffort.none }
	return none
}
// The imported first-400 request module is intentionally unchanged. Its fields
// are immutable. Clone retained owning fields through this typed boundary, then
// release the consumed original; this avoids partial-owner reconstruction in V.
pub fn disable_response_thinking_for_none_effort(request completion.LanguageModelRequest, model &AvailableModel) completion.LanguageModelRequest {
 if model.reasoning_effort == ?completion.ReasoningEffort(.none) {
  return adjust_request(request, false, true)
 }
 return request
}
fn adjust_request(request completion.LanguageModelRequest, clear_speed bool, clear_thinking bool) completion.LanguageModelRequest {
 return rebuild_request(&request, clear_speed, clear_thinking)
}
fn rebuild_request(request &completion.LanguageModelRequest, clear_speed bool, clear_thinking bool) completion.LanguageModelRequest {
 return completion.LanguageModelRequest{
  thread_id: if value := request.thread_id { value.clone() } else { none }
  prompt_cache_key: if value := request.prompt_cache_key { value.clone() } else { none }
  prompt_id: if value := request.prompt_id { value.clone() } else { none }
  intent: if value := request.intent { value.clone() } else { none }
  messages: request.messages.clone()
  tools: request.tools.clone()
  tool_choice: request.tool_choice
  stop: request.stop.clone()
  temperature: request.temperature
  thinking_allowed: if clear_thinking { false } else { request.thinking_allowed }
  thinking_effort: if clear_thinking { none } else { if value := request.thinking_effort { value.clone() } else { none } }
  speed: if clear_speed { none } else { request.speed }
  compact_at_tokens: request.compact_at_tokens
  max_output_tokens: request.max_output_tokens
 }
}
