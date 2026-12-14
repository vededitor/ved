// vtest vflags: -ownership
module openrouterclient

import modules.llm.providers.openaiclient
import json2

fn test_model_and_content_preserve_wire_semantics() {
	model := default_model()
	assert *model.id() == 'openrouter/auto'
	assert model.display_name() == 'Auto Router'
	assert model.max_token_count() == 2000000
	assert model.max_output_tokens() == none
	assert model.supports_tool_calls() && model.supports_parallel_tool_calls()
	assert role_from_string('tool')! == .tool
	if _ := role_from_string('developer') { assert false }
	assert Role.assistant.to_string() == 'assistant'
	mut content := empty_content()
	content.push_part(MessagePart{ text: 'hello' })
	assert content.multipart && content.parts.len == 1
	mut existing := content_from_string('before'.clone())
	existing.push_part(MessagePart{ kind: .image, image_url: 'data:image/png;base64,AA' })
	assert existing.parts.len == 2 && existing.parts[0].text == 'before'
	plain := content_from_parts([MessagePart{ text: 'plain' }])
	assert !plain.multipart
	cached := content_from_parts([MessagePart{ text: 'cached', cache_control: CacheControl{ ttl: .one_hour } }])
	assert cached.multipart && cached.to_json().contains('"ttl":"1h"')
	request := Request{ model: 'm', messages: [RequestMessage{ role: .user, content: content_from_string('hi') }], temperature: 0.4, usage: RequestUsage{ include: true }, reasoning: Reasoning{ enabled: true } }
	wire := request.encode_json()!
	_ = json2.decode[json2.Any](wire, strict: true)!
	assert wire.contains('"reasoning":{"enabled":true}')
	assert !wire.contains('"stop"') && !wire.contains('"tools"')
}
fn test_discovery_defaults_effort_order_and_last_colon() {
	entry := ModelEntry{ id: 'provider/id', name: 'Provider: Family: Model ', supported_parameters: ['tools', 'reasoning'], architecture: ModelArchitecture{ input_modalities: ['image'] }, reasoning: ModelReasoning{ supported_efforts: [.low, .medium, .high], default_effort: .medium, mandatory: true, supports_max_tokens: true } }
	model := model_from_entry(&entry)
	assert model.display_name() == 'Model'
	assert model.supported_efforts == [ReasoningEffort.high, .medium, .low]
	assert model.default_effort? == .medium && model.supports_max_tokens && model.mandatory_reasoning
	assert model.supports_images? && model.mode == .adaptive
	fallback := model_from_entry(&ModelEntry{ id: 'id', name: 'Name' })
	assert fallback.max_tokens == 2000000 && !fallback.supports_tools? && !fallback.supports_images?
}
fn test_headers_retry_and_error_status_are_independent() {
	extra := [openaiclient.header('x-custom', 'value')]
	headers := completion_headers(&extra)
	assert headers.len == 3 && headers[0].name == 'http-referer' && headers[2].value.bytestr() == 'value'
	assert extract_retry_after(&[openaiclient.header('X-RateLimit-Reset', '1001')], 1000)? == 1
	assert extract_retry_after(&[openaiclient.header('X-RateLimit-Reset', '999')], 1000) == none
	assert retry_after_with_rate_limit_default(429, &[]openaiclient.Header{}, 1000)? == 60000
	assert retry_after_with_rate_limit_default(500, &[]openaiclient.Header{}, 1000) == none
	problem := from_chat_completion_request_error(openaiclient.RequestError{ kind: .http_response, status_code: 500, body: '{"error":{"code":499,"message":"upstream failed"}}' }, 0)
	assert problem.api.status? == 500 && problem.api.code_value == 499
	assert problem.msg() == 'OpenRouter API Error: 499: upstream failed'
	stream_body := '{"error":{"code":402,"message":"Insufficient credits"}}'
	stream_error := parse_api_error(&stream_body, none, none)
	assert stream_error.status == none && stream_error.code_value == 402
	invalid_body := 'not json'
	fallback := parse_api_error(&invalid_body, 503, none)
	assert fallback.code_value == 503 && fallback.message == 'not json'
}
