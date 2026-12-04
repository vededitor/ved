// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module chatcompletion

fn wire(text string) ResponseStreamEvent {
	response := decode_response(&text) or { panic(err) }
	return response.event or { panic('expected an event') }
}

fn ok_event(result &CompletionResult) CompletionEvent {
	match result {
		CompletionEvent { return copy_event(result) }
		CompletionError { panic(result.message) }
	}
}

fn copy_event(value &CompletionEvent) CompletionEvent { return value.clone() }

fn json_value(text string) JsonValue { return parse_json(&text) or { panic(err) } }

fn test_lenient_wire_and_error_precedence() {
	for text in ['{"usage":{}}', '{"choices":null}', '{"choices":[{"index":null}]}'] {
		value := wire(text.clone())
		assert value.usage == none || value.choices.len == 0
	}
	text := '{"choices":[],"error":{"code":429,"message":"rate limit","type":null}}'
	result := decode_response(&text) or { panic(err) }
	assert result.event == none
	problem := result.error or { panic('missing provider error') }
	assert problem.code or { '' } == '429'
	assert problem.message == 'rate limit'
	for invalid in ['{}', '{"detail":"bad"}', '{"object":"error"}', '{"choices":false}',
		'{"choices":[{"index":-1}]}'] {
		if _ := decode_response(&invalid) {
			assert false, invalid
		}
	}
	for raw in ['null', '-1'] {
		value := json_value(raw.clone())
		index := lenient_index(&value) or { panic(err) }
		assert index.value == none
	}
	for raw in ['1.5', '"3"', '9223372036854775808'] {
		value := json_value(raw.clone())
		if _ := lenient_index(&value) {
			assert false, raw
		}
	}
}

struct RichError implements IClone {
	message  string
	metadata JsonValue
}

fn rich_error(value &JsonValue) !RichError {
	fields := value.object()!
	return RichError{ message: required_string(&fields, 'message')!, metadata: value.clone() }
}

fn rich_error_json(value &RichError) string { return value.metadata.text.clone() }

fn test_generic_provider_error_round_trip() {
	text := '{"error":{"message":"upstream","provider":{"id":7}}}'
	value := deserialize_response[RichError](&text, rich_error) or { panic(err) }
	encoded := serialize_response[RichError](&value, rich_error_json)
	assert json_value(encoded).text == json_value(text.clone()).text
}

fn test_usage_cache_saturation_and_event_order() {
	mut mapper := new_mapper()
	results := mapper.map_event(wire('{"choices":[{"delta":{"content":"hello"},"finish_reason":"stop"}],"usage":{"prompt_tokens":9,"completion_tokens":4,"prompt_tokens_details":{"cached_tokens":8,"cache_write_tokens":5}}}'))
	assert results.len == 3
	usage := ok_event(&results[0])
	assert usage.kind == .usage_update
	assert usage.usage.input_tokens == 0
	assert usage.usage.output_tokens == 4
	assert usage.usage.cache_read_input_tokens == 8
	assert usage.usage.cache_creation_input_tokens == 5
	assert ok_event(&results[1]).text == 'hello'
	assert ok_event(&results[2]).stop_reason == .end_turn
	partial := Usage{ prompt_tokens: 10 }
	assert partial.token_usage() == none
}

fn test_content_variants_reasoning_precedence_and_round_trip() {
	mut mapper := new_mapper()
	value := wire('{"choices":[{"delta":{"reasoning":"primary","reasoning_content":"mirror","content":[{"type":"thinking","thinking":[{"type":"text","text":"inner"}]},{"type":"text","text":"answer"}]},"finish_reason":"length"}]}')
	encoded := value.to_json()
	decoded := wire(encoded)
	results := mapper.map_event(decoded)
	assert results.len == 4
	assert ok_event(&results[0]).text == 'primary'
	assert ok_event(&results[1]).text == 'inner'
	assert ok_event(&results[2]).text == 'answer'
	assert ok_event(&results[3]).stop_reason == .max_tokens
}

fn test_refusal_is_retained_until_a_finish_reason() {
	mut mapper := new_mapper()
	assert mapper.map_event(wire('{"choices":[{"delta":{"refusal":"declined"}}]}')).len == 0
	results := mapper.map_event(wire('{"choices":[{"finish_reason":"tool_calls"}]}'))
	stop := ok_event(&results[0])
	assert stop.stop_reason == .refusal
	assert stop.refusal_reason == 'refusal'
	assert stop.refusal_categories.len == 0
	assert stop.refusal_stage or { '' } == 'output'
}

fn test_reasoning_merges_by_index_then_id_and_returns_owned_snapshots() {
	mut accumulator := ReasoningDetailsAccumulator{}
	first := accumulator.push(json_value('[{"index":0,"id":"a","text":"first ","summary":"s","format":"x"}]')) or { panic('first') }
	second := accumulator.push(json_value('[{"id":"a","text":"second","summary":"t","format":null,"data":"d"}]')) or { panic('second') }
	assert first.text.contains('first ')
	assert !first.text.contains('second')
	assert second.text.contains('first second')
	assert second.text.contains('"summary":"st"')
	assert second.text.contains('"format":"x"')
	assert accumulator.push(json_value('null')) == none
	assert accumulator.push(json_value('[]')) == none
	third := accumulator.push(json_value('[{"index":0,"text":"!"}]')) or { panic('third') }
	assert third.text.contains('first second!')
	_ := accumulator.push(json_value('{"replace":true}'))
	last := accumulator.push(json_value('[{"index":1}]')) or { panic('last') }
	assert last.text == '[{"index":1}]'
}

fn test_parallel_tools_with_reused_index_and_late_identity() {
	mut mapper := new_mapper()
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"one","arguments":"{"}}]}}]}'))
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"a","function":{"arguments":"}"}},{"index":0,"id":"b","function":{"name":"two","arguments":"{}","thought_signature":"sig"}}]}}]}'))
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"","arguments":" "}}]}}]}'))
	results := mapper.map_event(wire('{"choices":[{"finish_reason":"tool_calls"}]}'))
	assert results.len == 3
	first := ok_event(&results[0])
	second := ok_event(&results[1])
	assert first.id == 'a' && first.tool_name == 'one'
	assert second.id == 'b' && second.tool_name == 'two'
	assert first.is_input_complete && second.is_input_complete
	assert second.raw_input == '{} '
	assert second.thought_signature or { '' } == 'sig'
	assert ok_event(&results[2]).stop_reason == .tool_use
}

fn test_ambiguous_identity_discards_all_calls_and_stays_failed() {
	mut mapper := new_mapper()
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"same","function":{"name":"a","arguments":"{}"}},{"index":1,"id":"same","function":{"name":"b","arguments":"{}"}}]}}]}'))
	bad := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"id":"same","function":{"arguments":" "}}]}}]}'))
	assert bad.len == 1
	assert bad[0] is CompletionError
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"id":"new","function":{"name":"c","arguments":"{}"}}]}}]}'))
	finished := mapper.map_event(wire('{"choices":[{"finish_reason":"tool_calls"}]}'))
	assert finished.len == 1
	assert ok_event(&finished[0]).stop_reason == .tool_use
}

fn test_empty_arguments_and_invalid_final_json() {
	mut mapper := new_mapper()
	_ := mapper.map_event(wire('{"choices":[{"delta":{"tool_calls":[{"index":0,"id":"a","function":{"name":"empty","arguments":""}},{"index":1,"id":"b","function":{"name":"bad","arguments":"{"}}]}}]}'))
	finished := mapper.map_event(wire('{"choices":[{"finish_reason":"tool_calls"}]}'))
	assert ok_event(&finished[0]).input.text == '{}'
	bad := ok_event(&finished[1])
	assert bad.kind == .tool_use_json_parse_error
	assert bad.id == 'b' && bad.raw_input == '{'
	assert bad.json_parse_error.len > 0
}

struct FixtureStream implements Owned {
mut:
	items []StreamItem
}

fn (mut stream FixtureStream) next() ?StreamItem {
	if stream.items.len == 0 { return none }
	return stream.items.pop_left()
}

fn test_lazy_stream_keeps_state_across_errors() {
	source := FixtureStream{
		items: [
			StreamItem(wire('{"choices":[]}')),
			StreamItem(StreamError{ message: 'transport failed' }),
			StreamItem(wire('{"choices":[{"delta":{"content":"after"},"finish_reason":"stop"}]}')),
		]
	}
	mut stream := new_mapper().map_stream(source)
	first := stream.next() or { panic('first') }
	assert first is CompletionError
	second := stream.next() or { panic('second') }
	assert ok_event(&second).text == 'after'
	third := stream.next() or { panic('third') }
	assert ok_event(&third).stop_reason == .end_turn
	assert stream.next() == none
}

fn test_json_numbers_retain_exact_lexemes_at_every_depth() {
	for raw in ['9007199254740993', '18446744073709551615', '-9223372036854775808', '1.0', '1e0',
		'-0.0', '0.12345678901234567890'] {
		value := json_value(raw.clone())
		assert value.text == raw
	}
	raw := '{"_type":"provider","nested":[{"index":9007199254740993,"value":18446744073709551615},{"negative":-9223372036854775808,"fraction":1.0000000000000001}]}'
	value := json_value(raw.clone())
	fields := value.object() or { panic(err) }
	assert fields['_type'].as_string() or { '' } == 'provider'
	items := fields['nested'].array() or { panic(err) }
	first := items[0].object() or { panic(err) }
	assert first['index'].as_u64() or { 0 } == u64(9007199254740993)
	assert first['value'].as_u64() or { 0 } == u64(18446744073709551615)
	second := items[1].object() or { panic(err) }
	assert second['negative'].text == '-9223372036854775808'
	assert second['fraction'].text == '1.0000000000000001'
	assert json_value(value.text.clone()).text == value.text
}

fn test_wire_numbers_keep_integer_boundaries_and_reject_float_indices() {
	for index in ['1.0', '1e0', '-1.0', '9223372036854775808'] {
		raw := '{"choices":[{"delta":{"tool_calls":[{"index":${index}}]}}]}'
		if _ := decode_response(&raw) {
			assert false, raw
		}
	}
	for index in ['1.0', '1e0', '4294967296'] {
		raw := '{"choices":[{"index":${index}}]}'
		if _ := decode_response(&raw) {
			assert false, raw
		}
	}
	value := wire('{"choices":[{"delta":{"tool_calls":[{"index":9007199254740993}]}}],"usage":{"prompt_tokens":18446744073709551615,"completion_tokens":9007199254740993}}')
	delta := value.choices[0].delta or { panic('delta') }
	calls := delta.tool_calls or { panic('calls') }
	assert calls[0].index or { 0 } == u64(9007199254740993)
	usage := value.usage or { panic('usage') }
	assert usage.prompt_tokens or { 0 } == u64(18446744073709551615)
	assert usage.completion_tokens or { 0 } == u64(9007199254740993)
	raw := '{"error":{"message":"numeric code","code":9007199254740993}}'
	response := decode_response(&raw) or { panic(err) }
	problem := response.error or { panic('error') }
	assert problem.code or { '' } == '9007199254740993'
}

fn test_reasoning_indices_above_float_precision_do_not_merge() {
	mut accumulator := ReasoningDetailsAccumulator{}
	_ := accumulator.push(json_value('[{"index":9007199254740992,"text":"first"}]'))
	result := accumulator.push(json_value('[{"index":9007199254740993,"text":"second"}]')) or { panic('details') }
	items := result.array() or { panic(err) }
	assert items.len == 2
	first := items[0].object() or { panic(err) }
	second := items[1].object() or { panic(err) }
	assert first['text'].as_string() or { '' } == 'first'
	assert second['text'].as_string() or { '' } == 'second'
}

fn test_json_validation_retains_string_escapes_and_rejects_bad_structure() {
	value := json_value(r'{"path":"a\\b\"c","unicode":"\u2764","nested":[true,false,null,{"value":2}]}')
	fields := value.object() or { panic(err) }
	assert fields['path'].as_string() or { '' } == 'a\\b"c'
	assert fields['unicode'].as_string() or { '' } == '❤'
	for raw in ['', '[1,]', '{"a":1,}', '{"a" 1}', '[1 2]', '1 2', '01', '1.', '1e', '1e999',
		'truefalse', '"unterminated', r'"\x"', '{"a":1}junk'] {
		if _ := parse_json(&raw) {
			assert false, raw
		}
	}
}
