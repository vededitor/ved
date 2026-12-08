module languagemodelselector

import sync.arc

fn sample_model(provider string, model_name string) LanguageModel {
	return LanguageModel{ id: model_name.clone(), name: model_name, provider_id: provider.clone(), provider_name: provider }
}

fn sample_info(provider string, model_name string, favorite bool) ModelInfo {
	return ModelInfo{ model: sample_model(provider, model_name), icon: IconOrSvg{ value: 'ZedAgent' }, is_favorite: favorite }
}

fn sample_runtime() Runtime {
	return Runtime{
		providers: [
			Provider{
				id:            'zed'
				name:          'Zed'
				authenticated: true
				icon:          IconOrSvg{ value: 'ZedAgent' }
				models:        [
					sample_model('zed', 'claude'),
					sample_model('zed', 'gemini'),
				]
				recommended:   [sample_model('zed', 'claude')]
			},
			Provider{ id: 'openai', name: 'OpenAI', authenticated: true, icon: IconOrSvg{ kind: .svg, value: 'openai.svg' }, models: [LanguageModel{ id: 'gpt-4', name: 'gpt-4', provider_id: 'openai', provider_name: 'openai', is_latest: true, cost_info: '$1/M', native_payload: [u8(1)] }] },
		]
		favorites: [Favorite{ provider_id: 'zed', model_id: 'gemini' },
			Favorite{ provider_id: 'openai', model_id: 'gpt-4' }]
	}
}

fn new_test_picker(popover bool, mut runtime Runtime) LanguageModelPicker {
	return language_model_picker(arc.new(GetActiveModel{}), arc.new(OnModelChanged{}), arc.new(OnToggleFavorite{}), popover, arc.new(FocusToken{ id: 3 }), arc.new(PickerToken{ id: 7 }), mut runtime)
}

fn entry_id(entry &LanguageModelPickerEntry) string {
	if entry.model != none { return entry.model.model.provider_id + '/' + entry.model.model.id }
	return entry.title.clone()
}

fn current_id(runtime &Runtime) string {
	if runtime.active_model != none {
		return runtime.active_model.provider_id + '/' + runtime.active_model.id
	}
	return ''
}

fn test_grouped_models_preserve_sections_duplicates_and_provider_order() {
	grouped := new_grouped_models([sample_info('zed', 'claude', false),
		sample_info('zed', 'gemini', true), sample_info('openai', 'gpt-4', true)], [sample_info('zed', 'claude', false)])
	assert grouped.favorites.len == 2 && grouped.all.len == 2
	assert grouped.all[0].provider_id == 'zed' && grouped.all[1].provider_id == 'openai'
	entries := grouped.entries()
	mut labels := []string{}
	for i in 0 .. entries.len { labels << entry_id(&entries[i]) }
	assert labels == ['Favorite', 'zed/gemini', 'openai/gpt-4', 'Recommended', 'zed/claude', 'zed',
		'zed/claude', 'zed/gemini', 'openai', 'openai/gpt-4']
	assert get_active_model_index(&entries, sample_model('zed', 'gemini')) == 1
	assert get_active_model_index(&entries, sample_model('unknown', 'gemini')) == 0
	plain := new_grouped_models([sample_info('zed', 'claude', false)], [])
	assert plain.entries().len == 2 && plain.favorites.len == 0
	mut runtime := sample_runtime()
	runtime.providers << Provider{ id: 'hidden', visible: false, models: [sample_model('hidden', 'secret')] }
	available := all_models(&runtime)
	assert available.all.len == 2 && available.recommended.len == 1 && available.favorites.len == 2
}

fn test_exact_matching_order_case_unicode_and_recommended_substrings() {
	matcher := new_matcher([sample_info('zed', 'Claude 3.7 Sonnet', false),
		sample_info('zed', 'gpt-5', false), sample_info('zed', 'gpt-5-mini', false),
		sample_info('openai', 'gpt-5', false), sample_info('openai', 'gpt-5-mini', false)])
	query := 'GPT-5'
	found := matcher.exact_search(&query)
	assert found.len == 4 && found[0].model.provider_id == 'zed' && found[2].model.provider_id == 'openai'
	assert found[1].model.name == 'gpt-5-mini' && found[3].model.name == 'gpt-5-mini'
	provider_query := 'openai'
	assert matcher.exact_search(&provider_query).len == 0
	unicode_matcher := new_matcher([sample_info('unicode', 'İ', false),
		sample_info('unicode', 'ΟΣ', false), sample_info('unicode', 'Straße', false)])
	dotted := 'i̇'
	final_sigma := 'ος'
	ordinary_sigma := 'οσ'
	sharp_s := 'STRASSE'
	assert unicode_matcher.exact_search(&dotted).len == 1
	assert unicode_matcher.exact_search(&final_sigma).len == 1
	assert unicode_matcher.exact_search(&ordinary_sigma).len == 0
	assert unicode_matcher.exact_search(&sharp_s).len == 0
}

fn test_fuzzy_matching_original_tie_order_provider_names_and_limit() {
	matcher := new_matcher([sample_info('zed', 'Claude 3.7 Sonnet', false),
		sample_info('zed', 'Claude 3.7 Sonnet Thinking', false), sample_info('zed', 'gpt-5', false),
		sample_info('zed', 'gpt-5-mini', false), sample_info('openai', 'gpt-3.5-turbo', false),
		sample_info('openai', 'gpt-5', false), sample_info('openai', 'gpt-5-mini', false),
		sample_info('ollama', 'mistral', false), sample_info('ollama', 'deepseek', false)])
	mini := 'mini'
	found := matcher.fuzzy_search(&mini)
	assert found.len == 2 && found[0].model.provider_id == 'zed' && found[1].model.provider_id == 'openai'
	provider := 'ol'
	ollama := matcher.fuzzy_search(&provider)
	assert ollama.len == 2 && ollama[0].model.name == 'mistral' && ollama[1].model.name == 'deepseek'
	thinking := 'thinking'
	assert matcher.fuzzy_search(&thinking).len == 1
	mut many := []ModelInfo{}
	for i in 0 .. 120 { many << sample_info('p', i.str(), false) }
	limited := new_matcher(many)
	empty := ''
	first := limited.fuzzy_search(&empty)
	assert first.len == 100 && first[0].model.id == '0' && first[99].model.id == '99'
	mut tied := []ModelInfo{}
	for i in 0 .. 120 {
		tied << ModelInfo{ model: LanguageModel{ id: i.str(), name: 'same', provider_id: 'p', provider_name: 'p' } }
	}
	tied_matcher := new_matcher(tied)
	nonempty := 'same'
	top := tied_matcher.fuzzy_search(&nonempty)
	assert top.len == 100 && top[0].model.id == '20' && top[99].model.id == '119'
}

fn test_picker_initial_selection_footer_and_native_capture_counts() {
	mut runtime := sample_runtime()
	runtime.active_model = sample_model('openai', 'gpt-4')
	get_active := arc.new(GetActiveModel{})
	changed := arc.new(OnModelChanged{})
	favorite := arc.new(OnToggleFavorite{})
	focus := arc.new(FocusToken{ id: 11 })
	owner := arc.new(PickerToken{ id: 12 })
	mut picker := language_model_picker(get_active.clone(), changed.clone(), favorite.clone(), true, focus.clone(), owner.clone(), mut runtime)
	assert picker.popover && !picker.embedded && picker.show_scrollbar
	assert (picker.initial_width_rems or { f32(0) }) == 20
	assert picker.delegate.selected_index() == 2 && picker.delegate.match_count() == 10
	assert !picker.delegate.can_select(0) && picker.delegate.can_select(1) && !picker.delegate.can_select(100)
	assert name() == 'language model selector' && picker.delegate.placeholder_text() == 'Select a model…'
	picker.delegate.set_selected_index(100, mut runtime)
	assert picker.delegate.selected_index() == 9 && runtime.notifications == 1
	footer := picker.delegate.render_footer() or { panic('missing footer') }
	assert footer.action == 'agent::OpenSettings' && focus.strong_count() == 3
	footer.click(mut runtime)
	assert runtime.settings_actions == [u64(11)]
	assert get_active.strong_count() == 2 && changed.strong_count() == 2 && favorite.strong_count() == 2 && owner.strong_count() == 2
	mut embedded_runtime := Runtime{}
	embedded := new_test_picker(false, mut embedded_runtime)
	assert embedded.embedded && !embedded.popover && embedded.initial_width_rems == none
	assert embedded.delegate.render_footer() == none
}

fn test_update_matches_authentication_snapshot_and_separator_selection() {
	mut runtime := sample_runtime()
	runtime.providers << Provider{ id: 'locked', name: 'Locked', models: [sample_model('locked', 'gemini')] }
	runtime.active_model = sample_model('zed', 'gemini')
	mut picker := new_test_picker(true, mut runtime)
	task := picker.delegate.update_matches('gemini', &runtime)
	runtime.active_model = sample_model('openai', 'gpt-4')
	assert task.complete(mut picker, mut runtime)
	assert picker.delegate.match_count() == 4 && picker.delegate.selected_index() == 1
	assert entry_id(&picker.delegate.filtered_entries[1]) == 'zed/gemini'
	assert runtime.notifications == 2
	unknown := picker.delegate.update_matches('claude', &runtime)
	assert unknown.complete(mut picker, mut runtime)
	assert picker.delegate.selected_index() == 1 && picker.delegate.filtered_entries[0].title == 'Recommended'
	assert picker.delegate.match_count() == 4
	none_found := picker.delegate.update_matches('no-such-model', &runtime)
	assert none_found.complete(mut picker, mut runtime)
	assert picker.delegate.match_count() == 0 && picker.delegate.selected_index() == 0
	before := runtime.changed_models.len
	picker.delegate.confirm(true, mut runtime)
	assert runtime.changed_models.len == before && runtime.dismiss_events.len == 0
}

fn test_pending_match_cancellation_registry_refresh_and_weak_cleanup() {
	mut runtime := sample_runtime()
	owner := arc.new(PickerToken{ id: 21 })
	mut picker := language_model_picker(arc.new(GetActiveModel{}), arc.new(OnModelChanged{}), arc.new(OnToggleFavorite{}), true, arc.new(FocusToken{}), owner.clone(), mut runtime)
	binding := runtime.bindings.pop_left()
	picker.update_query('claude', mut runtime)
	picker.update_query('gemini', mut runtime)
	old := runtime.pending_matches.pop_left()
	assert !old.complete(mut picker, mut runtime)
	new := runtime.pending_matches.pop_left()
	assert new.complete(mut picker, mut runtime)
	assert entry_id(&picker.delegate.filtered_entries[1]) == 'zed/gemini'
	assert owner.strong_count() == 2 && picker.delegate.subscriptions[0].strong_count() == 1
	assert binding.dispatch(.other, mut picker, mut runtime)
	assert runtime.pending_matches.len == 0
	runtime.providers = [Provider{ id: 'other', name: 'Other', authenticated: true, models: [sample_model('other', 'gemini')] }]
	assert binding.dispatch(.removed_provider, mut picker, mut runtime)
	assert runtime.pending_matches.len == 1
	refresh := runtime.pending_matches.pop_left()
	assert refresh.complete(mut picker, mut runtime)
	assert picker.delegate.match_count() == 2 && entry_id(&picker.delegate.filtered_entries[1]) == 'other/gemini'
	assert owner.strong_count() == 2 && picker.delegate.subscriptions[0].strong_count() == 1
	picker.delegate.dismissed(mut runtime)
	assert runtime.dismiss_events == [u64(21)] && owner.strong_count() == 2
	drop_owned(picker)
	assert owner.strong_count() == 1 && binding.lease.upgrade() == none
	mut other := new_test_picker(true, mut runtime)
	assert !binding.dispatch(.added_provider, mut other, mut runtime)
}

fn changed_without_activation(_ u64, model LanguageModel, mut runtime Runtime) {
	runtime.changed_models << model
}

fn test_favorite_cycle_requeries_active_callback_and_confirm_dismisses() {
	mut runtime := sample_runtime()
	mut picker := new_test_picker(false, mut runtime)
	picker.delegate.cycle_favorite_models(mut runtime)
	assert current_id(&runtime) == 'zed/gemini' && picker.delegate.selected_index() == 1
	picker.delegate.cycle_favorite_models(mut runtime)
	assert current_id(&runtime) == 'openai/gpt-4' && picker.delegate.selected_index() == 2
	picker.delegate.cycle_favorite_models(mut runtime)
	assert current_id(&runtime) == 'zed/gemini'
	picker.delegate.set_selected_index(4, mut runtime)
	picker.delegate.confirm(true, mut runtime)
	assert current_id(&runtime) == 'zed/claude' && runtime.dismiss_events == [u64(7)]
	mut passive_runtime := sample_runtime()
	passive_runtime.active_model = sample_model('zed', 'gemini')
	mut passive := language_model_picker(arc.new(GetActiveModel{}), arc.new(OnModelChanged{ call: changed_without_activation }), arc.new(OnToggleFavorite{}), false, arc.new(FocusToken{}), arc.new(PickerToken{}), mut passive_runtime)
	passive.delegate.cycle_favorite_models(mut passive_runtime)
	assert passive_runtime.changed_models[0].id == 'gpt-4' && current_id(&passive_runtime) == 'zed/gemini'
	assert passive.delegate.selected_index() == 1
	mut empty_runtime := Runtime{}
	mut empty := new_test_picker(false, mut empty_runtime)
	empty.delegate.cycle_favorite_models(mut empty_runtime)
	assert empty_runtime.changed_models.len == 0 && empty_runtime.notifications == 0
}

fn released_row(mut runtime Runtime) MatchView {
	picker := new_test_picker(true, mut runtime)
	row := picker.delegate.render_match(1, false, &runtime) or { panic('missing model row') }
	drop_owned(picker)
	return row
}

fn test_render_favorite_callback_menu_handle_and_expired_picker() {
	mut runtime := sample_runtime()
	runtime.active_model = sample_model('openai', 'gpt-4')
	favorite := arc.new(OnToggleFavorite{})
	owner := arc.new(PickerToken{ id: 31 })
	mut picker := language_model_picker(arc.new(GetActiveModel{}), arc.new(OnModelChanged{}), favorite.clone(), true, arc.new(FocusToken{}), owner.clone(), mut runtime)
	header := picker.delegate.render_match(3, true, &runtime) or { panic('missing header') }
	assert header.kind == .header && header.title == 'Recommended' && header.separated
	assert favorite.strong_count() == 2
	row := picker.delegate.render_match(2, true, &runtime) or { panic('missing row') }
	assert row.kind == .model && row.title == 'gpt-4' && row.is_selected && row.is_focused && row.is_favorite
	assert row.is_latest && (row.cost_info or { '' }) == '$1/M'
	assert row.icon != none && row.icon.kind == .svg && row.icon.value == 'openai.svg'
	assert favorite.strong_count() == 3
	assert row.toggle_favorite(mut picker, mut runtime)
	assert runtime.favorite_toggles.len == 1 && !runtime.favorite_toggles[0].favorite
	assert runtime.refreshes == 1 && runtime.pending_matches.len == 1
	assert favorite.strong_count() == 3 && owner.strong_count() == 2
	mut selector := new_selector(picker)
	view := selector.render(&runtime)
	assert view.model_name == 'gpt-4' && view.color == 'Muted' && view.tooltip.show_cycle_row
	assert view.anchor == 'TopRight' && view.offset_y == 2 && view.label_size == 'Small' && view.end_icon == 'ChevronDown'
	selector.toggle(mut runtime)
	accent := selector.render(&runtime)
	assert accent.color == 'Accent'
	drop_owned(accent)
	view.toggle(mut runtime)
	muted := selector.render(&runtime)
	assert muted.color == 'Muted' && runtime.menu_toggles == 2
	drop_owned(muted)
	assert owner.strong_count() == 3 && selector.menu_handle.strong_count() == 2
	drop_owned(view)
	assert owner.strong_count() == 2 && selector.menu_handle.strong_count() == 1
	mut disabled := selector.cycle_favorite_models_enabled(false)
	disabled_view := disabled.render(&runtime)
	assert !disabled_view.tooltip.show_cycle_row
	drop_owned(disabled_view)
	assert owner.strong_count() == 2
	before := runtime.changed_models.len
	disabled.cycle_favorite_models(mut runtime)
	assert runtime.changed_models.len == before
	mut expired_runtime := sample_runtime()
	expired := released_row(mut expired_runtime)
	assert expired.owner.upgrade() == none
	mut other := new_test_picker(false, mut expired_runtime)
	assert !expired.toggle_favorite(mut other, mut expired_runtime)
	mut no_model := Runtime{}
	plain := new_selector(new_test_picker(false, mut no_model))
	plain_view := plain.render(&no_model)
	assert plain_view.model_name == 'Select a Model' && plain_view.provider_icon == none
}
