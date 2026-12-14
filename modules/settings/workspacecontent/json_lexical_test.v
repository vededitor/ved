// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module workspacecontent

fn json_lexical_value(raw &string) !string {
	document := '{"window_title_format":' + *raw + '}'
	value := workspace_settings_content_from_json(&document)!
	return json_lexical_title(&value)
}

fn json_lexical_title(value &WorkspaceSettingsContent) !string {
	if text := value.window_title_format { return text.clone() }
	return error('missing decoded title')
}

fn test_json_lexical_rejects_controls_bad_escapes_surrogates_and_utf8() {
	invalid := [
		'"line\nbreak"',
		'"nul\x00byte"',
		'"tab\tbyte"',
		'"return\rbyte"',
		r'"\q"',
		r'"\u12xz"',
		r'"\u12"',
		r'"\U1234"',
		r'"\uD800"',
		r'"\uDC00"',
		r'"\uD800\uE000"',
		r'"\uD800\uD800"',
		r'"\uD800\u0041"',
		r'"\uD800x"',
		'"' + [u8(0xff)].bytestr() + '"',
		'"' + [u8(0xc0), 0xaf].bytestr() + '"',
		'"' + [u8(0xed), 0xa0, 0x80].bytestr() + '"',
	]
	for raw in &invalid {
		if _ := json_lexical_value(raw) {
			assert false, 'accepted invalid JSON string'
		}
	}
}

fn test_json_lexical_accepts_pairs_escaped_controls_and_unicode_boundaries() {
	pair := r'"\uD83D\uDE00"'
	assert json_lexical_value(&pair) or { panic(err) } == '😀'
	nul := r'"a\u0000b"'
	assert json_lexical_value(&nul) or { panic(err) } == 'a\x00b'
	escapes := r'"\"\\\/\b\f\n\r\t"'
	assert json_lexical_value(&escapes) or { panic(err) } == [u8(34), 92, 47, 8, 12, 10, 13, 9].bytestr()
	literal_escape := r'"\\uD800"'
	assert json_lexical_value(&literal_escape) or { panic(err) } == r'\uD800'
	boundaries := r'"\uD7FF\uE000\uFFFF"'
	assert (json_lexical_value(&boundaries) or { panic(err) }).runes() == [
		rune(0xd7ff),
		0xe000,
		0xffff,
	]
	unicode := '"café日本\u0085"'
	assert json_lexical_value(&unicode) or { panic(err) } == 'café日本\u0085'
}

fn test_json_lexical_checks_object_keys_and_ignored_nested_values() {
	for invalid in ['{"bad\nkey":null}', '{"bad\x00key":null}', r'{"\uD800\uE000":null}',
		r'{"ignored":{"nested":"\uDC00"}}'] {
		if _ := json_root_span(&invalid) {
			assert false, 'accepted invalid object key or nested string'
		}
	}
	valid := r'{"\uD83D\uDE00":"\u0000"}'
	span := json_root_span(&valid) or { panic(err) }
	assert span.end == valid.len
}
