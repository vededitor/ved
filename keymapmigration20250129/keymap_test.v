// vtest vflags: -ownership
module keymapmigration20250129

fn test_every_array_and_string_rule() {
	query := Query{capture_indexes: {'array': u32(0), 'action_name': 1, 'argument': 2}}
	assert transform_array.len == 49
	for key, value in transform_array {
		parts := key.split('\x00')
		text := parts[0] + ' ' + parts[1]
		mat := QueryMatch{captures: [Capture{0, ByteRange{0, text.len}}, Capture{1, ByteRange{0, parts[0].len}}, Capture{2, ByteRange{parts[0].len + 1, text.len}}]}
		replacement := replace_array_with_single_string(&text, &mat, &query) or { panic(key) }
		assert replacement.text == '"${value}"'
		assert replacement.range.end == text.len
	}
	for key, value in string_replace {
		mat := QueryMatch{captures: [Capture{1, ByteRange{0, key.len}}]}
		replacement := replace_string_action(&key, &mat, &query) or { panic(key) }
		assert replacement.text == value
	}
}

fn test_object_rules_and_contexts() {
	query := Query{capture_indexes: {'array': u32(0), 'action_name': 1, 'argument_key': 2, 'argument_value': 3}}
	assert unwrap_objects.len == 11
	for key, value in unwrap_objects {
		parts := key.split('\x00')
		text := parts[0] + ' ' + parts[1] + ' {}'
		key_start := parts[0].len + 1
		value_start := key_start + parts[1].len + 1
		mat := QueryMatch{captures: [Capture{0, ByteRange{0, text.len}}, Capture{1, ByteRange{0, parts[0].len}}, Capture{2, ByteRange{key_start, value_start - 1}}, Capture{3, ByteRange{value_start, text.len}}]}
		replacement := replace_action_argument_object_with_single_value(&text, &mat, &query) or { panic(key) }
		assert replacement.text == '["${value}", {}]'
	}
	context := 'Editor && inline_completion && inline_completion_requires_modifier'
	cq := Query{capture_indexes: {'context_predicate': u32(0)}}
	cm := QueryMatch{captures: [Capture{0, ByteRange{0, context.len}}]}
	changed := rename_context_key(&context, &cm, &cq) or { panic('context') }
	assert changed.text == 'Editor && edit_prediction && edit_prediction_requires_modifier'
}

fn test_invalid_captures_and_utf8_ranges() {
	text := 'é'
	assert source_text(&text, ByteRange{1, 2}) == none
	assert source_text(&text, ByteRange{0, 1}) == none
	assert source_text(&text, ByteRange{-1, 2}) == none
	assert source_text(&text, ByteRange{0, 3}) == none
	assert source_text(&text, ByteRange{0, 2})? == 'é'
	query := Query{}
	mat := QueryMatch{}
	for pattern in keymap_patterns { assert apply_pattern(pattern, &text, &mat, &query) == none }
	context := 'Editor'
	cq := Query{capture_indexes: {'context_predicate': u32(0)}}
	cm := QueryMatch{captures: [Capture{0, ByteRange{0, context.len}}]}
	assert rename_context_key(&context, &cm, &cq) == none
}
