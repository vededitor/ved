// vtest vflags: -ownership
module settingsjson

fn decoded(raw string) JsonValue { return parse_json_with_comments(&raw) or { panic(err) } }
fn changed(raw string, path []string, value ?JsonValue) string {
	mut text := Text{value: raw}
	if replacement := value {
		edit := replace_value_in_json_text(&text.value, &path, 4, &replacement, none)
		edit.apply(mut text)
	} else {
		edit := replace_value_in_json_text(&text.value, &path, 4, none, none)
		edit.apply(mut text)
	}
	return text.value.clone()
}
fn test_object_replacements_preserve_comments_and_spacing() {
	input := '{\n    // keep\n    "a": 1,\n    "b": 2 // tail\n}'
	assert changed(input.clone(), ['b'], json_number('3')) == '{\n    // keep\n    "a": 1,\n    "b": 3 // tail\n}'
	assert changed('{"a": 1, "b": 2}', ['b'], none) == '{"a": 1}'
	assert changed('{"a": 1, "b": 2}', ['a'], none) == '{"b": 2}'
	assert changed('{"a": 1}', ['new'], json_bool(true)) == '{"new": true, "a": 1}'
	assert changed('{}', ['new'], json_string('value')) == '{\n    "new": "value"\n}\n'
	assert changed('{"a": {"b": 1}}', ['a', 'b'], json_number('2')) == '{"a": {"b": 2}}'
	assert changed('{"a": 1,\u00a0"b": 2}', ['b'], none) == '{"a": 1}'
	assert changed('{"a": 1,\u2003"b": 2}', ['a'], none) == '{"b": 2}'
}
fn test_array_replacement_append_and_first_removal() {
	assert changed('{"a": [1, 2, 3]}', ['a', '#1'], json_number('9')) == '{"a": [1, 9, 3]}'
	assert changed('{"a": [1, 2, 3]}', ['a', '#0'], none) == '{"a": [2, 3]}'
	assert changed('{"a": [1, 2, 3]}', ['a', '#1'], none) == '{"a": [1, 3]}'
	assert changed('{"a": [1, 2]}', ['a', '#99'], json_number('3')) == '{"a": [1, 2, 3]}'
	assert changed('{"a": []}', ['a', '#0'], json_number('3')) == '{"a": [3]}'
	assert changed('{"a": 0}', ['a', '#0'], json_number('3')) == '{"a": [\n     3\n ]}'
	assert changed('{"a": [\n    1,\n    2\n]}', ['a', '#0'], none) == '{"a": [\n    2\n]}'
}
fn test_update_diffs_keep_unchanged_comments() {
	mut text := Text{value: '{\n    "a": 1, // keep\n    "b": 2\n}'}
	old := decoded('{"a":1,"b":2}')
	new_value := decoded('{"a":1,"b":3,"c":4}')
	mut path := []string{}
	mut edits := []Edit{}
	update_value_in_json_text(mut text, mut path, 4, &old, &new_value, mut edits)
	assert text.value.contains('// keep')
	assert edits.len == 2 && path.len == 0
	parsed := parse_json_with_comments(&text.value) or { panic(err) }
	assert parsed.equals(&new_value)
}
fn test_ranges_renames_and_indent_inference() {
	text := '{\n  "nested": {"name": 1},\n  "x": 2\n}'
	path := ['nested', 'name']
	range := find_value_range_in_json_text(&text, &path) or { panic('missing range') }
	assert text[range.start..range.end] == '1'
	value := json_number('9')
	key := 'renamed'
	edit := replace_value_in_json_text(&text, &path, 2, &value, &key)
	mut updated := Text{value: text.clone()}
	edit.apply(mut updated)
	assert updated.value.contains('"renamed": 9')
	assert infer_json_indent_size(&text) == 2
	compact := '{"a":1}'
	assert infer_json_indent_size(&compact) == 2
}
fn test_lenient_parser_and_value_construction() {
	value := decoded('{/* a */"x":[true, null, "\\uD83D\\uDE00",],}')
	assert value.children[0].children[2].text == '😀'
	for bad in ['{} {}', '[1,,2]', '"\\uD800"', '{"x":1 /*'] {
		if _ := parse_json_with_comments(&bad) { assert false, bad }
	}
	path := ['a', '#2', 'b']
	number := json_number('1')
	constructed := construct_json_value(&path, &number)
	assert constructed.str() == '{"a":[{"b":1}]}'
	plus_index := '#+1'
	max_index := '#18446744073709551615'
	assert parse_index_key(&plus_index)? == 1
	assert parse_index_key(&max_index)? == u64(18446744073709551615)
	for invalid in ['#', '#+', '#-1', '#1_0', '#18446744073709551616'] {
		if _ := parse_index_key(&invalid) { assert false, invalid }
	}
}
fn test_error_cursor_restores_position() {
	mut cursor := SyntaxCursor{kind: 'ERROR', first_child_kind: ',', descendant_index: 7}
	comma := ','
	assert is_error_of_kind(mut cursor, &comma)
	assert cursor.descendant_index == 7
}

fn test_duplicate_keys_preserve_syntax_order_and_decode_last_value() {
	text := '{"a":1,"a":2}'
	path := ['a']
	range := find_value_range_in_json_text(&text, &path) or { panic('missing first duplicate key') }
	assert text[range.start..range.end] == '1'
	assert changed(text.clone(), path.clone(), json_number('9')) == '{"a":9,"a":2}'
	assert changed(text.clone(), path.clone(), none) == '{"a":2}'
	key := 'renamed'
	value := json_number('9')
	edit := replace_value_in_json_text(&text, &path, 4, &value, &key)
	mut renamed := Text{value: text.clone()}
	edit.apply(mut renamed)
	assert renamed.value == '{"renamed": 9,"a":2}'

	nested := '{"a":{"x":1},"a":{"x":2}}'
	nested_path := ['a', 'x']
	nested_range := find_value_range_in_json_text(&nested, &nested_path) or { panic('missing nested duplicate key') }
	assert nested[nested_range.start..nested_range.end] == '1'
	assert changed(nested.clone(), nested_path.clone(), json_number('9')) == '{"a":{"x":9},"a":{"x":2}}'

	// The source compares the raw serialized key spelling, not decoded equality.
	escaped := '{"\\u0061":1,"a":2}'
	escaped_range := find_value_range_in_json_text(&escaped, &path) or { panic('missing exact key spelling') }
	assert escaped[escaped_range.start..escaped_range.end] == '2'
	assert changed(escaped.clone(), path.clone(), json_number('9')) == '{"\\u0061":1,"a":9}'

	decoded_value := parse_json_with_comments(&text) or { panic(err) }
	assert decoded_value.keys == ['a']
	assert decoded_value.children.len == 1 && decoded_value.children[0].text == '2'
	escaped_value := parse_json_with_comments(&escaped) or { panic(err) }
	assert escaped_value.keys == ['a'] && escaped_value.children[0].text == '2'
}
