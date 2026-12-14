// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module googlecompletion

fn test_request_roles_and_owned_json_schema() {
	schema_text := '{"type":"object","anyOf":[{"type":"string"},{"type":"array"}]}'
	schema := parse_json(&schema_text) or { panic(err) }
	request := LanguageModelRequest{
		messages:          [
			Message{ role: .system, content: [MessageContent{ text: 'system' }] },
			Message{ role: .user, content: [MessageContent{ text: 'hello' }] },
			Message{ role: .assistant, content: [MessageContent{ text: '' }] },
			Message{ role: .system, content: [MessageContent{ text: 'later' }] },
		]
		tools:             [RequestTool{ name: 'grep', description: 'Search', input_schema: schema }]
		max_output_tokens: 1024
		tool_choice:       .any
	}
	wire := into_google(request, 'gemini-3.5-flash'.to_owned(), GoogleModelMode{}) or { panic(err) }
	assert wire.has_system_instruction
	assert wire.system_instruction[0].text == 'system'
	assert wire.contents.len == 2
	assert wire.contents[1].role == 'user'
	assert wire.to_json().contains('"parametersJsonSchema":{"anyOf":')
	assert wire.to_json().contains('"model":"models/gemini-3.5-flash"')
	assert wire.to_json().contains('"maxOutputTokens":1024')
	assert wire.to_json().contains('"mode":"ANY"')
}

fn test_thinking_effort_budget_and_disabled_model_rules() {
	neon := 'gemini-4-neon'
	flash := 'gemini-2.5-flash'
	flash3 := 'gemini-3.5-flash'
	pro := 'gemini-2.5-pro'
	mode := GoogleModelMode{ thinking: true, budget_tokens: 300 }
	request := LanguageModelRequest{ thinking_allowed: true, thinking_effort: 'XHIGH' }
	config := thinking_config_for_request(&request, &neon, mode) or { panic('missing') }
	assert config.thinking_level == ?ThinkingLevel(.xhigh)
	assert config.thinking_budget == none
	assert config.include_thoughts == ?bool(true)
	budget_request := LanguageModelRequest{ thinking_allowed: true, thinking_effort: 'unknown' }
	budget := thinking_config_for_request(&budget_request, &flash, mode) or { panic('missing') }
	assert budget.thinking_budget == ?u32(300)
	no_thinking := LanguageModelRequest{}
	disabled := thinking_config_for_request(&no_thinking, &flash, mode) or { panic('missing') }
	assert disabled.thinking_budget == ?u32(0)
	minimal := thinking_config_for_request(&no_thinking, &flash3, mode) or { panic('missing') }
	assert minimal.thinking_level == ?ThinkingLevel(.minimal)
	assert thinking_config_for_request(&no_thinking, &pro, mode) == none
	assert thinking_config_for_request(&request, &neon, GoogleModelMode{}) == none
}

fn image_result_request() LanguageModelRequest {
	return LanguageModelRequest{ messages: [Message{ role: .user, content: [MessageContent{ kind: .tool_result, tool_result: ToolResult{ tool_name: 'read_file', tool_use_id: 'call-1', content: [ResultPart{ is_image: true, image_source: 'aW1hZ2U=' }] } }] }] }
}

fn test_nested_and_sibling_media_and_default_image_text() {
	nested := into_google(image_result_request(), 'gemini-4-argon'.to_owned(), GoogleModelMode{}) or { panic(err) }
	assert nested.contents[0].parts.len == 1
	assert nested.contents[0].parts[0].response_parts.len == 1
	assert nested.to_json().contains('"output":"Tool responded with an image"')
	sibling := into_google(image_result_request(), 'gemini-2.5-flash'.to_owned(), GoogleModelMode{}) or { panic(err) }
	assert sibling.contents[0].parts.len == 2
	assert sibling.contents[0].parts[1].kind == .inline_data
	assert sibling.contents[0].parts[0].response_parts.len == 0
}

fn test_custom_tools_and_custom_calls_are_rejected() {
	request := LanguageModelRequest{ tools: [RequestTool{ kind: .custom }] }
	if _ := into_google(request, 'model'.to_owned(), GoogleModelMode{}) {
		assert false
	} else {
		assert err.msg() == 'Google AI does not support custom tools'
	}
	call := LanguageModelRequest{ messages: [Message{ content: [MessageContent{ kind: .tool_use, tool_use: ToolUse{ input_kind: .custom } }] }] }
	if _ := into_google(call, 'model'.to_owned(), GoogleModelMode{}) {
		assert false
	} else {
		assert err.msg() == 'Google AI does not support custom tool calls'
	}
}

fn test_signed_thought_replay_and_ignored_content() {
	request := LanguageModelRequest{
		messages: [Message{
			role:    .assistant
			content: [
				MessageContent{ kind: .thinking, text: 'summary', signature: 'signed' },
				MessageContent{ kind: .thinking, text: 'unsigned' },
				MessageContent{ kind: .thinking, signature: '' },
				MessageContent{ kind: .redacted_thinking },
			]
		}]
	}
	wire := into_google(request, 'model'.to_owned(), GoogleModelMode{}) or { panic(err) }
	assert wire.contents[0].parts.len == 1
	assert wire.contents[0].parts[0].thought
	assert wire.contents[0].parts[0].thought_signature == ?string('signed')
}

fn test_signature_event_order_and_stop_once() {
	mut mapper := new_mapper()
	events := mapper.map_event(GenerateContentResponse{ candidates: [Candidate{ content: Content{ parts: [Part{ text: 'answer', thought_signature: 'sig' }] }, finish_reason: 'STOP' }] })
	assert events.len == 3
	assert events[0].kind == .thinking && events[0].text == ''
	assert events[0].signature == ?string('sig')
	assert events[1].text == 'answer'
	assert events[2].kind == .stop && events[2].stop_reason == .end_turn
	assert mapper.map_event(GenerateContentResponse{ candidates: [Candidate{ finish_reason: 'STOP' }] }).len == 0
}

fn test_usage_known_prompt_and_long_decode_accounting() {
	mut mapper := new_mapper()
	assert mapper.map_event(GenerateContentResponse{ usage_metadata: UsageMetadata{} }).len == 0
	first := mapper.map_event(GenerateContentResponse{ usage_metadata: UsageMetadata{ prompt_token_count: 10, cached_content_token_count: 0, candidates_token_count: 4, thoughts_token_count: 20 }, candidates: [Candidate{ finish_reason: 'CONTINUATION' }] })
	assert first.len == 1 && first[0].usage.output_tokens == 24
	second := mapper.map_event(GenerateContentResponse{ usage_metadata: UsageMetadata{ prompt_token_count: 34, cached_content_token_count: 30, candidates_token_count: 6, thoughts_token_count: 14 }, candidates: [Candidate{ finish_reason: 'CONTINUATION' }] })
	assert second.len == 1 && second[0].usage.output_tokens == 44 && second[0].usage.input_tokens == 10
	third := mapper.map_event(GenerateContentResponse{ usage_metadata: UsageMetadata{ prompt_token_count: 54, cached_content_token_count: 50, candidates_token_count: 5, thoughts_token_count: 1 }, candidates: [Candidate{ finish_reason: 'STOP' }] })
	assert third.len == 2 && third[0].usage.output_tokens == 50 && third[0].usage.cache_read_input_tokens == 0
	assert third[1].kind == .stop
}

fn test_refusal_only_blocked_categories_and_usage_precedes_refusal() {
	mut mapper := new_mapper()
	events := mapper.map_event(GenerateContentResponse{
		usage_metadata:  UsageMetadata{ prompt_token_count: 7 }
		prompt_feedback: PromptFeedback{
			block_reason:   'SAFETY'
			safety_ratings: [
				SafetyRating{ category: 'yes', blocked: true },
				SafetyRating{ category: 'no', blocked: false },
				SafetyRating{ category: 'unknown' },
			]
		}
	})
	assert events.len == 2 && events[0].kind == .usage_update
	assert events[1].stop_reason == .refusal
	assert events[1].refusal.categories == ['yes']
	assert events[1].refusal.stage == .input
	mut output_mapper := new_mapper()
	output := output_mapper.map_event(GenerateContentResponse{ candidates: [Candidate{ finish_reason: 'MISSING_THOUGHT_SIGNATURE' }] })
	assert output[0].stop_reason == .refusal && output[0].refusal.stage == .output
}

struct FixedId {}

fn (mut _ FixedId) next_id() string { return '012345' }

fn test_tool_calls_override_stop_and_share_names() {
	mut mapper := new_mapper()
	mut ids := FixedId{}
	events := mapper.map_event_with_ids(GenerateContentResponse{ candidates: [Candidate{ content: Content{ parts: [Part{ kind: .function_call, name: 'read', args: JsonValue{ raw: '{}' }, thought_signature: '' }] }, finish_reason: 'STOP' }] }, mut ids)
	assert events.len == 2
	assert events[0].tool_use.id == 'read-012345'
	assert events[0].tool_use.thought_signature == none
	assert events[0].tool_use.is_input_complete
	assert events[1].stop_reason == .tool_use
	copy := events[0].tool_use.name.clone()
	assert copy.text() == 'read' && copy.strong_count() >= 2
}

struct FixtureStream {
mut:
	items []ResponseStreamItem
	index int
}

fn (mut stream FixtureStream) next() ResponseStreamItem {
	if stream.index >= stream.items.len { return ResponseStreamItem{ kind: .end } }
	item := stream.items[stream.index]
	stream.index++
	return item
}

fn test_stream_eof_error_propagation_and_stop_completion() {
	mut incomplete := new_mapper().map_stream(FixtureStream{})
	assert (incomplete.next() or { panic('expected EOF error') }).error == 'StreamEndedUnexpectedly: Google'
	assert incomplete.next() == none
	mut failed := new_mapper().map_stream(FixtureStream{ items: [ResponseStreamItem{ kind: .error, error: 'network' }] })
	assert (failed.next() or { panic('missing') }).error == 'network'
	assert failed.next() == none
	mut complete := new_mapper().map_stream(FixtureStream{ items: [ResponseStreamItem{ response: GenerateContentResponse{ candidates: [Candidate{ finish_reason: 'STOP' }] } }] })
	assert (complete.next() or { panic('missing') }).kind == .stop
	assert complete.next() == none
}

fn test_request_error_precedence_matches_system_tools_messages_order() {
	later := LanguageModelRequest{ tools: [RequestTool{ kind: .custom }], messages: [Message{ role: .user, content: [MessageContent{ kind: .tool_use, tool_use: ToolUse{ input_kind: .custom } }] }] }
	if _ := into_google(later, 'model'.to_owned(), GoogleModelMode{}) {
		assert false
	} else {
		assert err.msg() == 'Google AI does not support custom tools'
	}
	system := LanguageModelRequest{ tools: [RequestTool{ kind: .custom }], messages: [Message{ role: .system, content: [MessageContent{ kind: .tool_use, tool_use: ToolUse{ input_kind: .custom } }] }] }
	if _ := into_google(system, 'model'.to_owned(), GoogleModelMode{}) {
		assert false
	} else {
		assert err.msg() == 'Google AI does not support custom tool calls'
	}
}
