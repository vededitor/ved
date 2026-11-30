// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

pub fn on_query_editor_event(mut bar BufferSearchBar, event EditorEvent) {
	match event {
		.focused { bar.query_editor_has_focus = true }
		.blurred { bar.query_editor_has_focus = false }
		.edited {
			smartcase(mut bar)
			clear_matches(mut bar)
			receiver := update_matches(mut bar, false, true)
			after_search(mut bar, &receiver, false, true)
		}
		.other {}
	}
}

pub fn on_replacement_editor_event(mut bar BufferSearchBar, event EditorEvent) {
	match event {
		.focused { bar.replacement_editor_has_focus = true }
		.blurred { bar.replacement_editor_has_focus = false }
		else {}
	}
}

pub fn on_active_searchable_item_event(mut bar BufferSearchBar, event SearchEvent) {
	match event {
		.matches_invalidated { update_matches(mut bar, false, false) }
		.active_match_changed { update_match_index(mut bar) }
	}
}

pub fn toggle_search_option(mut bar BufferSearchBar, option SearchOptions) {
	bar.search_options.toggle(option)
	bar.default_options = bar.search_options
	update_matches(mut bar, false, false)
	adjust_query_regex_language(mut bar)
	sync_select_search_options(mut bar)
	notify(mut bar)
}

pub fn has_search_option(bar &BufferSearchBar, option SearchOptions) bool {
	return bar.search_options.has(option)
}

pub fn set_search_options(mut bar BufferSearchBar, options SearchOptions) {
	bar.search_options = options
	adjust_query_regex_language(mut bar)
	sync_select_search_options(mut bar)
	notify(mut bar)
}

pub fn clear_search_within_ranges(mut bar BufferSearchBar, options SearchOptions) {
	bar.search_options = options
	adjust_query_regex_language(mut bar)
	notify(mut bar)
}

pub fn set_search_within_selection(mut bar BufferSearchBar, range ?FilteredSearchRange) ?SearchReceiver {
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return none }
	mut item := item_lookup.pop()

	bar.selection_search_enabled = range
	emit(mut bar, Effect{ kind: .filtered_ranges, item_id: item.handle.id, range: range })
	notify(mut bar)
	return update_matches(mut bar, false, false)
}

pub fn toggle_case_sensitive(mut bar BufferSearchBar) {
	toggle_search_option(mut bar, .case_sensitive)
}

pub fn toggle_whole_word(mut bar BufferSearchBar) { toggle_search_option(mut bar, .whole_word) }

pub fn toggle_regex(mut bar BufferSearchBar) { toggle_search_option(mut bar, .regex) }

pub fn toggle_selection(mut bar BufferSearchBar) {
	if bar.selection_search_enabled != none {
		set_search_within_selection(mut bar, none)
	} else {
		set_search_within_selection(mut bar, .defaults)
	}
}

pub fn toggle_replace(mut bar BufferSearchBar) {
	if bar.active_searchable_item.len == 0 { return }
	bar.replace_enabled = !bar.replace_enabled
	focus(mut bar, if bar.replace_enabled {
		bar.replacement_editor.handle.id
	} else {
		bar.query_editor.handle.id
	})
	notify(mut bar)
}

pub fn should_use_smartcase_search(bar &BufferSearchBar) bool {
	return bar.settings.use_smartcase_search
}

pub fn is_contains_uppercase(_bar &BufferSearchBar, text &string) bool {
	return contains_uppercase(text.clone())
}

pub fn smartcase(mut bar BufferSearchBar) {
	if should_use_smartcase_search(bar) {
		text := query(bar)
		if text.len != 0 {
			is_case := is_contains_uppercase(bar, &text)
			if has_search_option(bar, .case_sensitive) != is_case {
				toggle_search_option(mut bar, .case_sensitive)
			}
		}
	}
}

pub fn adjust_query_regex_language(mut bar BufferSearchBar) {
	if bar.search_options.has(.regex) {
		mut language_owners_1 := regex_handle(bar)
		for language_owners_1.len > 0 {
			language := language_owners_1.pop()
			bar.query_editor.language = [language.clone()]
			emit(mut bar, Effect{ kind: .set_query_language, item_id: bar.query_editor.handle.id, request_id: language.id, enabled: true })
		}
	} else {
		bar.query_editor.language.clear()
		emit(mut bar, Effect{ kind: .set_query_language, item_id: bar.query_editor.handle.id })
	}
}

// Editor select_next/select_previous must use the deployed bar's case/word
// settings. Dismissal clears the override so only editor settings apply.
pub fn sync_select_search_options(mut bar BufferSearchBar) {
	mut item_owners_2 := active_item(bar)
	for item_owners_2.len > 0 {
		mut item := item_owners_2.pop()

		mut options := ?SelectSearchOptions(none)
		if !bar.dismissed {
			options = SelectSearchOptions{
				case_sensitive: bar.search_options.has(.case_sensitive)
				whole_word:     bar.search_options.has(.whole_word)
			}
		}
		emit(mut bar, Effect{ kind: .select_search_options, item_id: item.handle.id, select_options: options })
	}
}

pub fn tab(mut bar BufferSearchBar) { cycle_field(mut bar, .next) }

pub fn backtab(mut bar BufferSearchBar) { cycle_field(mut bar, .prev) }

pub fn cycle_field(mut bar BufferSearchBar, direction Direction) {
	mut handles := [bar.query_editor.handle.id]
	if bar.replace_enabled { handles << bar.replacement_editor.handle.id }
	mut item_owners_3 := active_item(bar)
	for item_owners_3.len > 0 {
		mut item := item_owners_3.pop()

		handles << item.focus_handle
	}
	current_index := handles.index(bar.focused_handle)
	if current_index < 0 { return }
	new_index := if direction == .next {
		(current_index + 1) % handles.len
	} else if current_index == 0 {
		handles.len - 1
	} else {
		(current_index - 1) % handles.len
	}
	focus(mut bar, handles[new_index])
	emit(mut bar, Effect{ kind: .stop_propagation })
}

fn apply_history(mut bar BufferSearchBar, action HistoryAction, query &string) []string {
	request := HistoryRequest{
		action:  action
		entries: bar.search_history.clone()
		cursor:  bar.search_history_cursor.clone()
		query:   query.clone()
	}
	reply := bar.host.history(&request) or {
		bar.errors << err.msg()
		return []string{}
	}
	bar.search_history = reply.entries.clone()
	bar.search_history_cursor = reply.cursor.clone()
	return history_reply_query(&reply)
}

fn history_reply_query(reply &HistoryReply) []string {
	if text := reply.query { return [text.clone()] }
	return []string{}
}

fn history_draft(cursor &HistoryCursor) []string {
	if text := cursor.draft { return [text.clone()] }
	return []string{}
}

pub fn next_history_query(mut bar BufferSearchBar) {
	allowed := bar.host.should_navigate_history(bar.query_editor.handle.id, .next) or {
		bar.errors << err.msg()
		propagate(mut bar)
		return
	}
	if !allowed {
		propagate(mut bar)
		return
	}
	empty := ''
	mut next_values := apply_history(mut bar, .next, &empty)
	if next_values.len > 0 {
		text := next_values.pop()
		search(mut bar, &text, bar.search_options, false)
	} else {
		mut drafts := history_draft(&bar.search_history_cursor)
		if drafts.len > 0 {
			text := drafts.pop()
			bar.search_history_cursor.draft = none
			search(mut bar, &text, bar.search_options, false)
		}
	}
}

pub fn previous_history_query(mut bar BufferSearchBar) {
	allowed := bar.host.should_navigate_history(bar.query_editor.handle.id, .prev) or {
		bar.errors << err.msg()
		propagate(mut bar)
		return
	}
	if !allowed {
		propagate(mut bar)
		return
	}
	text := query(bar)
	if text.len == 0 {
		mut current_values := apply_history(mut bar, .current, &text)
		if current_values.len > 0 {
			value := current_values.pop()
			search(mut bar, &value, bar.search_options, false)
			return
		}
	}
	mut previous_values := apply_history(mut bar, .previous, &text)
	if previous_values.len > 0 {
		value := previous_values.pop()
		search(mut bar, &value, bar.search_options, false)
	}
}
