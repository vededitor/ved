// vtest vflags: -ownership
module languagemodelrequest

import json2
import math
import sync.arc

fn test_image_case_insensitive_source_and_shared_storage() {
	value := json2.decode[json2.Any]('{"SOURCE":"YWJj","ignored":1}')!
	assert value is map[string]json2.Any
	if value is map[string]json2.Any {
		image := image_from_json(&value)?
		clone := image.clone()
		assert image.len() == 4 && !image.is_empty()
		assert clone.to_base64_url() == 'data:image/png;base64,YWJj'
		assert image.source.strong_count() == 2
		assert image.debug().contains('<4 bytes>')
	}
	assert empty_image().is_empty()
}

fn test_content_legacy_and_wrapped_json_forms() {
	for source in ['"hello"', '{"text":"hello"}', '{"Text":"hello"}', '{"type":"TEXT","text":"hello"}'] {
		content := deserialize_content(&source)!
		assert content.to_str()?.text() == 'hello'
		assert !content.is_empty()
	}
	for source in ['{"Image":{"SOURCE":"x"}}', '{"source":"x"}'] {
		content := deserialize_content(&source)!
		assert content is LanguageModelImage
		assert content.to_str() == none
		assert !content.is_empty()
	}
	for source in ['null', '5', '{}', '{"text":5}', '{"image":{"source":5}}'] {
		if _ := deserialize_content(&source) {
			assert false
		}
	}
	case_images := '{"source":"first","Source":"last"}'
	image := deserialize_content(&case_images)!
	assert image is LanguageModelImage
	if image is LanguageModelImage {
		assert image.source.text() == 'last'
	}
	case_text := '{"text":"first","Text":"last","type":"text"}'
	text := deserialize_content(&case_text)!
	assert text.to_str()?.text() == 'first'
	invalid_last := '{"source":"first","Source":5}'
	if _ := deserialize_content(&invalid_last) {
		assert false
	}
	ordered := '{"z":1,"a":2}'
	assert parse_json(&ordered)!.encoded == ordered
	for invalid in [r'"\uD800"', r'{"source":"\uDFFF"}', r'{"\uD800":0,"source":"ok"}'] {
		if _ := deserialize_content(&invalid) {
			assert false, invalid
		}
	}
	invalid_pretty := '{"text":5}'
	if _ := deserialize_content(&invalid_pretty) {
		assert false
	} else {
		assert err.msg().ends_with('{\n  "text": 5\n}')
	}
}

fn test_content_vector_legacy_shape_and_serialization_round_trip() {
	borrowed_literal_1 := '"legacy"'
	single := deserialize_content_vec(&borrowed_literal_1)!
	assert single.len == 1 && single[0].to_str()?.text() == 'legacy'
	borrowed_literal_2 := '["text",{"Image":{"source":"abc"}}]'
	content := deserialize_content_vec(&borrowed_literal_2)!
	assert content.len == 2
	encoded := serialize_content_vec(&content)
	decoded := deserialize_content_vec(&encoded)!
	assert decoded.len == 2 && decoded[0].to_str()?.text() == 'text'
	assert decoded[1] is LanguageModelImage
}

fn test_tool_use_replay_metadata_and_sibling_input_encoding() {
	content := MessageContent(LanguageModelToolUse{
		id:                'call-1'
		name:              'tool'
		raw_input:         'raw'
		input:             TextToolInput{'hello'}
		is_input_complete: true
		thought_signature: 'signature'
	})
	expected := '{"ToolUse":{"id":"call-1","name":"tool","raw_input":"raw","input":{"type":"text","value":"hello"},"is_input_complete":true,"thought_signature":"signature"}}'
	assert serialize_message_content(&content) == expected
	copy := content.clone()
	assert serialize_message_content(&copy) == expected
	assert serialize_message_content(&content) == expected
	json_source := '{"b":2,"a":1}'
	json_content := MessageContent(LanguageModelToolUse{
		input: JsonToolInput{parse_json(&json_source)!}
	})
	assert serialize_message_content(&json_content).contains('"input":{"type":"json","value":{"b":2,"a":1}}')
}

fn test_tool_result_text_images_and_unicode_whitespace() {
	result := LanguageModelToolResult{
		tool_use_id: 'tool'
		tool_name:   shared_text('read')
		content:     [content_from_string('first'), content_from_image(new_image('png')),
			content_from_string('second')]
	}
	assert result.text_contents() == 'firstsecond'
	assert !result.is_content_empty()
	images := result.images()
	assert images.len == 1 && images[0].snapshot().source.text() == 'png'
	blank := content_from_string('\u00a0\u2003\t\n')
	assert blank.is_empty()
	assert !content_from_image(empty_image()).is_empty()
	copy := result.clone()
	assert copy.text_contents() == result.text_contents()
}

fn test_message_empty_rules_and_string_contents() {
	blank_thinking := MessageContent(Thinking{ text: '  ' })
	signed_thinking := MessageContent(Thinking{ text: '', signature: '' })
	assert blank_thinking.is_empty()
	assert !signed_thinking.is_empty()
	assert MessageContent(ReasoningEffort{ model_vendor: .anthropic, effort: 'high' }).is_empty()
	assert !MessageContent(RedactedThinking{ text: '' }).is_empty()
	message := LanguageModelRequestMessage{
		role:    .assistant
		content: [MessageContent(Text{'a'}), Thinking{ text: 'b' },
			LanguageModelImage{shared_text('image')},
			LanguageModelToolResult{ tool_name: shared_text('tool'), content: [content_from_string('c')] }]
	}
	assert message.string_contents() == 'abc'
	assert !message.contents_empty()
	assert LanguageModelRequestMessage{}.contents_empty()
}

fn test_effective_output_token_limits_and_custom_tool_detection() {
	request := LanguageModelRequest{ max_output_tokens: u64(500) }
	assert request.effective_max_output_tokens(u64(400))? == 400
	assert request.effective_max_output_tokens(u64(600))? == 500
	assert request.effective_max_output_tokens(none)? == 500
	assert LanguageModelRequest{}.effective_max_output_tokens(u64(100))? == 100
	assert LanguageModelRequest{}.effective_max_output_tokens(none) == none
	assert !request.contains_custom_tool_input()
	custom := LanguageModelRequest{ tools: [LanguageModelRequestTool{ name: 'custom', input: CustomToolInput{} }] }
	assert custom.contains_custom_tool_input()
	use_request := LanguageModelRequest{ messages: [LanguageModelRequestMessage{ content: [MessageContent(LanguageModelToolUse{ input: TextToolInput{'input'} })] }] }
	assert use_request.contains_custom_tool_input()
	for value in [f32(math.nan()), f32(math.inf(1)), f32(math.inf(-1))] {
		nonfinite := LanguageModelRequest{ temperature: value }
		encoded := serialize_request(&nonfinite)
		assert encoded.contains('"temperature":null')
		json2.decode[json2.Any](encoded)!
	}
}

fn test_provider_state_and_request_optional_serialization() {
	state := new_provider_state('anthropic', 'v1', 'opaque')
	assert *state.provider_id() == 'anthropic' && *state.format() == 'v1' && *state.payload() == 'opaque'
	assert serialize_provider_state(&state).contains('"payload":"opaque"')
	request := LanguageModelRequest{ thread_id: 'thread', max_output_tokens: u64(1024), speed: .ultrafast }
	serialized := serialize_request(&request)
	value := json2.decode[json2.Any](serialized)!
	assert value is map[string]json2.Any
	if value is map[string]json2.Any {
		assert 'prompt_cache_key' !in value && 'compact_at_tokens' !in value
		speed_value := value['speed'] or { panic('missing speed') }
		assert speed_value.str() == 'ultrafast'
		thread_value := value['thread_id'] or { panic('missing thread') }
		assert thread_value.str() == 'thread'
	}
}

fn test_function_tool_constructor_and_speed_toggle() {
	borrowed_literal_3 := '{"type":"object"}'
	schema := parse_json(&borrowed_literal_3)!
	tool := function_tool('read'.to_owned(), 'read a file'.to_owned(), schema, true)
	assert tool.input is FunctionToolInput
	if tool.input is FunctionToolInput {
		assert tool.input.use_input_streaming
	}
	assert Speed.standard.toggle() == .fast
	assert Speed.fast.toggle() == .standard
	assert Speed.ultrafast.toggle() == .standard
}

fn test_serialization_retains_optional_shared_state_and_signatures() {
	details_json := '{"trace":true}'
	details := parse_json(&details_json)!
	details_owner := arc.new(details)
	message := LanguageModelRequestMessage{
		role:              .assistant
		content:           [MessageContent(Thinking{ text: 'thought', signature: 'signature' })]
		reasoning_details: details_owner.clone()
	}
	assert details_owner.strong_count() == 2
	first := serialize_message(&message)
	second := serialize_message(&message)
	assert first == second
	assert first.contains('"signature":"signature"')
	assert first.contains('"reasoning_details":{"trace":true}')
	assert message.reasoning_details != none
	assert details_owner.strong_count() == 2
	provider := new_provider_state('provider', 'v1', 'opaque')
	compacted := CompactedContext(SummaryContext{
		content:        shared_text('summary')
		provider_state: provider.clone()
	})
	first_context := serialize_compacted_context(&compacted)
	assert first_context == serialize_compacted_context(&compacted)
	assert first_context.contains('"provider_state":{"provider_id":"provider","format":"v1","payload":"opaque"}')
	assert *provider.payload() == 'opaque'
	request := LanguageModelRequest{ thread_id: 'thread', prompt_cache_key: 'affinity', prompt_id: 'prompt', thinking_effort: 'high' }
	assert serialize_request(&request) == serialize_request(&request)
	assert request.prompt_cache_key? == 'affinity'
}

fn test_request_clone_preserves_nested_owned_and_shared_values() {
	request := LanguageModelRequest{
		thread_id: 'thread'
		messages:  [LanguageModelRequestMessage{
			role:    .user
			content: [MessageContent(new_image('png')), Text{'prompt'}]
		}]
		tools:     [LanguageModelRequestTool{
			name:  'custom'
			input: CustomToolInput{ format: GrammarFormat{ syntax: .lark, definition: 'start: WORD' } }
		}]
	}
	cloned := request.clone()
	assert serialize_request(&request) == serialize_request(&cloned)
	assert request.contains_custom_tool_input() && cloned.contains_custom_tool_input()
	assert request.messages[0].string_contents() == 'prompt'
}
