// vtest vflags: -ownership
module languagemodelcore

import sync.arc

fn test_http_classification_and_raw_rejection() {
	literal_1 := 'prompt is too long: 123 tokens'
	assert category_from_http_status(400, &literal_1).tokens? == 123
	positive := 'prompt is too long: +123 tokens'
	assert category_from_http_status(400, &positive).tokens? == 123
	for invalid in ['prompt is too long: + tokens', 'prompt is too long: -1 tokens',
		'prompt is too long: ++2 tokens'] {
		assert category_from_http_status(400, &invalid).tokens == none
	}
	literal_2 := 'Your input exceeds the context window'
	assert category_from_http_status(400, &literal_2).kind == .prompt_too_large
	literal_3 := '{"error":{"code":"invalid_encrypted_content"}}'
	assert category_from_http_status(400, &literal_3).kind == .invalid_encrypted_content
	literal_4 := 'busy'
	assert category_from_http_status(529, &literal_4).kind == .overloaded
	for status, kind in {
		401: ProviderErrorKind.authentication
		403: .permission
		404: .endpoint_not_found
		402: .payment_required
		409: .conflict
		408: .timeout
		429: .rate_limit
		500: .internal_server
		200: .other
	} {
		literal_5 := 'response'
		assert category_from_http_status(status, &literal_5).kind == kind
	}
	failure := from_http_status('Anthropic', 413, 'prompt is too long: 42 tokens', none)
	assert failure.message == 'prompt is too long: 42 tokens'
	assert failure.status? == 413
	assert failure.category.tokens? == 42
}

fn test_cloud_status_and_embedded_json_precedence() {
	error1 := from_cloud_failure('Anthropic', 'upstream_http_error', '{"upstream_status":503,"message":"busy"}', 3.5)
	assert error1.status? == 503 && error1.message == 'busy'
	assert error1.raw_code? == 'upstream_http_error'
	assert error1.retry_delay(2)? == 3.5
	error2 := from_cloud_failure('OpenAI', 'http_429', 'quota', none)
	assert error2.provider == 'Zed'
	assert error2.category.kind == .rate_limit
	error3 := from_cloud_failure('OpenAI', 'upstream_http_404', 'missing', none)
	assert error3.provider == 'OpenAI' && error3.is_transient()
	literal_6 := 'Anthropic'
	assert !is_retryable_provider_status(&literal_6, 404)
	literal_7 := 'rejected'
	literal_8 := 'cyber_policy'
	assert category_from_cloud_failure(&literal_8, &literal_7).kind == .content_policy
	literal_9 := 'prompt is too long: 2 tokens'
	literal_10 := 'unknown'
	assert category_from_cloud_failure(&literal_10, &literal_9).tokens? == 2
	literal_11 := '{"upstream_status":1000}'
	assert parse_upstream_error_json(&literal_11) == none
	literal_12 := 'invalid_encrypted_content'
	assert !is_invalid_encrypted_content_message(&literal_12)
	literal_13 := '{"error":{"code":3},"code":"invalid_encrypted_content"}'
	assert !is_invalid_encrypted_content_message(&literal_13)
}

fn test_retry_delays_boundaries() {
	assert exponential_backoff(0) == none
	assert exponential_backoff(1)? == 5
	assert exponential_backoff(2)? == 10
	assert exponential_backoff(3)? == 20
	assert exponential_backoff(u64(18446744073709551615))? == 40
	paid := from_http_status('OpenAI', 402, 'pay', 1.0)
	assert !paid.is_transient() && paid.retry_delay(1) == none
	bad := from_http_status('Provider', 400, 'bad', none)
	assert !bad.is_transient()
	delay := from_http_status('Provider', 400, 'bad', 0.25)
	assert delay.retry_delay(1)? == 0.25
	read_error := LanguageModelCompletionError{ kind: .api_read_response_error, provider: 'P' }
	assert read_error.retry_delay(3)? == 20
}

fn test_stream_status_transformation_and_error() {
	queued := from_completion_request_status(CompletionRequestStatus{ kind: .queued, position: 7 }, 'P')!.event or { panic('missing queued') }
	assert queued.kind == .queued && queued.position == 7
	assert from_completion_request_status(CompletionRequestStatus{ kind: .keep_alive }, 'P')!.event == none
	_ = from_completion_request_status(CompletionRequestStatus{ kind: .failed, code: 'rate_limit_error', message: 'busy' }, 'P') or {
		assert err.msg() == 'busy'
		return
	}
	assert false
}

struct ExampleInput {
	name   string
	amount u64
}

fn test_tool_input_tagged_legacy_and_large_integer_roundtrip() {
	literal_14 := '{"type":"json","value":{"name":"a","amount":18446744073709551615}}'
	input := deserialize_tool_input(&literal_14)!
	parsed := input.parse[ExampleInput]()!
	assert parsed.amount == u64(18446744073709551615)
	borrow := input.as_json()?
	assert borrow.to_json().contains('18446744073709551615')
	assert input.serialize().contains('18446744073709551615')
	literal_15 := '{"type":"text","value":"x","extra":true}'
	legacy := deserialize_tool_input(&literal_15)!
	assert legacy.kind == .json
	literal_16 := '{"type":"future","value":1}'
	unknown := deserialize_tool_input(&literal_16)!
	assert unknown.kind == .json
	literal_17 := '{"type":"text","value":"hello"}'
	text := deserialize_tool_input(&literal_17)!
	assert text.as_json() == none
	assert text.to_display_json().to_json() == '"hello"'
	assert text.serialize() == '{"type":"text","value":"hello"}'
	literal_18 := '{"type":"text","value":12}'
	_ = deserialize_tool_input(&literal_18) or {
		assert err.msg() == 'text tool input must be a string'
		return
	}
	assert false
}

fn test_tool_input_consuming_json_and_text_error() {
	literal_19 := '{"a":true}'
	input := tool_input_json(&literal_19)!
	value := input.into_json()!
	assert value.to_json() == '{"a":true}'
	text := tool_input_text('hello'.to_owned())
	_ = text.parse[int]() or {
		assert err.msg() == 'custom tool text input cannot be parsed as JSON'
		return
	}
	assert false
}

fn test_shared_ids_clone_and_weak_expiry() {
	value := arc.new('id'.to_owned())
	id := provider_id_from_arc(value.clone())
	assert id.str() == 'id' && value.strong_count() == 2
	copy := id.clone()
	assert copy.str() == 'id' && value.strong_count() == 3
	tool := tool_use_id_from_arc(value.clone())
	assert tool.str() == 'id' && value.strong_count() == 4
	weak := temporary_id()
	assert weak.upgrade() == none
}

fn temporary_id() arc.Weak[string] {
	id := tool_use_id_from_string('temporary'.to_owned())
	return id.value.downgrade()
}

fn test_scalar_usage_and_reasoning_labels() {
	usage := TokenUsage{1, 2, 3, 4}
	assert usage.total_tokens() == 10
	assert usage.add(usage).sub(usage) == usage
	assert is_default(&TokenUsage{})
	assert ReasoningEffort.xhigh.label() == 'Extra High'
	assert ReasoningEffort.none.value() == 'none'
	assert openai_compatible_selectable.len == 6
	assert StopReason{ kind: .refusal }.is_refusal()
}
