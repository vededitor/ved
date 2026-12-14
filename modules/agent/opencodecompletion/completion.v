// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/opencode/src/completion.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb (top1000 rank 870).
module opencodecompletion

// Completion dispatch for OpenCode's advertised API protocols.
// Callers supply credentials, provider identity, and transport configuration,
// keeping application settings and UI dependencies outside this module.

/// Transport and identity for a completion, independent of application settings.
pub struct CompletionConfig {
pub:
	model DiscoveredModel
	api_url string
	api_key string
	provider_id string
	provider_name string
	custom_headers []Header
}

// Snapshot the source's borrowed config at the attachment boundary. Current V
// accepts some escaping borrowed aggregate fields, so an owned snapshot keeps
// every model/key/header alive independently of the constructor's caller.
pub fn new_config(model &DiscoveredModel, api_url &string, api_key &string, provider_id string, provider_name string, custom_headers &[]Header) CompletionConfig {
	return CompletionConfig{model: model.clone(), api_url: api_url.clone(), api_key: api_key.clone(), provider_id: provider_id, provider_name: provider_name, custom_headers: custom_headers.clone()}
}

/// Converts a request and streams it using the model's advertised protocol.
/// Errors retain provider details for the caller's presentation and retry policy.
pub fn stream_completion(client &HttpClient, config CompletionConfig, incoming LanguageModelRequest, services &CompletionServices) !CompletionStream {
	model := &config.model.model
	api_url := config.api_url.trim_right('/')
	mut request := incoming
	match model.protocol {
		.anthropic {
			mode := if config.model.supports_thinking && request.thinking_allowed { ModelMode.adaptive_thinking } else { ModelMode.default_mode }
			options := ConversionOptions{protocol: .anthropic, model_id: model.id.clone(), default_temperature: 1.0,
				max_output_tokens: model.max_output_tokens or { u64(8192) }, mode: mode, thinking_types: none,
				allows_per_message_effort: false, cache_mode: .automatic, compaction_state_owner: config.provider_id.clone()}
			mut wire := services.convert(request, options)!
			// OpenCode's Anthropic endpoint rejects the thinking-binding beta option.
			if thinking := wire.thinking {
				if thinking.mode == .adaptive_thinking {
					wire.thinking = Thinking{mode: thinking.mode, budget_tokens: thinking.budget_tokens,
						block_binding: none, extra: thinking.extra.clone()}
				}
			}
			transport := TransportConfig{protocol: .anthropic, api_url: api_url.clone(), api_key: config.api_key.clone(),
				custom_headers: config.custom_headers.clone(), beta_option: none}
			raw := services.stream(client, transport, wire)!
			return services.map_stream(raw, MapperConfig{kind: .anthropic, provider_name: config.provider_name.clone(), provider_id: config.provider_id.clone()})!
		}
		.open_ai_chat {
			effort := if request.thinking_allowed {
				if value := request.thinking_effort { services.normalize_reasoning_effort(&value) } else { none }
			} else { none }
			options := ConversionOptions{protocol: .open_ai_chat, model_id: model.id.clone(), supports_parallel_tool_calls: true,
				supports_prompt_cache_key: false, max_output_tokens: model.max_output_tokens,
				max_tokens_parameter: .max_completion_tokens, reasoning_effort: effort, interleaved_reasoning: model.interleaved_reasoning}
			mut wire := services.convert(request, options)!
			prepare_deepseek_reasoning_content(mut wire, model.interleaved_reasoning)
			transport := TransportConfig{protocol: .open_ai_chat, api_url: '${api_url}/v1', api_key: config.api_key.clone(),
				provider_name: config.provider_name.clone(), custom_headers: config.custom_headers.clone()}
			raw := services.stream(client, transport, wire)!
			return services.map_stream(raw, MapperConfig{kind: .chat_completion})!
		}
		.open_ai_responses {
			supports_none := if levels := model.supported_reasoning_effort_levels { ReasoningEffort.none in levels } else { false }
			options := ConversionOptions{protocol: .open_ai_responses, model_id: model.id.clone(), supports_parallel_tool_calls: true,
				supports_prompt_cache_key: false, max_output_tokens: model.max_output_tokens, default_reasoning_effort: none,
				supports_none_reasoning_effort: supports_none, compaction_state_owner: config.provider_id.clone()}
			wire := services.convert(request, options)!
			transport := TransportConfig{protocol: .open_ai_responses, api_url: '${api_url}/v1', api_key: config.api_key.clone(),
				provider_name: config.provider_name.clone(), custom_headers: config.custom_headers.clone()}
			raw := services.stream(client, transport, wire)!
			return services.map_stream(raw, MapperConfig{kind: .open_ai_response, provider_id: config.provider_id.clone()})!
		}
		.google {
			if request.max_output_tokens != none { request.max_output_tokens = request.effective_max_output_tokens(model.max_output_tokens) }
			mode := if config.model.supports_thinking && request.thinking_allowed { ModelMode.thinking } else { ModelMode.default_mode }
			options := ConversionOptions{protocol: .google, model_id: model.id.clone(), mode: mode, budget_tokens: none}
			wire := services.convert(request, options)!
			transport := TransportConfig{protocol: .google, api_url: api_url.clone(), api_key: config.api_key.clone(),
				custom_headers: config.custom_headers.clone()}
			raw := services.stream(client, transport, wire)!
			return services.map_stream(raw, MapperConfig{kind: .google})!
		}
	}
}

/// Keeps DeepSeek's required reasoning field on every assistant message.
/// Empty reasoning is not retained in conversation history, but DeepSeek still
/// requires the field when replaying an assistant tool call.
pub fn prepare_deepseek_reasoning_content(mut request WireRequest, interleaved_reasoning bool) {
	if !interleaved_reasoning || !request.model.starts_with('deepseek-') { return }
	for mut message in request.messages {
		if message.role == .assistant && message.reasoning_content == none {
			message.reasoning_content = ''.to_owned()
		}
	}
}
