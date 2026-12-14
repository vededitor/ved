module languagecontent

import sync.arc

struct DefaultProvider { provider EditPredictionProvider }

fn test_provider_defaults_labels_aliases_and_enum_wire() {
	assert DefaultProvider{}.provider.display_name() or { '' } == 'GitHub Copilot'
	assert EditPredictionProvider.none_.display_name() == none
	for provider in edit_prediction_provider_variants() {
		wire := provider.to_json()
		assert edit_prediction_provider_from_json(&wire) or { panic(err) } == provider
	}
	auto := '"auto"'
	eager := '"eager_preview"'
	line := '"preferred_line_length"'
	assert edit_predictions_mode_from_json(&auto) or { panic(err) } == .subtle
	assert edit_predictions_mode_from_json(&eager) or { panic(err) } == .eager
	assert soft_wrap_from_json(&line) or { panic(err) } == .bounded
	assert LineEndingSetting.prefer_lf.serde_name() == 'prefer_lf'
	assert line_ending_setting_variant_names() == ['Detect', 'Prefer LF', 'Prefer CRLF', 'Enforce LF', 'Enforce CRLF']
	type_name := 'type'
	wrong_case := 'Type'
	assert inlay_hint_kind_from_name(&type_name) or { panic('missing') } == .type_hint
	assert inlay_hint_kind_from_name(&wrong_case) == none
	assert InlayHintKind.parameter.name() == 'parameter'
}

fn test_formatter_untagged_wire_and_owned_conversion() {
	raw := '[{"language_server":{"name":null}},"language_server","prettier",{"language_server":{"name":"ruff"}},{"external":{"command":"fmt","arguments":["--stdin"]}},{"code_action":"source.fixAll"}]'
	list := formatter_list_from_json(&raw) or { panic(err) }
	view := list.as_ref()
	assert view.len == 6 && !list.is_single
	assert (*view)[0].language_server.kind == .current
	assert (*view)[3].language_server.name == 'ruff'
	assert (*view)[4].command == 'fmt'
	assert (*view)[5].action == 'source.fixAll'
	wire := list.to_json()
	copy := formatter_list_from_json(&wire) or { panic(err) }
	assert copy.to_json() == wire
	default_list := default_formatter_list()
	assert default_list.is_single && (*default_list.as_ref())[0].kind == .auto
	empty := '[]'
	assert (formatter_list_from_json(&empty) or { panic(err) }).as_ref().len == 0
	specifier := specifier_from_variant(LanguageServerVariantContent{is_specific: true, name: 'owned'.to_owned()})
	variant := specifier.into_variant()
	assert variant.is_specific && (variant.name or { '' }) == 'owned'
	current := specifier_from_variant(LanguageServerVariantContent{is_specific: true})
	assert current.to_json() == '"language_server"'
	no_args := '{"external":{"command":"fmt"}}'
	assert (formatter_from_json(&no_args) or { panic(err) }).to_json() == '{"external":{"command":"fmt","arguments":null}}'
}

fn test_invalid_formatters_do_not_silently_become_auto() {
	for raw in ['{}', 'null', '"unknown"', '{"external":{}}', '{"external":{"command":1}}',
		'{"code_action":false}', '{"language_server":null}', '{"language_server":{"name":true}}'] {
		if _ := formatter_from_json(&raw) { assert false, raw }
	}
	raw := '{"formatter":{},"hard_tabs":true}'
	parsed := parse_language_settings_content(&raw)
	assert !parsed.success && parsed.has_value() && parsed.issues.len == 1
	settings := parsed.clone_value() or { panic('missing settings') }
	assert settings.formatter == none && (settings.hard_tabs or { false })
}

fn name_scope() arc.Weak[SharedName] {
	name := '!!rust-analyzer'.to_owned()
	server := language_server_from_str(&name)
	assert server.disabled && *server.name() == '!rust-analyzer'
	assert server.serialize() == '"!!rust-analyzer"'
	assert server.name_owners() == 1
	weak := server.weak_name()
	copy := server.clone()
	assert copy.name_owners() == 2 && server.name_owners() == 2
	return weak
}

fn test_shared_server_names_release_exactly_at_last_owner() {
	weak := name_scope()
	assert weak.upgrade() == none
	for raw in ['"rust-analyzer"', '"!rust-analyzer"', '"!"', '""', '"..."'] {
		server := deserialize_language_server(&raw) or { panic(err) }
		assert server.serialize() == raw
	}
}

fn test_model_string_is_borrowed_or_moved_explicitly() {
	model := ollama_model_name('qwen'.to_owned())
	assert *model.as_ref() == 'qwen'
	copy := model.clone()
	name := copy.into_string()
	assert name == 'qwen' && *model.as_ref() == 'qwen'
	wire := model.to_json()
	decoded := ollama_model_name_from_json(&wire) or { panic(err) }
	assert *decoded.as_ref() == 'qwen'
}

fn test_global_merge_preserves_existing_per_language_server_lists() {
	defaults := '{"tab_size":4,"language_servers":["global"],"languages":{"TypeScript":{"tab_size":8,"language_servers":["!ts","vtsls","..."]},"JSON":{"tab_size":2}}}'
	user := '{"tab_size":3,"language_servers":["new-global"],"languages":{"Go":{"hard_tabs":true}}}'
	mut value := all_language_settings_content_from_json(&defaults) or { panic(err) }
	incoming := all_language_settings_content_from_json(&user) or { panic(err) }
	incoming_before := incoming.to_json()
	value.merge_from(&incoming)
	assert (value.defaults.tab_size or { panic('missing') }).value == 3
	assert (value.languages.values['TypeScript'].tab_size or { panic('missing') }).value == 3
	ts_settings := value.languages.values['TypeScript'].clone()
	ts := clone_optional_servers(&ts_settings) or { panic('missing') }
	assert ts.len == 3 && ts[0].disabled && *ts[1].name() == 'vtsls'
	assert value.languages.values['JSON'].language_servers == none
	assert value.languages.values['Go'].language_servers == none
	assert (value.languages.values['Go'].hard_tabs or { false })
	assert incoming.to_json() == incoming_before
}

fn test_language_specific_overrides_win_without_inheriting_global_servers() {
	defaults := '{"language_servers":["old"],"tab_size":4,"languages":{"TypeScript":{"language_servers":["!ts","vtsls"]}}}'
	user := '{"tab_size":2,"language_servers":["global"],"languages":{"TypeScript":{"language_servers":["ts"],"tab_size":8},"Python":{"language_servers":["pyright"]},"New":{"show_completions_on_input":false}}}'
	mut value := all_language_settings_content_from_json(&defaults) or { panic(err) }
	incoming := all_language_settings_content_from_json(&user) or { panic(err) }
	value.merge_from(&incoming)
	ts_settings := value.languages.values['TypeScript'].clone()
	ts := clone_optional_servers(&ts_settings) or { panic('missing') }
	assert ts.len == 1 && !ts[0].disabled && *ts[0].name() == 'ts'
	assert (value.languages.values['TypeScript'].tab_size or { panic('missing') }).value == 8
	assert value.languages.values['New'].language_servers == none
	assert (value.languages.values['New'].tab_size or { panic('missing') }).value == 2
	assert !(value.languages.values['New'].show_completions_on_input or { true })
}

fn test_splicing_extending_and_nested_maps_merge_with_source_semantics() {
	defaults := '{"edit_predictions":{"disabled_globs":["a","b"]},"file_types":{"Rust":["*.rs"]},"edit_predictions_disabled_in":["comment"],"tasks":{"variables":{"a":"one","keep":"yes"}},"prettier":{"plugins":["a"],"nested":{"keep":1,"replace":1},"array":[1,2]}}'
	user := '{"edit_predictions":{"disabled_globs":["b","...","c","..."]},"file_types":{"Rust":["*.rs","*.rust"],"V":["*.v"]},"edit_predictions_disabled_in":["string","..."],"tasks":{"variables":{"a":"two","b":"new"}},"prettier":{"plugins":["b","a"],"nested":{"replace":2},"array":[3]}}'
	mut value := all_language_settings_content_from_json(&defaults) or { panic(err) }
	incoming := all_language_settings_content_from_json(&user) or { panic(err) }
	value.merge_from(&incoming)
	predictions := (value.edit_predictions or { panic('missing') }).clone()
	assert (predictions.disabled_globs or { panic('missing') }).clone().values == ['b','a','c']
	assert (value.defaults.edit_predictions_disabled_in or { panic('missing') }).clone().values == ['string','comment']
	tasks := (value.defaults.tasks or { panic('missing') }).clone()
	variables := (tasks.variables or { panic('missing') }).clone()
	assert variables['a'] == 'two' && variables['keep'] == 'yes' && variables['b'] == 'new'
	prettier := (value.defaults.prettier or { panic('missing') }).clone()
	assert (prettier.plugins or { panic('missing') }).clone().values == ['a','b']
	options := (prettier.options or { panic('missing') }).clone()
	nested_raw := options['nested'].raw.clone()
	nested := json_map_from_json(&nested_raw) or { panic(err) }
	assert nested['keep'].raw == '1' && nested['replace'].raw == '2'
	assert options['array'].raw == '[3]'
	file_types := (value.file_types or { panic('missing') }).clone()
	entries := file_types.into_iter()
	mut found := 0
	for item in entries {
		if item.name.get().text == 'Rust' { assert item.patterns.values == ['*.rs','*.rust']; found++ }
	}
	assert found == 1 && file_types.entries.len == 2
}

fn file_map_scope() arc.Weak[SharedName] {
	mut value := FileTypeMap{}
	value.insert('Rust'.to_owned(), extending_set(['*.rs'.to_owned(), '*.rs'.to_owned()]))
	weak := value.entries[0].name.downgrade()
	copy := value.clone()
	assert value.entries[0].name.strong_count() == 2
	entries := value.into_iter()
	assert entries.len == 1
	assert (*entries)[0].name.strong_count() == 2 && (*entries)[0].patterns.values == ['*.rs']
	assert copy.entries.len == 1
	return weak
}

fn test_file_type_iterator_borrows_and_shared_keys_drop() {
	weak := file_map_scope()
	assert weak.upgrade() == none
}

fn test_fallible_options_retain_valid_neighbors_and_report_paths() {
	raw := '{"tab_size":0,"hard_tabs":true,"inlay_hints":{"enabled":true,"edit_debounce_ms":-1},"prettier":{"allowed":false,"semi":false,"tabWidth":4},"file_types":{"Rust":[3]},"languages":{"V":{"tab_size":8,"use_autoclose":"bad"}}}'
	parsed := parse_all_language_settings_content(&raw)
	assert !parsed.success && parsed.has_value() && parsed.issues.len == 4
	value := parsed.clone_value() or { panic('missing') }
	assert value.defaults.tab_size == none && value.file_types == none
	assert value.defaults.hard_tabs or { false }
	hints := (value.defaults.inlay_hints or { panic('missing') }).clone()
	assert hints.enabled or { false }
	assert hints.edit_debounce_ms == none
	assert (value.languages.values['V'].tab_size or { panic('missing') }).value == 8
	prettier := (value.defaults.prettier or { panic('missing') }).clone()
	options := (prettier.options or { panic('missing') }).clone()
	assert options['semi'].raw == 'false' && options['tabWidth'].raw == '4'
	if _ := all_language_settings_content_from_json(&raw) { assert false }
}

fn test_numeric_limits_unicode_and_omitted_none() {
	raw := '{"tab_size":4294967295,"wrap_guides":[18446744073709551615],"whitespace_map":{"space":"•","tab":"→"},"completions":{"lsp_fetch_timeout_ms":18446744073709551615}}'
	value := language_settings_content_from_json(&raw) or { panic(err) }
	assert (value.tab_size or { panic('missing') }).value == 0xffffffff
	assert (value.wrap_guides or { panic('missing') })[0] == u64(0xffffffffffffffff)
	assert (value.whitespace_map or { panic('missing') }).clone().space or { rune(0) } == `•`
	encoded := value.to_json()
	assert !encoded.contains('"hard_tabs"')
	for invalid in ['{"tab_size":0}', '{"tab_size":1.0}', '{"tab_size":4294967296}', '{"tab_size":-1}', '{"whitespace_map":{"space":"ab"}}'] {
		if _ := language_settings_content_from_json(&invalid) { assert false, invalid }
	}
	type_name := 'LanguageSettingsContent'
	schema := json_schema(&type_name) or { panic(err) }
	assert schema.contains('"maximum":128')
}

fn test_lenient_parser_duplicate_rules_and_bad_json() {
	raw := '{/*setting*/"hard_tabs":true,"debuggers":["lldb",],}'
	parsed := parse_language_settings_content(&raw)
	assert parsed.success && parsed.has_value()
	duplicates := '{"hard_tabs":false,"hard_tabs":true}'
	if _ := language_settings_content_from_json(&duplicates) { assert false }
	flattened := all_language_settings_content_from_json(&duplicates) or { panic(err) }
	assert flattened.defaults.hard_tabs or { false }
	nested_duplicates := '{"languages":{"V":{"hard_tabs":false,"hard_tabs":true}}}'
	nested := all_language_settings_content_from_json(&nested_duplicates) or { panic(err) }
	assert nested.languages.values['V'].hard_tabs or { false }
	for invalid in ['{"x":"\\uD800"}', '{"x":01}', '{"x":1e9999}', '{"x":tru}', '{"x":1} trailing'] {
		assert !parse_all_language_settings_content(&invalid).has_value(), invalid
	}
}

fn test_derived_equality_compares_server_text_and_unordered_sets() {
 a := new_language_server('rust-analyzer'.to_owned())
 b := new_language_server('rust-analyzer'.to_owned())
 assert a == b
 assert a != new_disabled_language_server('rust-analyzer'.to_owned())
 assert extending_set(['a','b']) == extending_set(['b','a'])
 mut map_a := FileTypeMap{}
 mut map_b := FileTypeMap{}
 map_a.insert('Rust'.to_owned(), extending_set(['*.rs','*.rust']))
 map_b.insert('Rust'.to_owned(), extending_set(['*.rust','*.rs']))
 assert map_a == map_b
}

fn test_arbitrary_prettier_json_equality_preserves_number_types() {
 first := '{"nested":{"n":18446744073709551615},"text":"a","list":[true,1.0]}'
 second := '{"list":[true,1e0],"text":"\\u0061", "nested":{"n":18446744073709551615}}'
 a := json_value_from_json(&first) or {panic(err)}
 b := json_value_from_json(&second) or {panic(err)}
 assert a == b
 one := '1'
 float_one := '1.0'
 assert (json_value_from_json(&one) or {panic(err)}) != (json_value_from_json(&float_one) or {panic(err)})
}
