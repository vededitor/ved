module settingscontent

import modules.settings.languagecontent

// These adapters exist only in tests. Production requires a codec for each
// untranslated settings sibling instead of fabricating its settings fields.
struct TestSiblingCodecs {}

fn (_ TestSiblingCodecs) decode(kind ExternalKind, source &string, _ bool) !ExternalDecoded {
	_ = json_members(source, json_root_span(source)!)!
	return ExternalDecoded{ value: ExternalValue{ kind: kind, default_requested: false } }
}

fn (_ TestSiblingCodecs) encode(value &ExternalValue) string { return value.raw.clone() }

fn (_ TestSiblingCodecs) merge(value &ExternalValue, other &ExternalValue) ExternalValue {
	assert value.kind == other.kind
	return other.clone()
}

fn (_ TestSiblingCodecs) schema(_ ExternalKind) string { return '{"type":"object"}' }

struct TestStringCodec {}

struct TestEnumDefaults {
	hide   HideMouseMode
	motion ReduceMotionMode
}

fn (_ TestStringCodec) decode(source &string) !string { return string_from_json(source) }

fn (_ TestStringCodec) encode(value &string) string { return quote_text(value) }

fn (_ TestStringCodec) schema() string { return '{"type":"string"}' }

fn assert_audio_input_name(audio &AudioSettingsContent) {
	input := audio.input_audio_device or { panic('missing microphone') }
	assert *(input.as_ref() or { panic('missing device name') }) == 'microphone'
}

fn assert_digraph_names(base &VimSettingsContent) {
	names := base.custom_digraphs or { panic('missing digraphs') }
	assert *names.values['ab'].as_ref() == 'new'
	assert *names.values['cd'].as_ref() == 'keep'
}

fn test_unique_owner_transfer_and_shared_final_release() {
	mut unique := boxed(['alpha'.clone()])
	mut independent := unique.clone()
	independent.as_mut() << 'beta'.clone()
	assert unique.as_ref().len == 1
	assert independent.as_ref().len == 2
	transferred := independent.into_value()
	assert transferred == ['alpha', 'beta']
	unique.drop()
	mut boxed_native := boxed(shared_string('boxed native'.clone()))
	boxed_weak := boxed_native.as_ref().weak()
	boxed_copy := boxed_native.clone()
	assert boxed_native.as_ref().strong_count() == 2
	boxed_native.drop()
	mut boxed_payload := boxed_copy.into_value()
	assert boxed_payload.strong_count() == 1
	boxed_payload.drop()
	assert boxed_weak.upgrade() == none
	mut original := shared_string('owned'.clone())
	weak := original.weak()
	mut copies := SharedStringMap{}
	copies.insert('one'.clone(), original.clone())
	assert original.strong_count() == 2
	mut duplicate := copies.clone()
	assert original.strong_count() == 3
	copies.drop()
	assert original.strong_count() == 2
	duplicate.drop()
	assert original.strong_count() == 1
	original.drop()
	assert weak.upgrade() == none
}

fn test_collection_transfer_merge_order_and_idempotence() {
	mut list := extending_vec(['a'.clone(), 'a'.clone()])
	other := extending_vec(['b'.clone(), 'a'.clone()])
	list.merge_from(&other)
	assert list.into_values() == ['a', 'a', 'b', 'a']
	mut splice := splicing_vec(['b'.clone(), 'a'.clone(), 'c'.clone()])
	patch := splicing_vec(['a'.clone(), '...'.clone(), 'b'.clone(), 'd'.clone()])
	splice.merge_from(&patch)
	assert splice.values == ['a', 'b', 'c', 'd']
	replacement := splicing_vec(['d'.clone(), 'd'.clone()])
	splice.merge_from(&replacement)
	assert splice.values == ['d']
	mut ordered := extending_set(['b'.clone(), 'a'.clone(), 'b'.clone()])
	addition := extending_set(['a'.clone(), 'c'.clone()])
	ordered.merge_from(&addition)
	ordered.merge_from(&addition)
	assert ordered.values == ['b', 'a', 'c']
	assert ordered == extending_set(['c'.clone(), 'a'.clone(), 'b'.clone()])
}

fn test_collection_serde_and_scalar_parsers() {
	codec := TestStringCodec{}
	text := '["a","b","a"]'
	vector := extending_vec_from_json[string](&text, &codec) or { panic(err) }
	assert vector.to_json[string](&codec) == text
	set := extending_set_from_json[string](&text, &codec) or { panic(err) }
	assert set.to_json[string](&codec) == '["a","b"]'
	assert collection_json_schema[string](&codec, true).contains('"uniqueItems":true')
	assert splicing_vec_from_json(&text)!.to_json() == text
	mut saturated := saturating_bool(false)
	enabled := saturating_bool(true)
	disabled := saturating_bool(false)
	saturated.merge_from(&enabled)
	saturated.merge_from(&disabled)
	assert saturated.into_bool()
	assert saturated.to_json() == 'true'
	for input in ['12', '12ms', '  +12ms\n'] {
		assert delay_ms_from_str(&input)!.value == 12
	}
	for input in ['12 ms', '12msms', '-1', '18446744073709551616', ''] {
		if _ := delay_ms_from_str(&input) {
			assert false
		} else {
			assert err.msg() == 'failed to parse delay duration: ${input}'
		}
	}
	assert delay_ms(250).str() == '250ms'
	input_1 := '18446744073709551615'
	assert delay_ms_from_json(&input_1)!.value == u64(-1)
	input_2 := '1.0'
	if _ := delay_ms_from_json(&input_2) {
		assert false
	}
}

fn test_pixels_modal_widths_and_enum_serialized_names() {
	assert pixel_setting(1.235).str() == '1.24'
	assert pixel_setting(-1.235).str() == '-1.24'
	assert pixel_setting(4).str() == '4'
	assert pixel_setting(f32(3.4e38)).to_json() == 'null'
	input_3 := '-5'
	assert pixel_setting_from_json(&input_3)!.value == -5
	assert ModalWidthContent.small.to_pixels(400, 1600) == 400
	assert ModalWidthContent.medium.to_pixels(400, 1600) == 576
	assert ModalWidthContent.large.to_pixels(400, 1600) == 832
	assert ModalWidthContent.x_large.to_pixels(400, 1600) == 1088
	assert ModalWidthContent.full.to_pixels(400, 1600) == 1600
	assert ModalWidthContent.large.to_pixels(500, 300) == 500
	assert ModalWidthContent.x_large.to_json() == '"xlarge"'
	assert BaseKeymapContent.sublime_text.to_json() == '"SublimeText"'
	assert 'Sublime Text' in base_keymap_display_variants()
	assert TestEnumDefaults{}.hide == .on_typing_and_action
	assert TestEnumDefaults{}.motion == .off
}

fn test_root_recovers_optional_failures_and_strict_contract_rejects() {
	host := TestSiblingCodecs{}
	text := '{"auto_update":"bad","vim_mode":true,"modeline_lines":5,"markdown_preview":{"font_size":"bad","max_width":800}}'
	parsed := SettingsParser{}.parse_json(&text, &host)
	assert parsed.status.kind == .failed
	assert parsed.status.error.contains('auto_update')
	assert parsed.status.error.contains('font_size')
	settings := parsed.clone_value() or { panic('optional failures lost root settings') }
	assert settings.auto_update == none
	assert settings.vim_mode or { false }
	assert settings.modeline_lines or { 0 } == 5
	preview := settings.markdown_preview or { panic('lost partially valid preview') }
	assert preview.font_size == none
	assert (preview.max_width or { pixel_setting(0) }).value == 800
	if _ := SettingsParser{}.parse_json_with_comments(&text, &host) {
		assert false
	}
	broken := '{"profiles":{"bad":{"base":42}}}'
	failure := UserSettingsParser{}.parse_json(&broken, &host)
	assert !failure.has_value()
	assert failure.status.kind == .failed
}

fn test_jsonc_comments_trailing_input_optional_null_and_invalid_unknown_values() {
	host := TestSiblingCodecs{}
	text := '// settings\n{"auto_update":true, /* trailing */} trailing ignored by incremental parser'
	parsed := SettingsParser{}.parse_json(&text, &host)
	assert parsed.status.kind == .success
	settings := parsed.clone_value() or { panic('lost settings') }
	assert settings.auto_update or { false }
	if _ := SettingsParser{}.parse_json_with_comments(&text, &host) {
		assert false
	}
	input_4 := 'null'
	optional := OptionalSettingsParser{}.parse_json(&input_4, &host)
	assert optional.has_value()
	assert (optional.clone_value() or { panic('missing Some(None)') }).values.len == 0
	input_5 := '{'
	invalid := OptionalSettingsParser{}.parse_json(&input_5, &host)
	assert !invalid.has_value()
	for input in ['{"unknown":tru}', '{"unknown":[1,]}', '{"unknown":01}', '{"unknown":"\\q"}'] {
		if _ := settings_content_from_json(&input, &host) {
			assert false
		}
	}
}

fn test_flatten_duplicate_keys_and_struct_duplicates_keep_serde_contract() {
	host := TestSiblingCodecs{}
	input_6 := '{"auto_update":false,"auto_update":true,"telemetry":{"metrics":false,"metrics":true}}'
	root := settings_content_from_json(&input_6, &host)!
	assert root.auto_update or { false }
	assert (root.telemetry or { panic('missing telemetry') }).metrics or { false }
	input_7 := '{"metrics":false,"metrics":true}'
	if _ := telemetry_settings_content_from_json(&input_7, &host) {
		assert false
	}
	input_8 := '[]'
	assert tab_switcher_settings_content_from_json(&input_8, &host)!.show_file_preview == none
	input_9 := '[]'
	if _ := ssh_connection_from_json(&input_9, &host) {
		assert false
	}
}

fn test_defaults_omission_and_audio_borrowed_names() {
	host := TestSiblingCodecs{}
	defaults := default_telemetry_settings_content()
	assert defaults.diagnostics or { false }
	assert defaults.metrics or { false }
	assert !(defaults.anthropic_retention or { true })
	input_10 := '{}'
	parsed := telemetry_settings_content_from_json(&input_10, &host)!
	assert parsed.metrics == none
	assert parsed.to_json(&host) == '{}'
	assert TabSwitcherSettingsContent{}.to_json(&host) == '{"show_file_preview":null}'
	input_11 := '{"experimental.input_audio_device":"microphone","experimental.output_audio_device":null}'
	audio := audio_settings_content_from_json(&input_11, &host)!
	assert_audio_input_name(&audio)
	assert audio.output_audio_device == none
	assert audio.to_json(&host) == '{"experimental.input_audio_device":"microphone"}'
	mut clear := audio_input_device_name('microphone'.clone())
	empty := audio_input_device_name(none)
	clear.merge_from(&empty)
	assert *(clear.as_ref() or { panic('None must not erase inherited device') }) == 'microphone'
}

fn test_recursive_overrides_profiles_and_language_projection() {
	host := TestSiblingCodecs{}
	text := '{"vim_mode":true,"dev":{"auto_update":false},"linux":{"proxy":"local"},"profiles":{"work":{"settings":{"vim_mode":false}},"clean":{"base":"default"}},"languages":{"V":{"hard_tabs":true}}}'
	mut root := user_settings_content_from_json(&text, &host)!
	assert root.content.as_ref().vim_mode or { false }
	input_12 := 'dev'
	assert !((root.release_channel_overrides.get_by_key(&input_12) or { panic('missing dev override') }).auto_update or { true })
	input_13 := 'linux'
	assert root.release_channel_overrides.get_by_key(&input_13) == none
	input_14 := 'linux'
	assert (root.platform_overrides.get_by_key(&input_14) or { panic('missing linux override') }).proxy or { '' } == 'local'
	assert root.profiles.entries[0].name == 'work'
	assert root.profiles.entries[1].settings.base == .default_
	assert root.profiles.entries[1].settings.settings.as_ref().vim_mode == none
	mut content := root.content.as_mut()
	mut languages := content.languages_mut()
	assert (*languages)['V'].hard_tabs or { false }
	(*languages)['Rust'] = languagecontent.LanguageSettingsContent{ hard_tabs: false }
	assert root.content.as_ref().project.all_languages.languages.values.len == 2
	input_15 := '{"profiles":{"work":{"settings":{"auto_update":true}},"new":{}}}'
	patch := user_settings_content_from_json(&input_15, &host)!
	root.merge_from(&patch, &host)
	assert root.profiles.entries.map(it.name) == ['work', 'clean', 'new']
	assert root.profiles.entries[0].settings.settings.as_ref().auto_update or { false }
	assert !(root.profiles.entries[0].settings.settings.as_ref().vim_mode or { true })
}

fn test_remote_required_fields_bounds_defaults_and_sorted_project_union() {
	host := TestSiblingCodecs{}
	for input in ['{}', '{"host":"remote","port":65536}', '{"host":"remote","args":null}'] {
		if _ := ssh_connection_from_json(&input, &host) {
			assert false
		}
	}
	input_16 := '{"host":"remote","projects":[{"paths":["z"]},{"paths":["a"]},{"paths":["z"]}]}'
	mut ssh := ssh_connection_from_json(&input_16, &host)!
	assert ssh.args.len == 0
	assert ssh.projects.values.len == 2
	assert ssh.projects.values[0].paths == ['a']
	input_17 := '{"host":"new","projects":[{"paths":["a","child"]},{"paths":["z"]}]}'
	patch := ssh_connection_from_json(&input_17, &host)!
	ssh.merge_from(&patch, &host)
	assert ssh.host == 'new'
	assert ssh.projects.values.len == 3
	assert ssh.projects.values[1].paths == ['a', 'child']
	input_18 := '{"name":"container"}'
	if _ := dev_container_connection_from_json(&input_18, &host) {
		assert false
	}
	input_19 := '{"local_port":80}'
	if _ := ssh_port_forward_option_from_json(&input_19, &host) {
		assert false
	}
	input_20 := '{"distro_name":"Ubuntu"}'
	wsl := wsl_connection_from_json(&input_20, &host)!
	assert wsl.to_json(&host).contains('"user":null')
}

fn test_shared_digraph_map_merge_clones_and_releases_replaced_names() {
	host := TestSiblingCodecs{}
	input_21 := '{"custom_digraphs":{"ab":"old","cd":"keep"}}'
	mut base := vim_settings_content_from_json(&input_21, &host)!
	input_22 := '{"custom_digraphs":{"ab":"new"}}'
	patch := vim_settings_content_from_json(&input_22, &host)!
	base.merge_from(&patch, &host)
	assert_digraph_names(&base)
	assert base.to_json(&host).contains('"ab":"new"')
}

fn test_schema_uses_distinct_feature_map_and_resolves_recursive_definitions() {
	host := TestSiblingCodecs{}
	assert feature_flags_schema_name() == 'FeatureFlagsMap'
	mut flags := feature_flags_map({
		'feature': 'enabled'
	})
	assert (*flags.deref())['feature'] == 'enabled'
	mut entries := flags.deref_mut()
	(*entries)['new'] = 'setting'.clone()
	assert flags.to_json().contains('"new":"setting"')
	input_23 := 'UserSettingsContent'
	schema := json_schema(&input_23, &host)!
	json_validate(&schema)!
	assert schema.contains('"FeatureFlagsMap"')
	assert schema.contains('"uniqueItems":true')
	assert schema.contains('#/\$defs/SettingsContent')
	assert schema.contains('"AllLanguageSettingsContent"')
}
