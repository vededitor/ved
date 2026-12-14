// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesearchable

import sync.arc
import modules.gpui.gpuisubscription

fn sample_matches(type_id u64) Matches {
	return new_matches(type_id, [Match{ type_id: type_id, payload: 'first'.to_owned() },
		Match{ type_id: type_id, payload: 'second'.to_owned() },
		Match{ type_id: type_id, payload: 'third'.to_owned() }])
}

fn test_source_defaults_and_direction_wraparound() {
	mut item := new_item(7, '', ItemCallbacks{})
	mut window := Window{}
	mut app := App{}
	assert new_search_token(53).value() == 53
	assert SearchToken{}.value() == 0
	assert Direction.next.opposite() == .prev
	assert Direction.prev.opposite() == .next
	assert SearchOptions{} == SearchOptions{ case: false }
	assert item.supported_options() == SearchOptions{ case: true, word: true, regex: true, replacement: true, selection: true, select_all: true }
	assert item.has_filtered_search_ranges()
	item.search_bar_visibility_changed(true, mut window, mut app) or { panic(err) }
	item.toggle_filtered_search_ranges(.selection, mut window, mut app) or { panic(err) }
	item.set_select_search_options(SelectSearchOptions{ case_sensitive: true }, mut app) or { panic(err) }
	empty := item.get_matches(mut window, mut app) or { panic(err) }
	assert empty.matches().len() == 0
	assert empty.token.value() == 0
	matches := sample_matches(7)
	for current in 0 .. 3 {
		for count in [uint(0), 1, 2, 3, 7, 100] {
			assert (item.match_index_for_direction(&matches, uint(current), .next, count, SearchToken{}, mut window, mut app) or { panic(err) }) == (uint(current) + count) % 3
			assert (item.match_index_for_direction(&matches, uint(current), .prev, count, SearchToken{}, mut window, mut app) or { panic(err) }) == (uint(current) + 3 - count % 3) % 3
		}
	}
	assert app.notifications == 0
	assert window.notifications == 0
	if _ := item.clear_matches(mut window, mut app) {
		assert false
	} else {
		assert err.msg().contains('not connected')
	}
}

fn options(_ &ItemData) SearchOptions { return SearchOptions{ case: true, find_in_results: true } }

fn clear(mut data ItemData, mut window Window, mut app App) ! {
	data.payload += '|clear'
	window.notifications++
	app.notifications++
}

fn update(mut data ItemData, matches &Matches, active ?uint, token SearchToken, mut _ Window, mut _ App) ! {
	assert matches.len() == 3
	assert (active or { panic('active') }) == 1
	assert token.value() == 9
	data.payload += '|update'
}

fn suggestion(mut data ItemData, seed ?SeedQuerySetting, mut _ Window, mut _ App) !string {
	assert (seed or { panic('seed') }) == .selection
	data.payload += '|suggest'
	return 'suggested'
}

fn activate(mut data ItemData, index uint, matches &Matches, token SearchToken, mut _ Window, mut _ App) ! {
	assert index == 2
	assert matches.len() == 3
	assert token.value() == 9
	data.payload += '|activate'
}

fn select_matches(mut data ItemData, matches &Matches, token SearchToken, mut _ Window, mut _ App) ! {
	assert matches.len() == 3
	assert token.value() == 9
	data.payload += '|select'
}

fn replace_match(mut data ItemData, value &Match, query &SearchQuery, token SearchToken, mut _ Window, mut _ App) ! {
	assert query.query == 'query'
	assert token.value() == 9
	data.payload += '|' + value.payload
}

fn visible(mut data ItemData, state bool, mut _ Window, mut _ App) ! {
	assert state
	data.payload += '|visible'
}

fn filter(mut data ItemData, enabled ?FilteredSearchRange, mut _ Window, mut _ App) ! {
	assert (enabled or { panic('filter') }) == .default_range
	data.payload += '|filter'
}

fn selection(mut data ItemData, settings ?SelectSearchOptions, mut _ App) ! {
	options := settings or { panic('options') }
	assert options.whole_word
	data.payload += '|selection'
}

fn active(mut data ItemData, direction Direction, matches &Matches, token SearchToken, mut _ Window, mut _ App) !OptionalIndex {
	assert direction == .prev
	assert matches.len() == 3
	assert token.value() == 9
	data.payload += '|active'
	return OptionalIndex{ index: uint(2) }
}

fn find(mut data ItemData, query arc.Arc[SearchQuery], mut window Window, mut app App) !Matches {
	mut owned := query
	defer { owned.drop() }
	assert owned.get().query == 'query'
	data.payload += '|find'
	window.notifications++
	app.notifications++
	return sample_matches(data.match_type)
}

fn callbacks() ItemCallbacks {
	return ItemCallbacks{ supported_options: options, clear_matches: clear, update_matches: update, query_suggestion: suggestion, activate_match: activate, select_matches: select_matches, replace: replace_match, find_matches: find, active_match_index: active, search_bar_visibility_changed: visible, toggle_filtered_search_ranges: filter, set_select_search_options: selection }
}

fn test_handle_forwards_typed_operations_and_default_replace_all_order() {
	handle := new_handle(101, new_item(7, ''.to_owned(), callbacks()))
	mut window := Window{}
	mut app := App{}
	matches := sample_matches(7)
	token := new_search_token(9)
	query := SearchQuery{ query: 'query' }
	assert handle.supported_options(&app).find_in_results
	assert !handle.has_filtered_search_ranges()
	handle.clear_matches(mut window, mut app) or { panic(err) }
	handle.update_matches(&matches, uint(1), token, mut window, mut app) or { panic(err) }
	assert (handle.query_suggestion(.selection, mut window, mut app) or { panic(err) }) == 'suggested'
	handle.activate_match(2, &matches, token, mut window, mut app) or { panic(err) }
	handle.select_matches(&matches, token, mut window, mut app) or { panic(err) }
	handle.replace(matches.at(1), &query, token, mut window, mut app) or { panic(err) }
	mut iterator := matches.iterator()
	handle.replace_all(mut iterator, &query, token, mut window, mut app) or { panic(err) }
	assert iterator.next() == none
	handle.search_bar_visibility_changed(true, mut window, mut app) or { panic(err) }
	handle.toggle_filtered_search_ranges(.default_range, mut window, mut app) or { panic(err) }
	handle.set_select_search_options(SelectSearchOptions{ whole_word: true }, mut app) or { panic(err) }
	assert ((handle.active_match_index(.prev, &matches, token, mut window, mut app) or { panic(err) }).index or { panic('active') }) == 2
	wrong := sample_matches(8)
	assert (handle.active_match_index(.prev, &wrong, token, mut window, mut app) or { panic(err) }).index == none
	assert handle.inner.get().item.data.payload == '|clear|update|suggest|activate|select|second|first|second|third|visible|filter|selection|active'
	assert window.notifications == 1
	assert app.notifications == 1
}

fn token_find(mut data ItemData, _ &ItemCallbacks, query arc.Arc[SearchQuery], mut window Window, mut app App) !MatchesWithToken {
	return with_token(find(mut data, query, mut window, mut app)!, new_search_token(77))
}

fn test_find_erasure_and_default_or_custom_tokens() {
	mut app := App{}
	mut window := Window{}
	handle := new_handle(1, new_item(7, ''.to_owned(), callbacks()))
	values := handle.find_matches(arc.new(SearchQuery{ query: 'query' }), mut window, mut app) or { panic(err) }
	assert values.type_id() == 7
	assert values.at(0).get().payload == 'first'
	default_result := handle.find_matches_with_token(arc.new(SearchQuery{ query: 'query' }), mut window, mut app) or { panic(err) }
	assert default_result.token.value() == 0
	assert default_result.matches().len() == 3
	custom := new_handle(2, new_item(7, '', ItemCallbacks{ find_matches: find, find_matches_with_token: token_find }))
	custom_result := custom.find_matches_with_token(arc.new(SearchQuery{ query: 'query' }), mut window, mut app) or { panic(err) }
	assert custom_result.token.value() == 77
	assert custom_result.matches().at(2).get().payload == 'third'
}

fn expired_entity() WeakSearchableItemHandle {
	handle := new_handle(50, new_item(7, 'payload'.to_owned(), ItemCallbacks{}))
	weak := handle.downgrade()
	copy := handle.boxed_clone()
	assert copy.equals(&handle)
	assert copy.downgrade().equals(&weak)
	view := view_from_borrowed(&handle)
	assert view.item_id() == 50
	consumed_view := view_from_owned(copy)
	assert consumed_view.item_id() == 50
	return weak
}

fn feed_id(id u64) ! {
	assert id == 50
}

fn test_strong_weak_identity_view_conversion_and_final_expiry() {
	app := App{}
	weak := expired_entity()
	assert weak.id() == 50
	weak.hash(&IdHasher{ write_u64: feed_id }) or { panic(err) }
	assert weak.upgrade(&app) == none
	any_weak := weak.into_any()
	assert any_weak.entity_id == 50
	assert any_weak.upgrade(&app) == none
	mut handle := new_handle(60, new_item(7, '', ItemCallbacks{}))
	weak_live := handle.downgrade()
	mut retained := weak_live.upgrade(&app) or { panic('missing live entity') }
	handle.drop()
	assert retained.item_id() == 60
	retained.drop()
	assert weak_live.upgrade(&app) == none
}

fn retained_match() (MatchRef, arc.Weak[MatchStorage]) {
	matches := sample_matches(7)
	return matches.at(1), matches.storage.downgrade()
}

fn test_retained_match_view_and_final_storage_cleanup() {
	mut value, weak := retained_match()
	assert value.get().payload == 'second'
	value.drop()
	assert weak.upgrade() == none
}

struct TestUnsubscribe implements Owned, Drop {
	handler SearchEventHandler
}

fn (mut action TestUnsubscribe) run() {
	assert action.handler.payload == 'event'
}

fn (mut action TestUnsubscribe) drop() { action.handler.drop() }

fn event_handler(payload &string, event &SearchEvent, mut window Window, mut app App) ! {
	assert *payload == 'event'
	assert event.kind == .matches_invalidated
	window.notifications++
	app.notifications++
}

fn subscribe(handle &SearchableItemHandle, handler SearchEventHandler, mut window Window, mut app App) !gpuisubscription.Subscription {
	assert handle.item_id() == 1
	event := SearchEvent{ kind: .matches_invalidated }
	handler.invoke(&event, mut window, mut app)!
	return gpuisubscription.new_subscription(TestUnsubscribe{ handler: handler })
}

fn test_event_subscription_forwarding_and_unavailable_service() {
	handle := new_handle(1, new_item(1, '', ItemCallbacks{}))
	mut app := App{}
	mut window := Window{ subscribe: subscribe }
	mut subscription := handle.subscribe_to_search_events(mut window, mut app, SearchEventHandler{ payload: 'event'.to_owned(), call: event_handler }) or { panic(err) }
	assert app.notifications == 1
	assert window.notifications == 1
	subscription.drop()
	mut missing := Window{}
	if _ := handle.subscribe_to_search_events(mut missing, mut app, SearchEventHandler{}) {
		assert false
	} else {
		assert err.msg().contains('not connected')
	}
}

fn replace_only_first(mut data ItemData, callbacks &ItemCallbacks, mut matches MatchIterator, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	mut first := matches.next() or { return }
	defer { first.drop() }
	callbacks.replace(mut data, first.get(), query, token, mut window, mut app)!
}

fn test_custom_replace_all_preserves_unconsumed_iterator_and_cast_scope() {
	handle := new_handle(1, new_item(7, ''.to_owned(), ItemCallbacks{ replace: replace_match, replace_all: replace_only_first }))
	first := sample_matches(7)
	second := sample_matches(8)
	mut iterator := new_match_iterator([first.at(0), second.at(1)])
	mut app := App{}
	mut window := Window{}
	query := SearchQuery{ query: 'query' }
	handle.replace_all(mut iterator, &query, new_search_token(9), mut window, mut app) or { panic(err) }
	assert handle.inner.get().item.data.payload == '|first'
	mut remainder := iterator.next() or { panic('unconsumed match') }
	assert remainder.type_id() == 8
	assert remainder.get().payload == 'second'
	remainder.drop()
	assert iterator.next() == none
}

fn expired_query() arc.Weak[SearchQuery] {
	handle := new_handle(1, new_item(1, '', ItemCallbacks{}))
	query := arc.new(SearchQuery{ query: 'owned'.to_owned() })
	weak := query.downgrade()
	mut app := App{}
	mut window := Window{}
	if _ := handle.find_matches_with_token(query, mut window, mut app) {
		assert false
	} else {
		assert err.msg().contains('not connected')
	}
	return weak
}

fn expired_result() arc.Weak[MatchStorage] {
	result := with_token(sample_matches(7), new_search_token(5))
	weak := result.values.storage.downgrade()
	values := result.matches()
	assert values.len() == 3
	return weak
}

fn test_owned_query_and_result_cleanup() {
	query_weak := expired_query()
	assert query_weak.upgrade() == none
	result_weak := expired_result()
	assert result_weak.upgrade() == none
}
