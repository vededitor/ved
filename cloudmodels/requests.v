// SPDX-License-Identifier: GPL-3.0-or-later
module cloudmodels

pub struct RequestTemplate implements IClone {
pub:
	method  string
	url     string
	headers []Header
	body    string
}

pub fn has_header(headers &[]Header, name &string) bool {
	for header in headers {
		if header.name.to_lower_ascii() == name.to_lower_ascii() { return true }
	}
	return false
}

pub fn needs_llm_token_refresh(response &HttpResponse) bool {
	return has_header(&response.headers, &expired_token_header) || has_header(&response.headers, &outdated_token_header)
}

fn send_authenticated(host &Host, template &RequestTemplate, token string) !HttpResponse {
	core := host.core.get()
	mut headers := template.headers.clone()
	headers << Header{ name: 'Authorization', value: 'Bearer ${token}' }
	request := HttpRequest{ method: template.method.clone(), url: template.url.clone(), headers: headers, body: template.body.clone() }
	core.api.validate_request(core.id, &request) or { return LlmRequestError{ kind: .build_request, detail: err.msg() } }
	return send(host, &request) or { return LlmRequestError{ kind: .send, detail: err.msg() } }
}

// BEGIN translated source comments L154-L157
// Send an authenticated request to the Zed LLM service. Retry once with a
// refreshed token when the server rejects the cached token or marks it expired.
// Return the raw response so callers can inspect headers and stream its body.
// END translated source comments
pub fn authenticated_llm_request(host &Host, auth_context AuthContext, template RequestTemplate) !HttpResponse {
	token := host.cached_token(&auth_context) or {
		if err is ClientApiError {
			return LlmRequestError{ kind: .token, token_error: copy_client_error(&err) }
		}
		return LlmRequestError{ kind: .token, token_error: ClientApiError{ kind: .invalid_response, detail: err.msg() } }
	}
	response := send_authenticated(host, &template, token)!
	if !needs_llm_token_refresh(&response) && response.status != 401 { return response }
	// Retry exactly once; the fresh response is returned even if it is rejected.
	core := host.core.get()
	message := 'LLM token rejected; refreshing and retrying request'
	core.api.log(core.id, &message)
	refreshed := host.refresh_token(&auth_context) or {
		if err is ClientApiError {
			return LlmRequestError{ kind: .token, token_error: copy_client_error(&err) }
		}
		return LlmRequestError{ kind: .token, token_error: ClientApiError{ kind: .invalid_response, detail: err.msg() } }
	}
	return send_authenticated(host, &template, refreshed)
}

pub fn perform_llm_completion(host &Host, context AuthContext, app_version Text, body CompletionBody) !PerformLlmCompletionResponse {
	return perform_llm_request('/completions', .request, host, context, app_version, body)
}

pub fn perform_llm_compaction(host &Host, context AuthContext, app_version Text, body CompletionBody) !PerformLlmCompletionResponse {
	return perform_llm_request('/completions/compact', .request, host, context, app_version, body)
}

pub fn perform_llm_request(path string, status_messages StatusMessages, host &Host, context AuthContext, app_version Text, body CompletionBody) !PerformLlmCompletionResponse {
	core := host.core.get()
	url := core.api.build_url(core.id, &path) or { return other_error(err.msg()) }
	host_name := if url.host.present { url.host.value.clone() } else { url.serialized.clone() }
	encoded := core.api.encode_body(core.id, &body) or {
		return CompletionError{ kind: .serialize_request, detail: err.msg() }
	}
	mut headers := [Header{ name: 'Content-Type', value: 'application/json' }]
	if app_version.present {
		headers << Header{ name: 'x-zed-version', value: app_version.value.clone() }
	}
	if status_messages == .request {
		headers << Header{ name: status_request_header, value: 'true' }
		headers << Header{ name: stream_end_request_header, value: 'true' }
	}
	template := RequestTemplate{ method: 'POST', url: url.serialized.clone(), headers: headers, body: encoded }
	response := authenticated_llm_request(host, context, template) or {
		if err is LlmRequestError {
			return copy_request_error(&err).into_completion_error(host_name, host)
		}
		return other_error(err.msg())
	}
	status := response.status
	if status >= 200 && status < 300 {
		includes := status_messages == .request && has_header(&response.headers, &status_response_header)
		return PerformLlmCompletionResponse{ response: response, includes_status_messages: includes }
	}
	if status == 402 { return payment_required_error(status) }
	error_body := read_body(&response) or { return CompletionError{ kind: .api_read_response, detail: err.msg() } }
	failure := ApiError{ status: status, body: error_body, headers: response.headers.clone() }
	return failure.into_completion_error(host)
}

fn valid_anthropic_effort(effort &Text) bool {
	return effort.present && effort.value in ['low', 'medium', 'high', 'xhigh', 'max']
}

fn valid_open_ai_effort(effort &Text) bool {
	return effort.present && effort.value in ['none', 'minimal', 'low', 'medium', 'high', 'xhigh',
		'max']
}

fn supports_none_reasoning(config &CloudModel) bool {
	for effort in config.supported_effort_levels { if effort.value == 'none' { return true } }
	return false
}

pub fn anthropic_request(host &Host, config &CloudModel, input LanguageModelRequest) !ProviderRequest {
	enable_thinking := input.thinking_allowed && config.supports_thinking
	mode := if enable_thinking && valid_anthropic_effort(&input.thinking_effort) {
		AnthropicModelMode{ kind: .adaptive_thinking }
	} else if enable_thinking {
		AnthropicModelMode{ kind: .thinking, budget_tokens: TokenBudget{ present: true, value: 4096 } }
	} else {
		AnthropicModelMode{}
	}
	options := ConversionOptions{
		protocol:                  .anthropic
		model:                     config.id.clone()
		provider_id:               'anthropic'
		temperature:               1.0
		max_output_tokens:         config.max_output_tokens
		mode:                      mode
		allows_per_message_effort: true
		automatic_prompt_cache:    true
	}
	core := host.core.get()
	mut result := core.api.convert_request(core.id, &input, &options)!
	if !config.supports_fast_mode { result.speed = Text{} }
	return result
}

pub fn open_ai_request(host &Host, config &CloudModel, input LanguageModelRequest) !ProviderRequest {
	enable_thinking := input.thinking_allowed && config.supports_thinking
	options := ConversionOptions{
		protocol:                       .open_ai_responses
		model:                          config.id.clone()
		provider_id:                    'openai'
		parallel_tool_calls:            config.supports_parallel_tool_calls
		supports_prompt_cache_key:      true
		supports_none_reasoning_effort: supports_none_reasoning(config)
	}
	core := host.core.get()
	mut result := core.api.convert_request(core.id, &input, &options)!
	if enable_thinking && valid_open_ai_effort(&input.thinking_effort) && input.thinking_effort.value != 'none' {
		result.reasoning = ReasoningConfig{ present: true, effort: input.thinking_effort.value.clone(), summary_auto: true }
	}
	return result
}

// BEGIN translated source comments L1188-L1189
// A thread retains effort across model switches. Gemini rejects levels that
// the new model does not accept, including every level for thinking-budget models.
// END translated source comments
fn google_request(host &Host, config &CloudModel, input LanguageModelRequest) !ProviderRequest {
	mut request := input
	// Effort survives model switches. Gemini rejects unsupported effort levels,
	// including all levels on models that accept a thinking budget instead.
	mut supported := false
	if request.thinking_effort.present {
		for level in config.supported_effort_levels {
			if level.value.to_lower_ascii() == request.thinking_effort.value.to_lower_ascii() {
				supported = true
				break
			}
		}
	}
	if !supported { request.thinking_effort = Text{} }
	options := ConversionOptions{
		protocol: .google
		model:    config.id.clone()
		mode:     if config.supports_thinking {
			AnthropicModelMode{ kind: .thinking }
		} else {
			AnthropicModelMode{}
		}
	}
	core := host.core.get()
	return core.api.convert_request(core.id, &request, &options)
}

fn x_ai_request(host &Host, config &CloudModel, request LanguageModelRequest) !ProviderRequest {
	options := ConversionOptions{
		protocol:                        .open_ai_chat
		model:                           config.id.clone()
		parallel_tool_calls:             config.supports_parallel_tool_calls
		supports_prompt_cache_key:       false
		max_completion_tokens_parameter: true
		interleaved_reasoning:           false
	}
	core := host.core.get()
	return core.api.convert_request(core.id, &request, &options)
}
