// vtest vflags: -ownership
module languageconfig

import sync.arc
import os

fn decode_fixture(source &string) !LanguageConfig {
	if *source != 'name = "Example"' { return error('invalid fixture TOML') }
	return LanguageConfig{ name: 'Example'.to_owned(), matcher: arc.new(LanguageMatcher{ path_suffixes: ['ex'.to_owned()] }) }
}

fn compile_fixture(source &string) !Regex {
	if source.contains('[') { return error('invalid pattern') }
	return Regex{ source: source.clone() }
}

fn decode_invalid_utf8_must_not_run(_ &string) !LanguageConfig {
	panic('invalid UTF-8 reached the TOML decoder')
}

fn decode_unicode_fixture(source &string) !LanguageConfig {
	if *source != 'name = "Café λ 😀"' { return error('invalid Unicode fixture TOML') }
	return LanguageConfig{name: 'Café λ 😀'.to_owned(), matcher: arc.new(LanguageMatcher{})}
}

fn test_defaults_and_shared_matcher_clone() {
	config := default_config()
	assert config.auto_indent_using_last_non_empty_line
	assert config.name == '' && config.tab_size == none && config.soft_wrap == none
	assert config.matcher.get().path_suffixes.len == 0
	copy := config.clone()
	assert arc.ptr_eq(&copy.matcher, &config.matcher)
	assert config.matcher.strong_count() == 2
}

fn test_decoder_propagates_input_and_errors_without_consuming_source() {
	source := 'name = "Example"'.to_owned()
	config := from_toml(&source, decode_fixture)!
	assert config.name == 'Example'
	assert source == 'name = "Example"'
	assert config.matcher.get().path_suffixes[0] == 'ex'
	if _ := from_toml(&source, missing_toml_decoder) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}

fn test_load_rejects_invalid_utf8_before_decoder_and_accepts_valid_unicode() {
	path := os.join_path(os.temp_dir(), 'languageconfig-load-${os.getpid()}.toml')
	defer { os.rm(path) or {} }
	invalid := [u8(0xff), 0xc3, 0x28].bytestr()
	os.write_file(path, invalid)!
	if config := load(&path, decode_invalid_utf8_must_not_run) {
		drop_owned(config)
		assert false, 'invalid UTF-8 must fail before decoding'
	} else {
		assert err.msg() == 'stream did not contain valid UTF-8'
	}
	os.write_file(path, 'name = "Café λ 😀"')!
	config := load(&path, decode_unicode_fixture)!
	assert config.name == 'Café λ 😀'
}

fn test_matcher_total_order_and_optional_patterns() {
	plain := LanguageMatcher{ path_suffixes: ['rs'], modeline_aliases: ['rust'] }
	pattern := LanguageMatcher{ path_suffixes: ['rs'], first_line_pattern: Regex{ source: '^#!' }, modeline_aliases: ['rust'] }
	later := LanguageMatcher{ path_suffixes: ['rs'], first_line_pattern: Regex{ source: '^#!' }, modeline_aliases: ['rusty'] }
	assert plain.cmp(&pattern) == -1
	assert pattern.cmp(&plain) == 1
	assert pattern.partial_cmp(&later)? == -1
	assert later.eq(&later)
	assert !pattern.eq(&later)
}

fn test_legacy_block_comments_and_bracket_scope_alignment() {
	legacy := deserialize_block_comment(LegacyBlockComment{ start: arc.new('/*'.to_owned()), end: arc.new('*/'.to_owned()) })
	assert *legacy.start.get() == '/*' && *legacy.end.get() == '*/'
	assert legacy.tab_size == 0 && *legacy.prefix.get() == ''
	modern := deserialize_block_comment(BlockCommentObject{ start: arc.new('/**'.to_owned()), end: arc.new('*/'.to_owned()), prefix: arc.new('*'.to_owned()), tab_size: 1 })
	assert modern.tab_size == 1 && *modern.prefix.get() == '*'
	brackets := deserialize_brackets([
		BracketPairContent{ bracket_pair: BracketPair{ start: '(', end: ')' }, not_in: ['string'] },
		BracketPairContent{ bracket_pair: BracketPair{ start: '«', end: '»' }, not_in: ['comment'] },
	])
	assert brackets.is_closing_brace(`)`)
	assert brackets.is_closing_brace(`»`)
	assert !brackets.is_closing_brace(`(`)
	assert brackets.disabled_scopes_by_bracket_ix[1][0] == 'comment'
}

fn test_overrides_snapshot_selected_storage_and_remove_explicitly() {
	original := 'original'.to_owned()
	configured := set_override('configured'.to_owned())
	inherited := default_override[string]()
	removed := Override[string]{ remove: true }
	assert (override_as_option[string](&configured, &original)?) == 'configured'
	assert (override_as_option[string](&inherited, &original)?) == 'original'
	assert override_as_option[string](&removed, &original) == none
	assert (override_as_option[string](none, &original)?) == 'original'
	assert configured.values[0] == 'configured' && original == 'original'
}

fn test_regex_adapters_preserve_absence_and_fail_atomically() {
	value := deserialize_regex('pattern'.to_owned(), compile_fixture)!
	assert (value.value or { panic('missing') }).source == 'pattern'
	absent := deserialize_regex(none, compile_fixture)!
	assert absent.value == none
	regex := Regex{ source: 'abc'.to_owned() }
	assert serialize_regex(&regex)? == 'abc'
	assert serialize_regex(none) == none
	patterns := deserialize_regex_vec(['one', 'two'], compile_fixture)!
	assert patterns.len == 2 && patterns[1].source == 'two'
	if _ := deserialize_regex_vec(['one', '['], compile_fixture) {
		assert false
	} else {
		assert err.msg() == 'invalid pattern'
	}
	assert regex_json_schema() == '{"type":"string"}'
	assert regex_vec_json_schema() == '{"type":"array","items":{"type":"string"}}'
}

fn retained_snapshot() string {
	original := 'fallback'.to_owned()
	configured := set_override('retained'.to_owned())
	return override_as_option[string](&configured, &original) or { panic('missing') }
}

fn test_owned_override_snapshot_outlives_sources_and_clones_shared_owners() {
	value := retained_snapshot()
	assert value == 'retained'
	original := [arc.new('shared'.to_owned())]
	inherited := default_override[[]arc.Arc[string]]()
	snapshot := override_as_option[[]arc.Arc[string]](&inherited, &original) or { panic('missing') }
	assert arc.ptr_eq(&original[0], &snapshot[0])
	assert original[0].strong_count() == 2
}

fn test_soft_wrap_serde_names_and_legacy_alias() {
	for name in ['none', 'prefer_line', 'editor_width', 'bounded'] {
		mode := deserialize_soft_wrap(&name)!
		assert mode.serialize() == name
	}
	legacy := 'preferred_line_length'
	assert deserialize_soft_wrap(&legacy)!.serialize() == 'bounded'
	invalid := 'EditorWidth'
	if _ := deserialize_soft_wrap(&invalid) {
		assert false
	} else {
		assert err.msg().contains(invalid)
	}
}

fn test_bracket_surround_wire_default_and_explicit_false() {
	assert !BracketPair{}.surround
	brackets := deserialize_brackets([
		BracketPairContent{
			bracket_pair: deserialize_bracket_pair('/*'.to_owned(), '*/'.to_owned(), true, none, true)
		},
		BracketPairContent{
			bracket_pair: deserialize_bracket_pair('«'.to_owned(), '»>'.to_owned(), false, false, false)
			not_in: ['string'.to_owned(), 'comment'.to_owned()]
		},
	])
	assert brackets.pairs[0].surround && brackets.pairs[0].newline
	assert !brackets.pairs[1].surround && !brackets.pairs[1].close
	assert brackets.disabled_scopes_by_bracket_ix[0].len == 0
	assert brackets.disabled_scopes_by_bracket_ix[1][1] == 'comment'
	assert brackets.is_closing_brace(`»`)
	assert !brackets.is_closing_brace(`>`)
}
