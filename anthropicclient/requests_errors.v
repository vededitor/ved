module anthropicclient

pub fn is_false(value &bool) bool { return !*value }

pub fn (request Request) into_count_tokens_request() CountTokensRequest {
	// The source consumes its request. Borrow its fields while constructing
	// independent output owners to avoid optional-field smartcast aliases.
	input := &request
	return CountTokensRequest{ model: input.model.clone(), messages: input.messages.clone(), tools: input.tools.clone(), tool_choice: owned_option(input.tool_choice), system: owned_option(input.system), thinking: owned_option(input.thinking), context_management: owned_option(input.context_management) }
}

pub fn (request Request) into_compact_request() Request {
	mut result := request
	result.tool_choice = if result.tools.len > 0 {
		?ToolChoice(ToolChoice{ kind: .none })
	} else {
		none
	}
	if result.messages.len > 0 && result.messages.last().role == .assistant {
		result.messages << Message{ role: .user, content: [RequestContent{ kind: .text, text: 'Compact the conversation so far.'.to_owned() }] }
	}
	result.context_management = ContextManagement{ edits: [ContextManagementEdit{ trigger: CompactionTrigger{ value: min_compaction_trigger_tokens }, pause_after_compaction: true }] }
	return result
}

pub fn (value &ApiError) code() ?ApiErrorCode {
	return match value.error_type {
		'invalid_request_error' { ?ApiErrorCode(.invalid_request_error) }
		'authentication_error' { ?ApiErrorCode(.authentication_error) }
		'billing_error' { ?ApiErrorCode(.billing_error) }
		'permission_error' { ?ApiErrorCode(.permission_error) }
		'not_found_error' { ?ApiErrorCode(.not_found_error) }
		'conflict_error' { ?ApiErrorCode(.conflict_error) }
		'request_too_large' { ?ApiErrorCode(.request_too_large) }
		'rate_limit_error' { ?ApiErrorCode(.rate_limit_error) }
		'timeout_error' { ?ApiErrorCode(.timeout_error) }
		'api_error' { ?ApiErrorCode(.api_error) }
		'overloaded_error' { ?ApiErrorCode(.overloaded_error) }
		else { none }
	}
}

pub fn (value &ApiError) match_window_exceeded() ?u64 {
	if value.code() != ?ApiErrorCode(.invalid_request_error) { return none }
	return parse_prompt_too_long(&value.message)
}

pub fn parse_prompt_too_long(message &string) ?u64 {
	prefix := 'prompt is too long: '
	if !message.starts_with(prefix) { return none }
	suffix := &message[prefix.len..]
	end := suffix.index(' tokens') or { return none }
	return rust_unsigned(&suffix[..end]) or { return none }
}

pub fn speed_from_core(speed CoreSpeed) Speed {
	return if speed == .fast { .fast } else { .standard }
}

pub fn completion_error_from(value AnthropicError) CompletionError {
	return completion_error_from_anthropic(value, 'Anthropic')
}

pub fn completion_error_from_api(value ApiError) CompletionError {
	return completion_error_from_anthropic_api(value, 'Anthropic')
}

pub fn completion_error_from_anthropic(value AnthropicError, provider string) CompletionError {
	input := &value
	match input.kind {
		.api_error {
			return completion_error_from_anthropic_api_with_status(input.api_error.clone(), provider, owned_option(input.status))
		}
		.rate_limit {
			return CompletionError{ kind: .provider_response, provider: provider.clone(), status: owned_option(input.status), message: "${provider}'s API rate limit exceeded", retry_after: owned_option(input.retry_after), category: .rate_limit }
		}
		.server_overloaded {
			return CompletionError{ kind: .provider_response, provider: provider.clone(), status: owned_option(input.status), message: "${provider}'s API servers are overloaded right now", retry_after: owned_option(input.retry_after), category: .overloaded }
		}
		else {
			kind := match input.kind {
				.serialize_request { CompletionErrorKind.serialize_request }
				.build_request_body { .build_request_body }
				.http_send { .http_send }
				.deserialize_response { .deserialize_response }
				.read_response { .api_read_response_error }
				else { .http_status }
			}
			return CompletionError{ kind: kind, provider: provider, host: input.host.clone(), message: input.message.clone(), status: owned_option(input.status) }
		}
	}
}

pub fn completion_error_from_anthropic_api(value ApiError, provider string) CompletionError {
	return completion_error_from_anthropic_api_with_status(value, provider, none)
}

pub fn completion_error_from_anthropic_api_with_status(value ApiError, provider string, status ?int) CompletionError {
	input := &value
	mut category := ProviderErrorCategory.other
	mut tokens := ?u64(none)
	if code := input.code() {
		category = match code {
			.invalid_request_error {
				if count := parse_prompt_too_long(&input.message) {
					tokens = count
					ProviderErrorCategory.prompt_too_large
				} else if input.message.starts_with('Your credit balance is too low to access the Anthropic API.') {
					ProviderErrorCategory.payment_required
				} else {
					ProviderErrorCategory.invalid_request
				}
			}
			.authentication_error { .authentication }
			.billing_error { .payment_required }
			.permission_error { .permission }
			.not_found_error { .endpoint_not_found }
			.conflict_error { .conflict }
			.request_too_large {
				tokens = parse_prompt_too_long(&input.message)
				ProviderErrorCategory.prompt_too_large
			}
			.rate_limit_error { .rate_limit }
			.timeout_error { .timeout }
			.api_error { .internal_server }
			.overloaded_error { .overloaded }
		}
	}
	return CompletionError{ kind: .provider_response, provider: provider, status: status, api_code: input.error_type.clone(), message: input.message.clone(), category: category, tokens: tokens }
}
