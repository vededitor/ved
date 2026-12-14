// vtest vflags: -ownership
module agentconfigoptions

import strconv
import sync.arc

fn choices(id string, category Category, values []string, current string) SessionConfigOption {
	mut items := []SelectValue{}
	for value in values {
		items << SelectValue{ value: value.clone(), name: value.clone(), description: 'Description ' + value }
	}
	return SessionConfigOption{ config_id: id, name: 'Choose', description: 'Option description', category: category, kind: .select, options: SelectOptions{ options: items }, current_value: current }
}

fn accept_request(request ConfigRequest) ![]SessionConfigOption {
	if request.value.kind == .boolean {
		return [SessionConfigOption{ config_id: request.config_id.clone(), kind: .boolean, current_boolean: request.value.boolean }]
	}
	return [choices(request.config_id.clone(), .model, ['accepted'], 'accepted')]
}

fn reject_request(_ ConfigRequest) ![]SessionConfigOption { return error('rejected by agent') }

fn record_default(request DefaultRequest) ! {
	assert request.server_id == 'server'
	assert request.filesystem_id == 'fs'
}

fn record_favorite(request FavoriteRequest) ! {
	assert request.server_id == 'server'
	assert request.filesystem_id == 'fs'
}

fn search_fixture(request SearchRequest) ![]int {
	mut result := []int{}
	for candidate in request.candidates {
		if candidate.text.contains(request.query) { result << candidate.index }
	}
	return result
}

fn fixture_backend() arc.Arc[Backend] {
	return backend(Backend{ session_id: 'session', server_id: 'server', filesystem_id: 'fs', set_option: accept_request, save_default: record_default, save_favorite: record_favorite, search: search_fixture })
}

fn test_toolbar_partition_and_read_only_order() {
	options := [choices('first', .model, ['a'], 'a'), choices('duplicate', .model, ['b'], 'b'),
		choices('empty', .mode, [], ''),
		SessionConfigOption{ config_id: 'speed', category: .speed, kind: .boolean },
		choices('thought', .thought_level, ['low'], 'low'),
		SessionConfigOption{ config_id: 'unsupported', kind: .unsupported }]
	toolbar, overflow := split_config_options(options.clone(), false)
	assert toolbar.map(it.config_id) == ['speed', 'thought', 'first']
	assert overflow.map(it.config_id) == ['duplicate']
	read_only, empty := split_config_options(options, true)
	assert read_only.map(it.config_id) == ['thought', 'speed', 'empty', 'duplicate', 'first']
	assert empty.len == 0
}

fn test_favorites_groups_and_stale_values() {
	option := SessionConfigOption{
		config_id:     'grouped'
		kind:          .select
		options:       SelectOptions{
			kind:   .grouped
			groups: [SelectGroup{
				name:    'Group'
				options: [
					SelectValue{ value: 'a', name: 'Alpha', description: 'long description' },
					SelectValue{ value: 'b', name: 'Beta' },
				]
			}]
		}
		current_value: 'b'
	}
	mut runtime := Runtime{
		options:   [option]
		favorites: {
			'grouped': ['b']
		}
	}
	mut picker := new_picker_delegate(fixture_backend(), 'grouped'.to_owned(), mut runtime)
	assert picker.filtered_entries.len == 5
	assert picker.filtered_entries[0].title == 'Favorites'
	assert picker.filtered_entries[1].option.value == 'b'
	assert picker.filtered_entries[2].title == 'Group'
	assert picker.selection == 1
	assert !picker.can_select(0, &runtime)
	picker.hover_entry(3, true, mut runtime)
	assert picker.documentation_aside_index()? == 3
	picker.hover_entry(4, false, mut runtime)
	assert picker.documentation_aside_index()? == 3
	picker.hover_entry(3, false, mut runtime)
	assert picker.documentation_aside_index() == none
	runtime.options = [SessionConfigOption{ config_id: 'grouped', kind: .boolean }]
	picker.confirm(false, mut runtime)
	assert runtime.dismiss_events == 0 && runtime.default_updates.len == 0
	value_b := 'b'
	picker.toggle_favorite(&value_b, true, mut runtime) or { panic(err) }
	assert runtime.favorite_updates.len == 0
}

fn test_default_uses_authoritative_response_and_errors() {
	mut runtime := Runtime{ options: [choices('model', .model, ['requested'], 'requested')] }
	set_config_option_and_default(fixture_backend(), 'model'.to_owned(), ConfigValue{ id: 'requested' }, mut runtime) or { panic(err) }
	assert runtime.default_updates.len == 1
	assert runtime.default_updates[0].value.id == 'accepted'
	assert runtime.options[0].current_value == 'accepted'
	rejecting := backend(Backend{ set_option: reject_request, save_default: record_default })
	if _ := set_config_option_and_default(rejecting, 'model'.to_owned(), ConfigValue{ id: 'bad' }, mut runtime) {
		assert false
	}
	assert runtime.default_updates.len == 1 && runtime.errors[0].contains('Could not change agent option: rejected by agent')
	runtime.read_only = true
	if _ := set_config_option_and_default(fixture_backend(), 'model'.to_owned(), ConfigValue{ id: 'accepted' }, mut runtime) {
		assert false
	}
	assert runtime.default_updates.len == 1
}

fn test_cycle_selection_priority_and_boolean_fallback() {
	mut runtime := Runtime{
		options:   [
			SessionConfigOption{ config_id: 'boolean', category: .model, kind: .boolean },
			choices('model', .model, ['a', 'b', 'c'], 'b'),
		]
		favorites: {
			'model': ['a', 'c']
		}
	}
	mut view := new_view(fixture_backend(), mut runtime)
	id := 'model'
	assert view.next_value_for_config(&id, true, &runtime)?.id == 'a'
	assert view.next_value_for_config(&id, false, &runtime)?.id == 'c'
	assert view.cycle_category_option(.model, false, mut runtime)
	assert runtime.default_updates.last().config_id == 'model'
	runtime.options = [SessionConfigOption{ config_id: 'boolean', category: .model, kind: .boolean }]
	assert !view.cycle_category_option(.model, true, mut runtime)
	assert view.cycle_category_option(.model, false, mut runtime)
	assert runtime.default_updates.last().value.boolean
}

fn test_rebuild_render_controls_and_live_overflow() {
	mut runtime := Runtime{
		options: [
			SessionConfigOption{ config_id: 'speed', name: 'Fast', category: .speed, kind: .boolean },
			choices('thought', .thought_level, ['low'], 'low'),
			choices('model', .model, ['one'], 'one'),
			choices('overflow', .other, ['x'], 'x'),
		]
	}
	mut view := new_view(fixture_backend(), mut runtime)
	assert view.response_controls(&runtime).len == 2
	assert view.render_view(&runtime).children.len == 2
	assert view.toggle_category_picker(.model, &runtime)
	assert !view.toggle_category_picker(.speed, &runtime)
	menu := view.build_overflow_menu(&runtime) or { panic('missing menu') }
	assert menu.children[0].label == 'Choose: x'
	runtime.options = [choices('overflow', .other, ['new'], 'new')]
	runtime.watch_revision++
	view.watch_changed(mut runtime)
	assert !view.overflow_open && view.selectors.len == 0
	overflow_id := 'overflow'
	embedded := view.open_overflow_submenu(&overflow_id, mut runtime) or { panic('missing picker') }
	assert embedded.embedded && !embedded.reopenable && !embedded.searchable
	assert embedded.delegate.all_options[0].value == 'new'
	assert embedded.delegate.render_header(&runtime) != none
}

fn test_search_favorite_refresh_and_deferred_reset() {
	mut runtime := Runtime{ options: [choices('model', .model, ['alpha', 'beta'], 'beta')] }
	mut picker := new_picker_delegate(fixture_backend(), 'model'.to_owned(), mut runtime)
	picker.update_matches('Description alpha'.to_owned(), mut runtime) or { panic(err) }
	assert picker.match_count() == 1 && picker.filtered_entries[0].option.value == 'alpha'
	picker.dismissed()
	assert picker.query == 'Description alpha'
	picker.flush_deferred(mut runtime) or { panic(err) }
	assert picker.query == '' && picker.match_count() == 2 && picker.selected_index() == 1
	runtime.favorites['model'] = ['alpha']
	runtime.settings_revision++
	picker.settings_changed(mut runtime) or { panic(err) }
	assert picker.filtered_entries[0].title == 'Favorites'
	alpha_id := 'alpha'
	picker.toggle_favorite(&alpha_id, false, mut runtime) or { panic(err) }
	assert runtime.favorite_updates.len == 1 && !runtime.favorite_updates[0].favorite
}

fn test_grapheme_truncation_and_missing_adapters() {
	cluster := 'e\u0301'
	full := cluster.repeat(32)
	overflow := full + '👨‍👩‍👧‍👦'
	assert truncate_value_name(&full) == full
	assert truncate_value_name(&overflow) == full + '…'
	// Unicode 17 additions were separate clusters under installed PCRE2 Unicode 16.
	for mark in [rune(0x1add), rune(0x11b61)] {
		prefix := 'x'.repeat(31) + 'a' + mark.str()
		value := prefix + 'z'
		assert truncate_value_name(&prefix) == prefix
		assert truncate_value_name(&value) == prefix + '…'
	}
	// Preserve source-owned results after both complete and truncated inputs drop.
	assert truncate_owned_label(full.clone()) == full
	assert truncate_owned_label(overflow.clone()) == full + '…'
	mut runtime := Runtime{}
	if _ := set_config_option_and_default(backend(Backend{}), 'x'.to_owned(), ConfigValue{}, mut runtime) {
		assert false
	}
	assert runtime.errors[0].contains('adapter unavailable')
	options := [ConfigOptionValue{ value: 'a', name: 'Alpha' }]
	owner := backend(Backend{})
	query := 'a'
	if _ := fuzzy_search_options(options, &query, &owner) {
		assert false
	}
}

fn truncate_owned_label(value string) string {
	return truncate_value_name(&value)
}

fn test_pinned_unicode17_grapheme_vectors() {
	// Independent expected boundaries from the exact dependency's official
	// Unicode 17 TEST_SAME and extended-mode TEST_DIFF vectors.
	fixture := $embed_file('unicode_data/grapheme_cases.txt').to_string()
	mut count := 0
	for record in fixture.split_into_lines() {
		if record.len == 0 { continue }
		parts := record.split('|')
		mut text := ''.to_owned()
		for codepoint in parts[0].split(' ') {
			value := strconv.parse_uint(codepoint, 16, 32) or { panic(err) }
			text += rune(value).str()
		}
		assert grapheme_prefix_end(&text, 0) == 0
		endings := parts[1].split(' ')
		for index, ending in endings {
			assert grapheme_prefix_end(&text, index + 1) == ending.int(), record
		}
		assert grapheme_prefix_end(&text, endings.len + 1) == text.len, record
		count++
	}
	assert count == 766
}
