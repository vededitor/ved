// SPDX-License-Identifier: GPL-3.0-or-later
module buffersearch

import sync.arc

fn active_query(bar &BufferSearchBar) []arc.Arc[SearchQuery] {
	return bar.active_search.clone()
}

fn pending_snapshot(bar &BufferSearchBar) []PendingSearch {
	return bar.pending_search.clone()
}

pub fn search(mut bar BufferSearchBar, query &string, options ?SearchOptions, add_to_history bool) SearchReceiver {
	selected := options or { bar.default_options }
	updated := *query != bar.query_editor.text || bar.search_options != selected
	if updated {
		bar.query_editor.text = query.clone()
		emit(mut bar, Effect{ kind: .edit_query, item_id: bar.query_editor.handle.id, text: query.clone() })
		emit(mut bar, Effect{ kind: .query_autoscroll_fit, item_id: bar.query_editor.handle.id })
		set_search_options(mut bar, selected)
		clear_matches(mut bar)
		if bar.settings.macos { update_find_pasteboard(mut bar) }
		notify(mut bar)
	}
	return update_matches(mut bar, !updated, add_to_history)
}

pub fn update_find_pasteboard(mut bar BufferSearchBar) {
	if !bar.settings.macos { return }
	emit(mut bar, Effect{ kind: .write_find_pasteboard, text: query(bar), metadata: u32(bar.search_options).str() })
}

fn cancel_pending_search(mut bar BufferSearchBar) {
	mut pending_owners_1 := pending_snapshot(bar)
	for pending_owners_1.len > 0 {
		pending := pending_owners_1.pop()
		pending.done.cancel()
		emit(mut bar, Effect{ kind: .cancel_search, request_id: pending.id })
	}
	bar.pending_search.clear()
}

pub fn clear_active_searchable_item_matches(mut bar BufferSearchBar) {
	mut item_owners_2 := active_item(bar)
	for item_owners_2.len > 0 {
		mut item := item_owners_2.pop()

		bar.active_match_index = none
		bar.searchable_items_with_matches.delete(item.handle.id)
		emit(mut bar, Effect{ kind: .clear_matches, item_id: item.handle.id })
	}
}

pub fn has_active_match(bar &BufferSearchBar) bool { return bar.active_match_index != none }

pub fn clear_matches(mut bar BufferSearchBar) {
	mut active_id := u64(0)
	mut item_owners_3 := active_item(bar)
	for item_owners_3.len > 0 {
		mut item := item_owners_3.pop()

		active_id = item.handle.id
	}
	for key in bar.searchable_items_with_matches.keys() {
		mut keep_active := false
		mut cached_owners_4 := cached_matches(bar, key)
		for cached_owners_4.len > 0 {
			cached := cached_owners_4.pop()
			if cached.item.is_alive() {
				if key == active_id {
					keep_active = true
				} else {
					emit(mut bar, Effect{ kind: .clear_matches, item_id: key })
				}
			}
		}
		if !keep_active { bar.searchable_items_with_matches.delete(key) }
	}
}

pub fn update_matches(mut bar BufferSearchBar, reuse_existing_query bool, add_to_history bool) SearchReceiver {
	state := arc.new_atomic(0)
	receiver := SearchReceiver{ state: state.clone() }
	sender := SearchSender{ resource: arc.new(SenderState{ state: state }) }
	query_text := query(bar)
	cancel_pending_search(mut bar)
	if bar.settings.macos { bar.pending_external_query.clear() }
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 {
		sender.cancel()
		return receiver
	}
	mut item := item_lookup.pop()

	bar.query_error = none
	if query_text.len == 0 {
		clear_active_searchable_item_matches(mut bar)
		sender.complete()
		notify(mut bar)
		return receiver
	}
	shared_query := compiled_query(bar, reuse_existing_query, &query_text) or {
		bar.active_search.clear()
		bar.query_error = err.msg()
		clear_active_searchable_item_matches(mut bar)
		notify(mut bar)
		sender.cancel()
		return receiver
	}
	bar.active_search = [shared_query.clone()]
	id := allocate_request(mut bar)
	bar.requests << Request{
		id:         id
		kind:       .find_matches
		bar:        bar.identity.downgrade()
		item:       [item.handle.downgrade()]
		start_item: [item.handle.clone()]
		query:      [shared_query.clone()]
	}
	bar.pending_search = [PendingSearch{
		id:             id
		item:           item.handle.downgrade()
		query_text:     shared_query.get().text.clone()
		add_to_history: add_to_history
		done:           sender
	}]
	return receiver
}

fn compiled_query(bar &BufferSearchBar, reuse bool, text &string) !arc.Arc[SearchQuery] {
	if reuse {
		mut existing_owners_5 := active_query(bar)
		for existing_owners_5.len > 0 {
			existing := existing_owners_5.pop()
			return existing.clone()
		}
	}
	// Only empty path matchers are needed for a buffer query.
	spec := QuerySpec{
		text:               text.clone()
		regex:              bar.search_options.has(.regex)
		whole_word:         bar.search_options.has(.whole_word)
		case_sensitive:     bar.search_options.has(.case_sensitive)
		one_match_per_line: bar.search_options.has(.regex) && bar.search_options.has(.one_match_per_line)
	}
	compiled := bar.host.compile_query(&spec)!
	return arc.new(SearchQuery{ text: text.clone(), options: bar.search_options, compiled: compiled })
}

fn cached_matches(bar &BufferSearchBar, item_id u64) []MatchSet {
	if item_id in bar.searchable_items_with_matches { return [bar.searchable_items_with_matches[item_id].clone()] }
	return []MatchSet{}
}

// A native search supplies the exact opaque matches and SearchToken. A replaced
// task cannot commit stale matches, add history or wake a cancelled receiver.
pub fn complete_search(mut bar BufferSearchBar, request_id u64, matches []SearchMatch, token u64) bool {
	mut pending_lookup := pending_snapshot(bar)
	if pending_lookup.len == 0 { return false }
	pending := pending_lookup.pop()
	if pending.id != request_id { return false }
	if !pending.item.is_alive() {
		pending.done.cancel()
		bar.pending_search.clear()
		return false
	}
	item_id := pending.item.id
	add_to_history := pending.add_to_history
	query_text := pending.query_text.clone()
	activate_after := pending.activate_after
	activate_only_deployed := pending.activate_only_deployed
	pasteboard_after := pending.pasteboard_after
	bar.searchable_items_with_matches[item_id] = MatchSet{ item: pending.item.clone(), matches: matches, token: token }
	update_match_index(mut bar)
	if add_to_history { apply_history(mut bar, .add, &query_text) }
	if !bar.dismissed {
		mut cached_owners_6 := cached_matches(bar, item_id)
		for cached_owners_6.len > 0 {
			cached := cached_owners_6.pop()
			if cached.matches.len == 0 {
				emit(mut bar, Effect{ kind: .clear_matches, item_id: item_id })
			} else {
				emit_match_effect(mut bar, .update_matches, &cached, bar.active_match_index)
			}
		}
	}
	pending.done.complete()
	bar.pending_search.clear()
	notify(mut bar)
	if activate_after && (!activate_only_deployed || !bar.dismissed) {
		activate_current_match(mut bar)
	}
	if pasteboard_after && bar.settings.macos { update_find_pasteboard(mut bar) }
	return true
}

pub fn fail_search(mut bar BufferSearchBar, request_id u64, message string) bool {
	mut pending_owners_7 := pending_snapshot(bar)
	for pending_owners_7.len > 0 {
		pending := pending_owners_7.pop()
		if pending.id != request_id { return false }
		pending.done.cancel()
		bar.errors << message
		bar.pending_search.clear()
		return true
	}
	return false
}

fn after_search(mut bar BufferSearchBar, receiver &SearchReceiver, only_deployed bool, pasteboard bool) {
	if receiver.status() == .ready {
		if !only_deployed || !bar.dismissed { activate_current_match(mut bar) }
		if pasteboard && bar.settings.macos { update_find_pasteboard(mut bar) }
	} else if receiver.status() == .pending {
		mut snapshots := pending_snapshot(bar)
		if snapshots.len > 0 {
			mut pending := snapshots.pop()
			pending.activate_after = true
			pending.activate_only_deployed = only_deployed
			pending.pasteboard_after = pasteboard
			bar.pending_search = [pending]
		}
	}
}

pub fn search_suggested(mut bar BufferSearchBar, seed_query_override ?SeedQuerySetting) {
	if suggestion := query_suggestion(mut bar, seed_query_override) {
		text := if bar.default_options.has(.regex) {
			escape_regex(&suggestion)
		} else {
			suggestion.clone()
		}
		receiver := search(mut bar, &text, bar.default_options, true)
		after_search(mut bar, &receiver, true, false)
		return
	}
	if bar.settings.macos {
		mut pending_owners_8 := external_query(bar)
		for pending_owners_8.len > 0 {
			pending := pending_owners_8.pop()
			text := pending.text.clone()
			options := pending.options
			bar.pending_external_query.clear()
			receiver := search(mut bar, &text, options, true)
			after_search(mut bar, &receiver, true, false)
		}
	}
}

fn escape_regex(text &string) string {
	mut result := ''
	for character in text.runes() {
		if character in [`\\`, `.`, `+`, `*`, `?`, `(`, `)`, `|`, `[`, `]`, `{`, `}`, `^`, `$`,
			`#`, `&`, `-`, `~`] {
			result += '\\'
		}
		result += character.str()
	}
	return result
}

fn emit_match_effect(mut bar BufferSearchBar, kind EffectKind, cached &MatchSet, index ?int) {
	emit(mut bar, Effect{
		kind:    kind
		item_id: cached.item.id
		matches: cached.matches.clone()
		token:   cached.token
		index:   index
	})
}

pub fn reverse_direction_if_backwards(bar &BufferSearchBar, direction Direction) Direction {
	if bar.search_options.has(.backwards) { return if direction == .next { .prev } else { .next } }
	return direction
}

pub fn update_match_index(mut bar BufferSearchBar) {
	mut new_index := ?int(none)
	mut item_owners_9 := active_item(bar)
	for item_owners_9.len > 0 {
		mut item := item_owners_9.pop()

		mut cached_owners_10 := cached_matches(bar, item.handle.id)
		for cached_owners_10.len > 0 {
			cached := cached_owners_10.pop()
			request := MatchNavigation{
				item_id:   item.handle.id
				direction: reverse_direction_if_backwards(bar, .next)
				matches:   cached.matches.clone()
				token:     cached.token
			}
			reply := bar.host.active_match_index(&request) or {
				bar.errors << err.msg()
				return
			}
			new_index = reply.index
		}
	}
	if new_index == bar.active_match_index { return }
	bar.active_match_index = new_index
	if !bar.dismissed {
		mut item_owners_11 := active_item(bar)
		for item_owners_11.len > 0 {
			mut item := item_owners_11.pop()

			mut cached_owners_12 := cached_matches(bar, item.handle.id)
			for cached_owners_12.len > 0 {
				cached := cached_owners_12.pop()
				if cached.matches.len != 0 {
					emit_match_effect(mut bar, .update_matches, &cached, new_index)
				}
			}
		}
	}
	notify(mut bar)
}

pub fn activate_current_match(mut bar BufferSearchBar) {
	if index := bar.active_match_index {
		mut item_owners_13 := active_item(bar)
		for item_owners_13.len > 0 {
			mut item := item_owners_13.pop()

			mut cached_owners_14 := cached_matches(bar, item.handle.id)
			for cached_owners_14.len > 0 {
				cached := cached_owners_14.pop()
				emit_match_effect(mut bar, .activate_match, &cached, index)
			}
		}
	}
}

pub fn select_next_match(mut bar BufferSearchBar) { select_match(mut bar, .next, 1) }

pub fn select_prev_match(mut bar BufferSearchBar) { select_match(mut bar, .prev, 1) }

pub fn select_all_matches(mut bar BufferSearchBar) {
	if bar.dismissed || bar.active_match_index == none { return }
	mut item_owners_15 := active_item(bar)
	for item_owners_15.len > 0 {
		mut item := item_owners_15.pop()

		mut cached_owners_16 := cached_matches(bar, item.handle.id)
		for cached_owners_16.len > 0 {
			cached := cached_owners_16.pop()
			emit_match_effect(mut bar, .select_matches, &cached, none)
			focus_editor(mut bar)
		}
	}
}

pub fn select_match(mut bar BufferSearchBar, direction Direction, count int) {
	if count < 0 { return }
	if bar.settings.macos {
		mut pending_owners_17 := external_query(bar)
		for pending_owners_17.len > 0 {
			pending := pending_owners_17.pop()
			text := pending.text.clone()
			options := pending.options
			bar.pending_external_query.clear()
			receiver := search(mut bar, &text, options, true)
			after_search(mut bar, &receiver, false, false)
			return
		}
	}
	index := bar.active_match_index or { return }
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return }
	mut item := item_lookup.pop()

	mut cached_lookup := cached_matches(bar, item.handle.id)
	if cached_lookup.len == 0 { return }
	cached := cached_lookup.pop()
	if cached.matches.len == 0 { return }
	// wrapscan=false forbids wrapping beyond the first or last match.
	if !bar.settings.search_wrap && ((direction == .next && u64(index) + u64(count) >= u64(cached.matches.len))
		|| (direction == .prev && index < count)) {
		emit(mut bar, Effect{ kind: .no_more_matches })
		return
	}
	request := MatchNavigation{
		item_id:   item.handle.id
		direction: direction
		matches:   cached.matches.clone()
		token:     cached.token
		index:     index
		count:     count
	}
	new_index := bar.host.match_index_for_direction(&request) or {
		bar.errors << err.msg()
		return
	}
	bar.active_match_index = new_index
	emit_match_effect(mut bar, .update_matches, &cached, new_index)
	emit_match_effect(mut bar, .activate_match, &cached, new_index)
}

pub fn select_first_match(mut bar BufferSearchBar) {
	mut item_owners_18 := active_item(bar)
	for item_owners_18.len > 0 {
		mut item := item_owners_18.pop()

		mut cached_owners_19 := cached_matches(bar, item.handle.id)
		for cached_owners_19.len > 0 {
			cached := cached_owners_19.pop()
			if cached.matches.len == 0 { return }
			emit_match_effect(mut bar, .update_matches, &cached, 0)
			emit_match_effect(mut bar, .activate_match, &cached, 0)
		}
	}
}

pub fn select_last_match(mut bar BufferSearchBar) {
	mut item_owners_20 := active_item(bar)
	for item_owners_20.len > 0 {
		mut item := item_owners_20.pop()

		mut cached_owners_21 := cached_matches(bar, item.handle.id)
		for cached_owners_21.len > 0 {
			cached := cached_owners_21.pop()
			if cached.matches.len == 0 { return }
			index := cached.matches.len - 1
			emit_match_effect(mut bar, .update_matches, &cached, index)
			emit_match_effect(mut bar, .activate_match, &cached, index)
		}
	}
}

pub fn replace_next(mut bar BufferSearchBar) {
	if bar.dismissed { return }
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return }
	mut item := item_lookup.pop()

	mut query_lookup := active_query(bar)
	if query_lookup.len == 0 { return }
	shared_query := query_lookup.pop()
	mut cached_lookup := cached_matches(bar, item.handle.id)
	if cached_lookup.len == 0 { return }
	cached := cached_lookup.pop()
	if index := bar.active_match_index {
		if index < 0 || index >= cached.matches.len { return }
		compiled := shared_query.get()
		replacement_query := SearchQuery{
			text:        compiled.text.clone()
			options:     compiled.options
			compiled:    compiled.compiled.clone()
			replacement: replacement(bar)
		}
		emit(mut bar, Effect{
			kind:    .replace
			item_id: item.handle.id
			matches: [cached.matches[index].clone()]
			token:   cached.token
			query:   [replacement_query]
		})
		select_next_match(mut bar)
	}
	emit(mut bar, Effect{ kind: .stop_propagation })
}

pub fn replace_all(mut bar BufferSearchBar) {
	if bar.dismissed { return }
	mut item_lookup := active_item(bar)
	if item_lookup.len == 0 { return }
	mut item := item_lookup.pop()

	mut query_lookup := active_query(bar)
	if query_lookup.len == 0 { return }
	shared_query := query_lookup.pop()
	mut cached_lookup := cached_matches(bar, item.handle.id)
	if cached_lookup.len == 0 { return }
	cached := cached_lookup.pop()
	compiled := shared_query.get()
	replacement_query := SearchQuery{
		text:        compiled.text.clone()
		options:     compiled.options
		compiled:    compiled.compiled.clone()
		replacement: replacement(bar)
	}
	emit(mut bar, Effect{
		kind:    .replace_all
		item_id: item.handle.id
		matches: cached.matches.clone()
		token:   cached.token
		query:   [replacement_query]
	})
}

pub fn match_exists(mut bar BufferSearchBar) bool {
	update_match_index(mut bar)
	return bar.active_match_index != none
}
