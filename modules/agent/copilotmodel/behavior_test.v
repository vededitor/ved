// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module copilotmodel

import math
import sync.arc

fn fixture_mid(id &string) bool {
	assert *id == 'fixture'
	return true
}

fn fixture_effective(request &Request, model_limit ?u64) ?u64 {
	requested := request.max_output_tokens or { return model_limit }
	if limit := model_limit { return math.min(requested, limit) }
	return requested
}

fn fixture_json(value &string) !JsonValue {
	if !value.starts_with('{') || !value.ends_with('}') { return error('malformed json') }
	return JsonValue{ raw: value.clone() }
}

fn fixture_fix(value &string) string {
	if value.ends_with(':') { return *value + 'null}' }
	return value.clone()
}

fn fixture_encode(value &JsonValue) !string { return value.raw.clone() }

fn fixture_metadata(metadata &Metadata) !JsonValue {
	return JsonValue{ raw: 'items:${metadata.reasoning_items.len}' }
}

fn fixture_details(details &ReasoningDetails) !JsonValue {
	return JsonValue{ raw: 'opaque:${details.opaque or { '' }};text:${details.text or { '' }}' }
}

fn fixture_ignore(_ &string) {}

fn fixture_host() Host {
	return Host{ supports_mid_conversation_system: fixture_mid, effective_max_output_tokens: fixture_effective, parse_json: fixture_json, parse_tool_arguments: fixture_json, fix_streamed_json: fixture_fix, encode_json: fixture_encode, encode_metadata: fixture_metadata, encode_reasoning_details: fixture_details, debug_panic: fixture_ignore }
}

fn test_budget_intent_and_model_description() {
	assert compute_thinking_budget(none, none, 100) == ?u32(99)
	assert compute_thinking_budget(20000, 15000, 30000) == ?u32(15000)
	assert compute_thinking_budget(none, none, 0) == ?u32(0)
	assert intent_to_chat_location(.inline_assist) == .editor
	assert intent_to_chat_location(.subagent) == .agent
	assert intent_to_chat_location(none) == .panel
	host := fixture_host()
	model := Model{ id: 'fixture', display_name: 'Fixture', supports_tools: true, supports_messages: true, reasoning_effort_levels: [
		'low',
		'high',
		'xhigh',
		'custom',
	], token_cost: TokenCost{ input_dollars_per_1m: 2, output_dollars_per_1m: 4 }, multiplier: 8, max_token_count: 1000, max_prompt_tokens: 800 }
	info := language_model(&host, &model)
	assert info.supports_system_prompt_updates
	assert info.supported_effort_levels[1].is_default
	assert info.supported_effort_levels[2].name == 'Extra High'
	assert info.supported_effort_levels[3].name == 'custom'
	assert info.max_input_tokens == 800
	cost := info.cost_info or { panic('missing cost') }
	assert cost.kind == .token
}

fn test_chat_merges_roles_and_orders_tool_outputs() {
	host := fixture_host()
	model := Model{ id: 'm', max_output_tokens: 128 }
	request := Request{
		max_output_tokens: 32
		messages:          [
			Message{ role: .user, content: [Content{ kind: .text, text: 'a' }] },
			Message{ role: .user, content: [Content{ kind: .tool_result, tool_result: ToolResult{ tool_name: 'screen', tool_use_id: 't', content: [Part{ kind: .image, image_url: 'data:image/png;base64,x' }] } },
				Content{ kind: .text, text: 'b' }, Content{ kind: .thinking, text: 'c' }] },
			Message{ role: .assistant },
		]
	}
	converted := into_copilot_chat(&host, &model, request) or { panic(err) }
	assert converted.max_tokens == ?u64(32)
	assert converted.messages.len == 3
	assert converted.messages[0].role == 'tool'
	assert converted.messages[0].content.plain == '[Tool responded with an image, but this model does not support vision]'
	assert converted.messages[1].content.plain == 'abc'
	assert converted.messages[2].content.kind == .multipart
	assert converted.messages[2].content.parts.len == 0
}

fn test_responses_keep_raw_tool_arguments_and_omit_assistant_images() {
	host := fixture_host()
	model := Model{ id: 'm', supports_vision: true }
	request := Request{ thinking_allowed: true, thinking_effort: 'invalid', messages: [Message{ role: .assistant, content: [
		Content{ kind: .tool_use, tool_use: ToolUse{ id: 't', name: 'run', custom: true, raw_input: 'raw custom text' } },
		Content{ kind: .image, image_url: 'data:x' },
	] }] }
	response := into_copilot_responses(&host, &model, request) or { panic(err) }
	assert response.input.len == 2
	assert response.input[0].arguments == 'raw custom text'
	parts := response.input[1].content or { panic('missing parts') }
	assert parts[0].text == '[image omitted]'
	reasoning := response.reasoning or { panic('missing reasoning') }
	assert reasoning.effort == .medium
	assert response.include_reasoning_encrypted_content
	assert !response.store
}

fn test_chat_stream_accumulates_arguments_and_retains_reasoning() {
	host := fixture_host()
	mut mapper := ChatEventMapper{ is_streaming: true }
	first := mapper.map_chat_event(&host, ChatResponseEvent{ choices: [ChatChoice{ delta: ChatDelta{ reasoning_opaque: 'secret', tool_calls: [DeltaToolCall{ index: 4, id: 't', function: DeltaFunction{ name: 'run', arguments: '{"x":' } }] } }] })
	assert first.len == 1
	assert !first[0].event.tool_use.is_input_complete
	last := mapper.map_chat_event(&host, ChatResponseEvent{ choices: [ChatChoice{ delta: ChatDelta{ tool_calls: [DeltaToolCall{ index: 4, function: DeltaFunction{ arguments: '1}' } }] }, finish_reason: 'tool_calls' }], usage: Usage{ input_tokens: 10, output_tokens: 3 } })
	assert last.len == 5
	assert last[1].event.kind == .usage
	assert last[2].event.kind == .reasoning_details
	assert last[2].event.details.raw == 'opaque:secret;text:'
	assert last[3].event.tool_use.raw_input == '{"x":1}'
	assert last[3].event.tool_use.is_input_complete
	assert last[4].event.stop_reason == .tool_use
	assert mapper.tool_calls_by_index.len == 0
	assert mapper.reasoning_opaque == none
}

fn test_response_mapper_avoids_duplicate_tool_stop_and_handles_errors() {
	host := fixture_host()
	mut mapper := new_responses_mapper()
	first := mapper.map_response_event(&host, ResponsesEvent{ kind: .output_item_done, item: OutputItem{ kind: .function_call, call_id: 't', name: 'bad', arguments: '{' } })
	assert first.len == 2
	assert first[0].event.kind == .tool_use_json_parse_error
	assert first[1].event.stop_reason == .tool_use
	complete := mapper.map_response_event(&host, ResponsesEvent{ kind: .completed, usage: Usage{ input_tokens: 2 } })
	assert complete.len == 1
	assert complete[0].event.kind == .usage
	fail := mapper.map_response_event(&host, ResponsesEvent{ kind: .failed })
	error := fail[0].error or { panic('missing error') }
	assert error.code == ?string('response.failed')
}

fn test_reasoning_metadata_deduplicates_and_replaces_by_id() {
	host := fixture_host()
	mut mapper := new_responses_mapper()
	assert mapper.capture_reasoning_item(&host, ReasoningItem{ id: 'r', encrypted_content: 'first' }).len == 1
	assert mapper.capture_reasoning_item(&host, ReasoningItem{ id: 'r', encrypted_content: 'first' }).len == 0
	assert mapper.capture_reasoning_item(&host, ReasoningItem{ id: 'r', encrypted_content: 'updated' }).len == 1
	assert mapper.reasoning_items.len == 1
	assert mapper.reasoning_items[0].encrypted_content == ?string('updated')
}

fn fixture_decode_metadata(_ &JsonValue) !Metadata {
	return Metadata{ reasoning_items: [
		ReasoningItem{ id: 'r1', summary: [ReasoningSummary{ text: 'omit' }], encrypted_content: 'new' },
		ReasoningItem{ id: 'r2', encrypted_content: 'second' },
	] }
}

fn test_reasoning_replay_preserves_early_return_on_existing_id() {
	host := Host{ decode_metadata: fixture_decode_metadata }
	mut indexes := {
		'r1': 0
	}
	mut input := [ResponseInput{ kind: .reasoning, reasoning: ReasoningItem{ id: 'r1', encrypted_content: 'old' } }]
	append_reasoning_details_to_response_items(&host, JsonValue{ raw: '{}' }, mut indexes, mut input)
	assert input.len == 1
	assert input[0].reasoning.encrypted_content == ?string('new')
	assert input[0].reasoning.summary.len == 0
}

__global released_resources u64

fn fixture_release(id u64) { released_resources += id }

fn fixture_permit(_ &NativeResource) !NativeResource {
	return NativeResource{ id: 8, release: fixture_release }
}

fn fixture_eof(mut _ NativeResource) NativeRead { return NativeRead{ done: true } }

fn fixture_stream_chat(copilot arc.Arc[NativeResource], request ChatRequest, location ChatLocation, initiated bool, app arc.Arc[NativeResource]) !NativeStream {
	assert copilot.get().id == 1
	assert app.get().id == 4
	assert request.model == 'm'
	assert location == .agent
	assert !initiated
	return NativeStream{ resource: NativeResource{ id: 16, release: fixture_release }, next: fixture_eof }
}

fn test_stream_retains_shared_handles_and_releases_permit_with_stream() {
	released_resources = 0
	{
		copilot := arc.new(NativeResource{ id: 1, release: fixture_release })
		limiter := arc.new(NativeResource{ id: 2, release: fixture_release })
		app := arc.new(NativeResource{ id: 4, release: fixture_release })
		host := Host{ acquire_limiter: fixture_permit, stream_chat: fixture_stream_chat }
		model := Model{ id: 'm' }
		{
			mut stream := stream_completion(&host, &model, &copilot, &limiter, Request{ intent: .subagent }, &app) or { panic(err) }
			assert released_resources == 0
			assert stream.next().done
		}
		assert released_resources == 24
		assert copilot.strong_count() == 1
	}
	assert released_resources == 31
}
