// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module buffersearch

__global fixture_releases = 0

fn fixture_release(_ NativeKind, _ u64) { fixture_releases++ }

fn fixture_compile(spec &QuerySpec) !NativeHandle {
	if spec.regex && spec.text == '[' { return error('unclosed character class') }
	assert spec.include_paths.len == 0
	assert spec.exclude_paths.len == 0
	assert !spec.include_ignored
	return new_native_handle(100, .compiled_query, fixture_release)
}

fn fixture_suggestion(_ u64, setting SeedQuerySetting) !string {
	return if setting == .never { '' } else { 'a+b' }
}

fn fixture_index(request &MatchNavigation) !IndexReply {
	if request.matches.len == 0 { return IndexReply{} }
	return IndexReply{ index: if request.direction == .next { 0 } else { request.matches.len - 1 } }
}

fn fixture_direction(request &MatchNavigation) !int {
	if request.matches.len == 0 { return error('empty matches') }
	count := request.count % request.matches.len
	return if request.direction == .next {
		(request.index + count) % request.matches.len
	} else {
		(request.index + request.matches.len - count) % request.matches.len
	}
}

fn fixture_history(request &HistoryRequest) !HistoryReply {
	mut entries := request.entries.clone()
	mut cursor := request.cursor.clone()
	mut selected := ?string(none)
	match request.action {
		.add {
			if entries.len > 0 && request.query.contains(entries.last()) { entries.delete_last() }
			entries << request.query.clone()
			if entries.len > request.max_size { entries.delete(0) }
			cursor.index = none
		}
		.current {
			if entries.len > 0 { selected = entries.last().clone() }
		}
		.previous {
			if entries.len > 0 {
				if cursor.index == none { cursor.draft = request.query.clone() }
				index := cursor.index or { entries.len }
				if index > 0 {
					cursor.index = index - 1
					selected = entries[index - 1].clone()
				}
			}
		}
		.next {
			if index := cursor.index {
				if index + 1 < entries.len {
					cursor.index = index + 1
					selected = entries[index + 1].clone()
				} else {
					cursor.index = none
				}
			}
		}
	}
	return HistoryReply{ entries: entries, cursor: cursor, query: selected }
}

fn fixture_history_allowed(_ u64, _ Direction) !bool { return true }

fn fixture_width(viewport f32) !f32 { return viewport / 2 }

fn fixture_bar() BufferSearchBar {
	return new_buffer_search_bar(new_native_handle(1, .bar, fixture_release),
		new_native_handle(2, .editor, fixture_release), new_native_handle(3, .editor, fixture_release),
		SearchSettings{}, Host{
			compile_query:             fixture_compile
			query_suggestion:          fixture_suggestion
			active_match_index:        fixture_index
			match_index_for_direction: fixture_direction
			history:                   fixture_history
			should_navigate_history:   fixture_history_allowed
			input_width:               fixture_width
		}, []NativeHandle{})
}

fn fixture_item(id u64, multibuffer bool) SearchableItem {
	return SearchableItem{
		handle:       new_native_handle(id, .searchable_item, fixture_release)
		focus_handle: id + 1000
		options:      SupportedOptions{ case: true, word: true, regex: true, replacement: true, selection: true, select_all: true }
		buffer_kind:  if multibuffer { .multibuffer } else { .singleton }
		editor_id:    id + 2000
	}
}

fn search_request_id(bar &BufferSearchBar) u64 {
	for i := bar.requests.len - 1; i >= 0; i-- {
		if bar.requests[i].kind == .find_matches { return bar.requests[i].id }
	}
	return 0
}

fn sample_matches() []SearchMatch {
	return [SearchMatch{ id: 11, payload: [u8(1)] }, SearchMatch{ id: 12, payload: [u8(2)] }]
}

fn test_search_completion_cancellation_errors_and_empty_query() {
	mut bar := fixture_bar()
	assert set_active_pane_item(mut bar, [fixture_item(10, false)]) == .hidden
	text := 'needle'
	first := search(mut bar, &text, none, true)
	first_id := search_request_id(&bar)
	assert first.status() == .pending
	second_text := 'needles'
	second := search(mut bar, &second_text, none, true)
	second_id := search_request_id(&bar)
	assert first.status() == .cancelled
	assert !complete_search(mut bar, first_id, sample_matches(), 1)
	assert complete_search(mut bar, second_id, sample_matches(), 2)
	assert second.status() == .ready
	assert bar.search_history == ['needles']
	refresh := 'refresh'
	search(mut bar, &refresh, none, false)
	assert bar.searchable_items_with_matches.len == 1
	assert bar.active_match_index == ?int(0)
	bad := '['
	failed := search(mut bar, &bad, SearchOptions.regex, true)
	assert failed.status() == .cancelled
	assert bar.query_error == ?string('unclosed character class')
	assert !has_active_match(&bar)
	empty := ''
	cleared := search(mut bar, &empty, none, true)
	assert cleared.status() == .ready
	assert bar.searchable_items_with_matches.len == 0
}

fn test_suggested_regex_search_waits_and_dismissal_fences_activation() {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, false)])
	bar.default_options = .regex
	bar.settings.options = .regex
	assert deploy(mut bar, &Deploy{}, none)
	assert query(&bar) == 'a\\+b'
	request := search_request_id(&bar)
	drain_effects(mut bar)
	dismiss(mut bar)
	drain_effects(mut bar)
	assert complete_search(mut bar, request, sample_matches(), 7)
	assert bar.effects.filter(it.kind == .activate_match).len == 0
	assert bar.effects.filter(it.kind == .update_matches).len == 0
	assert bar.search_history == ['a\\+b']
}

fn test_edited_query_activates_and_updates_pasteboard_after_completion() {
	mut bar := fixture_bar()
	bar.settings.macos = true
	set_active_pane_item(mut bar, [fixture_item(10, false)])
	show(mut bar)
	bar.query_editor.text = 'word'
	on_query_editor_event(mut bar, .edited)
	request := search_request_id(&bar)
	drain_effects(mut bar)
	assert complete_search(mut bar, request, sample_matches(), 4)
	assert bar.effects.filter(it.kind == .activate_match).len == 1
	assert bar.effects.filter(it.kind == .write_find_pasteboard).len == 1
}

fn test_navigation_wrap_guard_and_replacement_token_are_preserved() {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, false)])
	show(mut bar)
	text := 'a'
	search(mut bar, &text, none, false)
	complete_search(mut bar, search_request_id(&bar), sample_matches(), 99)
	bar.settings.search_wrap = false
	drain_effects(mut bar)
	select_match(mut bar, .prev, 1)
	assert bar.effects.filter(it.kind == .no_more_matches).len == 1
	assert bar.active_match_index == ?int(0)
	bar.settings.search_wrap = true
	select_match(mut bar, .prev, 1)
	assert bar.active_match_index == ?int(1)
	set_replacement(mut bar, 'b')
	drain_effects(mut bar)
	replace_next(mut bar)
	replacements := bar.effects.filter(it.kind == .replace)
	assert replacements.len == 1
	assert replacements[0].token == 99
	assert replacements[0].matches[0].id == 12
	query := replacements[0].query[0].clone()
	assert query.replacement == ?string('b')
	assert bar.active_match_index == ?int(0)
	assert bar.effects.last().kind == .stop_propagation
}

fn test_settings_selection_focus_history_and_unicode_edges() {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, true)])
	bar.settings.options = .whole_word
	assert show(mut bar)
	assert has_search_option(&bar, .whole_word)
	bar.settings.options = .regex
	show(mut bar)
	assert has_search_option(&bar, .whole_word)
	dismiss(mut bar)
	show(mut bar)
	assert has_search_option(&bar, .regex)
	toggle_selection(mut bar)
	assert bar.selection_search_enabled == ?FilteredSearchRange(.defaults)
	toggle_selection(mut bar)
	assert bar.selection_search_enabled == none
	toggle_replace(mut bar)
	assert bar.focused_handle == 3
	tab(mut bar)
	assert bar.focused_handle == 1010
	tab(mut bar)
	assert bar.focused_handle == 2
	backtab(mut bar)
	assert bar.focused_handle == 1010
	bar.search_history = ['one', 'two']
	bar.query_editor.text = 'draft'
	previous_history_query(mut bar)
	assert query(&bar) == 'two'
	next_history_query(mut bar)
	assert query(&bar) == 'draft'
	upper := 'ℂ'
	lower := 'é'
	assert is_contains_uppercase(&bar, &upper)
	assert !is_contains_uppercase(&bar, &lower)
}

fn test_pasteboard_deferred_focus_and_external_selection() {
	mut bar := fixture_bar()
	bar.settings.macos = true
	set_active_pane_item(mut bar, [fixture_item(10, false)])
	drain_effects(mut bar)
	bar.query_editor_has_focus = true
	active_item_focused(mut bar)
	assert bar.effects.len == 0
	bar.query_editor_has_focus = false
	active_item_focused(mut bar)
	assert bar.effects.last().kind == .read_find_pasteboard_deferred
	complete_find_pasteboard(mut bar, 'a', '10')
	pending := bar.pending_external_query[0].clone()
	assert pending.options.has(.regex) && pending.options.has(.case_sensitive)
	select_next_match(mut bar)
	assert bar.pending_external_query.len == 0
	drain_effects(mut bar)
	assert complete_search(mut bar, search_request_id(&bar), sample_matches(), 8)
	assert bar.effects.filter(it.kind == .activate_match).len == 1
}

fn test_render_capabilities_narrow_mode_and_callback_lifetime() {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, true)])
	collapsed := render(mut bar, &Viewport{}) or { panic(err) }
	assert collapsed.root.kind == .horizontal
	assert collapsed.root.children[0].text == 'Collapse All Files'
	show(mut bar)
	set_replacement(mut bar, 'new')
	wide := render(mut bar, &Viewport{ scroll_width: 500, viewport_width: 1000 }) or { panic(err) }
	assert wide.root.id == 'buffer_search'
	assert !wide.narrow_mode
	assert Action.replace_all in wide.actions
	assert wide.capture_actions == [Action.tab, .backtab, .toggle_fold_all, .toggle_soft_wrap]
	narrow := render(mut bar, &Viewport{ scroll_width: 200, viewport_width: 1000 }) or { panic(err) }
	assert narrow.narrow_mode
	assert activate_element(mut bar, &collapsed.root.children[0])
	assert bar.effects.last().kind == .fold_all
}

fn test_shared_ownership_weak_handles_and_drop_cancel_pending_receiver() {
	fixture_releases = 0
	weak := make_weak_fixture()
	assert !weak.is_alive()
	assert fixture_releases == 1
	receiver := abandoned_search()
	assert receiver.status() == .cancelled
}

fn make_weak_fixture() WeakHandle {
	owner := new_native_handle(1, .editor, fixture_release)
	second := owner.clone()
	assert owner.strong_count() == 2
	return second.downgrade()
}

fn abandoned_search() SearchReceiver {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, false)])
	query := 'word'
	return search(mut bar, &query, none, false)
}

fn test_deferred_effect_and_request_retain_native_item_but_completion_checks_weak_target() {
	mut bar := fixture_bar()
	weak := activate_weak_fixture(mut bar)

	query := 'a'
	receiver := search(mut bar, &query, none, false)
	request_id := search_request_id(&bar)
	mut requests := take_requests(mut bar)

	drain_effects(mut bar)
	bar.active_searchable_item.clear()

	assert weak.is_alive() // request owns the lease needed to start the native future
	requests.clear()

	assert !weak.is_alive()
	assert !complete_search(mut bar, request_id, sample_matches(), 1)
	assert receiver.status() == .cancelled
}

fn activate_weak_fixture(mut bar BufferSearchBar) WeakHandle {
	item := fixture_item(10, false)
	weak := item.handle.downgrade()
	set_active_pane_item(mut bar, [item])
	return weak
}

fn drain_effects(mut bar BufferSearchBar) {
	effects := take_effects(mut bar)
	_ = effects.len
}

fn test_option_button_focuses_and_toggles_its_bar() {
	mut bar := fixture_bar()
	set_active_pane_item(mut bar, [fixture_item(10, true)])
	control := option_button(&bar, .regex, focus_handle(&bar))
	assert control.id == 'Use Regular Expressions:1'
	assert activate_element(mut bar, &control)
	assert bar.focused_handle == control.focus_handle
	assert has_search_option(&bar, .regex) != control.toggled
}
