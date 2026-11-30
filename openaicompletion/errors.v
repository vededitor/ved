// SPDX-License-Identifier: GPL-3.0-or-later
module openaicompletion

pub struct ProviderErrorClassification {
pub:
	kind   ErrorCategory
	tokens ?u64
}

pub fn response_failure_message(response &ResponseSummary) string {
	if problem := owned_optional(response.error_value) {
		return response_error_message(&problem)
	}
	if status := owned_optional(response.status) {
		return 'response.${status}'
	}
	return 'response.failed'
}

pub fn completion_error_from_response_error(problem &ResponseError, provider string) CompletionError {
	problem_code := if retained := owned_optional(problem.code) {
		?string(retained.clone())
	} else {
		none
	}
	problem_type := if retained := owned_optional(problem.error_type) {
		?string(retained.clone())
	} else {
		none
	}
	category := response_error_category(&problem_code, &problem_type, none, &problem.message)
	code := if value := owned_optional(problem.code) {
		?string(value.clone())
	} else {
		(if retained := owned_optional(problem.error_type) {
			?string(retained.clone())
		} else {
			none
		})
	}
	return CompletionError{
		provider_rejection: true
		provider:           provider
		code:               code
		message:            problem.message.clone()
		category:           category.kind
		prompt_tokens:      category.tokens
	}
}

pub fn response_error_category(code ?&string, error_type ?&string, status ?int, message &string) ProviderErrorClassification {
	if value := code {
		if kind := response_error_category_from_discriminator(value) {
			return ProviderErrorClassification{ kind: kind }
		}
	}
	if value := error_type {
		if kind := response_error_category_from_discriminator(value) {
			return ProviderErrorClassification{ kind: kind }
		}
	}
	if value := status { return category_from_http_status(value, message) }
	return ProviderErrorClassification{}
}

pub fn response_error_category_from_discriminator(discriminator &string) ?ErrorCategory {
	return match *discriminator {
		'context_length_exceeded', 'request_too_large' { ErrorCategory.prompt_too_large }
		'invalid_encrypted_content' { ErrorCategory.invalid_encrypted_content }
		'invalid_request_error' { ErrorCategory.invalid_request }
		'authentication_error' { ErrorCategory.authentication }
		'billing_error', 'payment_required_error', 'credit_balance_exhausted', 'insufficient_quota',
		'organization_spend_limit_exceeded', 'project_spend_limit_exceeded',
		'organization_usage_limit_exceeded', 'usage_limit_reached' {
			ErrorCategory.payment_required
		}
		'permission_error' { ErrorCategory.permission }
		'cyber_policy', 'invalid_prompt' { ErrorCategory.content_policy }
		'not_found_error' { ErrorCategory.endpoint_not_found }
		'conflict_error' { ErrorCategory.conflict }
		'rate_limit_error', 'rate_limit_exceeded' { ErrorCategory.rate_limit }
		'timeout_error', 'request_timed_out' { ErrorCategory.timeout }
		'api_error', 'internal_server_error', 'server_error' { ErrorCategory.internal_server }
		'overloaded_error', 'server_is_overloaded', 'slow_down' { ErrorCategory.overloaded }
		else { none }
	}
}

pub fn response_error_message(problem &ResponseError) string {
	message := rust_trim(&problem.message)
	if code := owned_optional(problem.code) {
		if !is_blank(&code) {
			if message.len > 0 { return '${code}: ${message}' }
			return code.clone()
		}
	}
	if message.len > 0 { return message }
	return 'response error'
}

pub fn refusal_stop_reason(reason &string) StopReason {
	return StopReason{ kind: .refusal, reason: reason.clone(), categories: []string{}, stage: 'output' }
}

pub fn response_output_contains_refusal(output &[]ResponseOutputItem) bool {
	for item in output {
		if item.kind == .message {
			for content in item.message.content {
				if response_content_is_refusal(&content) { return true }
			}
		}
	}
	return false
}

pub fn response_content_is_refusal(content &JsonValue) bool {
	fields := json_value_object(content) or { return false }
	if raw := json_field(&fields, 'type') {
		if value := json_value_as_string(&raw) {
			if value == 'refusal' { return true }
		}
	}
	if raw := json_field(&fields, 'refusal') {
		if value := json_value_as_string(&raw) { return value.len > 0 }
	}
	return false
}

pub fn token_usage_from_response_usage(usage &ResponseUsage) TokenUsage {
	input := usage.input_tokens or { u64(0) }
	return TokenUsage{
		input_tokens:                if input > usage.cached_tokens {
			input - usage.cached_tokens
		} else {
			0
		}
		output_tokens:               usage.output_tokens or { 0 }
		cache_creation_input_tokens: 0
		cache_read_input_tokens:     usage.cached_tokens
	}
}

// Small sibling-core adapter for HTTP classification. It preserves real status
// and message semantics, including token counts and malformed encryption state.
fn category_from_http_status(status int, message &string) ProviderErrorClassification {
	if status == 400 {
		if invalid_encrypted_content_message(message) {
			return ProviderErrorClassification{ kind: .invalid_encrypted_content }
		}
		if tokens := parse_prompt_too_long(message) {
			return ProviderErrorClassification{ kind: .prompt_too_large, tokens: tokens }
		}
		if message.contains('context_length_exceeded') || message.contains('exceeds the context window') {
			return ProviderErrorClassification{ kind: .prompt_too_large }
		}
		return ProviderErrorClassification{ kind: .invalid_request }
	}
	if status == 413 {
		return ProviderErrorClassification{ kind: .prompt_too_large, tokens: parse_prompt_too_long(message) }
	}
	kind := match status {
		401 { ErrorCategory.authentication }
		403 { ErrorCategory.permission }
		404 { ErrorCategory.endpoint_not_found }
		402 { ErrorCategory.payment_required }
		409 { ErrorCategory.conflict }
		408, 504 { ErrorCategory.timeout }
		429 { ErrorCategory.rate_limit }
		503, 529 { ErrorCategory.overloaded }
		else {
			if status >= 500 && status <= 599 {
				ErrorCategory.internal_server
			} else {
				ErrorCategory.other
			}
		}
	}
	return ProviderErrorClassification{ kind: kind }
}

fn parse_prompt_too_long(message &string) ?u64 {
	prefix := 'prompt is too long: '
	if !message.starts_with(prefix) { return none }
	after := message[prefix.len..]
	end := after.index(' tokens') or { return none }
	number := after[..end]
	if number.len == 0 { return none }
	for c in number.bytes() { if c < `0` || c > `9` { return none } }
	return number.parse_uint(10, 64) or { return none }
}

fn invalid_encrypted_content_message(message &string) bool {
	value := parse_json(message) or { return false }
	fields := json_value_object(&value) or { return false }
	if nested := json_field(&fields, 'error') {
		if obj := json_value_object(&nested) {
			if raw := json_field(&obj, 'code') {
				return json_value_as_string(&raw) == ?string('invalid_encrypted_content')
			}
		}
	}
	if raw := json_field(&fields, 'code') {
		return json_value_as_string(&raw) == ?string('invalid_encrypted_content')
	}
	return false
}

fn provider_name_for_id(owner &string) string {
	return match *owner {
		'openai' { 'OpenAI' }
		'anthropic' { 'Anthropic' }
		'google' { 'Google AI' }
		'x_ai' { 'xAI' }
		'zed.dev' { 'Zed' }
		else { owner.clone() }
	}
}
