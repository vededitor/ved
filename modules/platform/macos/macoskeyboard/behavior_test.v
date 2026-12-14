// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership
module macoskeyboard

fn mapper_for(id string) MacKeyboardMapper { return new_mapper(&id) }

fn test_all_source_layouts_and_mapping_pairs() {
	table := $embed_file('key_equivalents.tsv').to_string()
	mut layouts := 0
	mut pairs := 0
	for line in table.split_into_lines() {
		parts := line.split('\t')
		assert parts.len == 3
		id := &parts[0]
		mapper := new_mapper(id)
		equivalents := mapper.get_key_equivalents() or { panic('missing layout') }
		keys := parts[1].runes()
		values := parts[2].runes()
		assert keys.len == values.len && equivalents.len == keys.len
		for i, key in keys {
			assert (*equivalents)[key] == values[i]
			mapped := mapper.map_key_equivalent(Keystroke{ key: key.str() }, true)
			assert mapped.inner.key == values[i].str()
			pairs++
		}
		layouts++
	}
	assert layouts == 59 && pairs == 1282
}

fn test_mapping_toggle_and_metadata_transfer() {
	mapper := mapper_for('com.apple.keylayout.German')
	modifiers := Modifiers{ control: true, alt: true, shift: true, platform: true, function: true }
	input := Keystroke{ key: '['.to_owned(), key_char: 'typed'.to_owned(), modifiers: modifiers }
	disabled := mapper.map_key_equivalent(input.clone(), false)
	enabled := mapper.map_key_equivalent(input, true)
	assert disabled.inner.key == '[' && enabled.inner.key == 'ö'
	assert enabled.inner.modifiers == modifiers
	assert enabled.inner.key_char == ?string('typed')
	assert disabled.inner.key_char == ?string('typed')
}

fn test_mapping_counts_unicode_scalars_and_leaves_other_keys_unchanged() {
	mapper := mapper_for('com.apple.keylayout.German')
	for key in ['', 'backspace', '😀', '[x', 'a\u0301'] {
		mapped := mapper.map_key_equivalent(Keystroke{ key: key.clone() }, true)
		assert mapped.inner.key == key
	}
	hawaiian := mapper_for('com.apple.keylayout.Hawaiian')
	mapped := hawaiian.map_key_equivalent(Keystroke{ key: "'" }, true)
	assert mapped.inner.key == 'ʻ' && mapped.inner.key.runes().len == 1
}

fn test_unknown_layout_has_no_equivalents() {
	for id in ['', 'com.apple.keylayout.US', 'com.apple.keylayout.german', 'unknown'] {
		mapper := new_mapper(&id)
		assert mapper.get_key_equivalents() == none
		assert key_equivalents(&id) == none
		mapped := mapper.map_key_equivalent(Keystroke{ key: '[' }, true)
		assert mapped.inner.key == '['
	}
}

struct RecordingNativeApi {
mut:
	token      uint
	id_value   string
	name_value string
	calls      []string
	releases   int
}

fn (mut api RecordingNativeApi) copy_current_layout() NativeInputSource {
	api.calls << 'copy'
	return NativeInputSource{ token: api.token }
}

fn (mut api RecordingNativeApi) read_string_property(source &NativeInputSource, property NativeProperty) string {
	assert source.token == api.token && api.releases == 0
	return match property {
		.input_source_id {
			api.calls << 'id'
			api.id_value.clone()
		}
		.localized_name {
			api.calls << 'name'
			api.name_value.clone()
		}
	}
}

fn (mut api RecordingNativeApi) release(source NativeInputSource) {
	assert source.token == api.token && source.token != 0
	api.calls << 'release'
	api.releases++
	drop_owned(source)
}

fn test_native_source_is_released_once_after_owned_property_copies() {
	mut api := RecordingNativeApi{ token: 17, id_value: 'com.apple.keylayout.German'.to_owned(), name_value: 'Deutsch'.to_owned() }
	layout := new_layout(mut api)
	assert api.calls == ['copy', 'id', 'name', 'release']
	assert api.releases == 1
	api.id_value = 'changed'.to_owned()
	api.name_value = 'changed'.to_owned()
	assert *layout.id() == 'com.apple.keylayout.German'
	assert *layout.name() == 'Deutsch'
	mapper := new_mapper(layout.id())
	assert mapper.get_key_equivalents() != none
}

fn test_null_native_source_returns_empty_layout_without_property_reads_or_release() {
	mut api := RecordingNativeApi{}
	layout := new_layout(mut api)
	assert *layout.id() == '' && *layout.name() == ''
	assert api.calls == ['copy'] && api.releases == 0
	mut unbound := UnboundNativeKeyboardApi{}
	missing := new_layout(mut unbound)
	assert *missing.id() == '' && *missing.name() == ''
}
