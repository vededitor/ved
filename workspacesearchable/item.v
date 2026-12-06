// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesearchable

import sync.arc

pub struct OptionalIndex implements Copy {
pub:
	index ?uint
}

pub struct ItemCallbacks {
pub:
	supported_options             fn (&ItemData) SearchOptions                                                = default_supported_options
	search_bar_visibility_changed fn (mut ItemData, bool, mut Window, mut App) !                              = default_search_bar_visibility_changed
	has_filtered_search_ranges    fn (mut ItemData, &ItemCallbacks) bool                                      = default_has_filtered_search_ranges
	toggle_filtered_search_ranges fn (mut ItemData, ?FilteredSearchRange, mut Window, mut App) !              = default_toggle_filtered_search_ranges
	get_matches                   fn (&ItemData, mut Window, mut App) !MatchesWithToken                       = default_get_matches
	clear_matches                 fn (mut ItemData, mut Window, mut App) !                                    = missing_clear_matches
	update_matches                fn (mut ItemData, &Matches, ?uint, SearchToken, mut Window, mut App) !      = missing_update_matches
	query_suggestion              fn (mut ItemData, ?SeedQuerySetting, mut Window, mut App) !string           = missing_query_suggestion
	activate_match                fn (mut ItemData, uint, &Matches, SearchToken, mut Window, mut App) !       = missing_activate_match
	select_matches                fn (mut ItemData, &Matches, SearchToken, mut Window, mut App) !             = missing_select_matches
	replace                       fn (mut ItemData, &Match, &SearchQuery, SearchToken, mut Window, mut App) ! = missing_replace
	replace_all                   fn (mut ItemData, &ItemCallbacks, mut MatchIterator, &SearchQuery, SearchToken, mut Window, mut App) ! = default_replace_all
	match_index_for_direction     fn (mut ItemData, &Matches, uint, Direction, uint, SearchToken, mut Window, mut App) !uint             = default_match_index_for_direction
	find_matches                  fn (mut ItemData, arc.Arc[SearchQuery], mut Window, mut App) !Matches = missing_find_matches
	find_matches_with_token       fn (mut ItemData, &ItemCallbacks, arc.Arc[SearchQuery], mut Window, mut App) !MatchesWithToken = default_find_matches_with_token
	active_match_index            fn (mut ItemData, Direction, &Matches, SearchToken, mut Window, mut App) !OptionalIndex        = missing_active_match_index
	set_select_search_options     fn (mut ItemData, ?SelectSearchOptions, mut App) ! = default_set_select_search_options
}

fn default_supported_options(_ &ItemData) SearchOptions {
	return SearchOptions{ case: true, word: true, regex: true, replacement: true, selection: true, select_all: true, find_in_results: false }
}

pub fn (item &SearchableItem) supported_options() SearchOptions {
	operation := item.callbacks.supported_options
	return operation(&item.data)
}

fn default_search_bar_visibility_changed(mut _ ItemData, _ bool, mut _ Window, mut _ App) ! {
}

pub fn (mut item SearchableItem) search_bar_visibility_changed(visible bool, mut window Window, mut app App) ! {
	operation := item.callbacks.search_bar_visibility_changed
	operation(mut item.data, visible, mut window, mut app)!
}

fn default_has_filtered_search_ranges(mut data ItemData, callbacks &ItemCallbacks) bool {
	return callbacks.supported_options(&data).selection
}

pub fn (mut item SearchableItem) has_filtered_search_ranges() bool {
	operation := item.callbacks.has_filtered_search_ranges
	return operation(mut item.data, &item.callbacks)
}

fn default_toggle_filtered_search_ranges(mut _ ItemData, _ ?FilteredSearchRange, mut _ Window, mut _ App) ! {
}

pub fn (mut item SearchableItem) toggle_filtered_search_ranges(enabled ?FilteredSearchRange, mut window Window, mut app App) ! {
	operation := item.callbacks.toggle_filtered_search_ranges
	operation(mut item.data, enabled, mut window, mut app)!
}

fn default_get_matches(data &ItemData, mut _ Window, mut _ App) !MatchesWithToken {
	return with_token(new_matches(data.match_type, []Match{}), SearchToken{})
}

pub fn (item &SearchableItem) get_matches(mut window Window, mut app App) !MatchesWithToken {
	operation := item.callbacks.get_matches
	return operation(&item.data, mut window, mut app)!
}

fn missing_clear_matches(mut _ ItemData, mut _ Window, mut _ App) ! {
	return error('searchable item clear_matches service is not connected')
}

pub fn (mut item SearchableItem) clear_matches(mut window Window, mut app App) ! {
	operation := item.callbacks.clear_matches
	operation(mut item.data, mut window, mut app)!
}

fn missing_update_matches(mut _ ItemData, _ &Matches, _ ?uint, _ SearchToken, mut _ Window, mut _ App) ! {
	return error('searchable item update_matches service is not connected')
}

pub fn (mut item SearchableItem) update_matches(matches &Matches, active_match_index ?uint, token SearchToken, mut window Window, mut app App) ! {
	operation := item.callbacks.update_matches
	operation(mut item.data, matches, active_match_index, token, mut window, mut app)!
}

fn missing_query_suggestion(mut _ ItemData, _ ?SeedQuerySetting, mut _ Window, mut _ App) !string {
	return error('searchable item query_suggestion service is not connected')
}

pub fn (mut item SearchableItem) query_suggestion(seed_query_override ?SeedQuerySetting, mut window Window, mut app App) !string {
	operation := item.callbacks.query_suggestion
	return operation(mut item.data, seed_query_override, mut window, mut app)!
}

fn missing_activate_match(mut _ ItemData, _ uint, _ &Matches, _ SearchToken, mut _ Window, mut _ App) ! {
	return error('searchable item activate_match service is not connected')
}

pub fn (mut item SearchableItem) activate_match(index uint, matches &Matches, token SearchToken, mut window Window, mut app App) ! {
	operation := item.callbacks.activate_match
	operation(mut item.data, index, matches, token, mut window, mut app)!
}

fn missing_select_matches(mut _ ItemData, _ &Matches, _ SearchToken, mut _ Window, mut _ App) ! {
	return error('searchable item select_matches service is not connected')
}

pub fn (mut item SearchableItem) select_matches(matches &Matches, token SearchToken, mut window Window, mut app App) ! {
	operation := item.callbacks.select_matches
	operation(mut item.data, matches, token, mut window, mut app)!
}

fn missing_replace(mut _ ItemData, _ &Match, _ &SearchQuery, _ SearchToken, mut _ Window, mut _ App) ! {
	return error('searchable item replace service is not connected')
}

pub fn (mut item SearchableItem) replace(value &Match, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	operation := item.callbacks.replace
	operation(mut item.data, value, query, token, mut window, mut app)!
}

fn default_replace_all(mut data ItemData, callbacks &ItemCallbacks, mut matches MatchIterator, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	for {
		mut value := matches.next() or { break }
		callbacks.replace(mut data, value.get(), query, token, mut window, mut app) or {
			value.drop()
			return err
		}
		value.drop()
	}
}

pub fn (mut item SearchableItem) replace_all(mut matches MatchIterator, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	operation := item.callbacks.replace_all
	operation(mut item.data, &item.callbacks, mut matches, query, token, mut window, mut app)!
}

fn default_match_index_for_direction(mut _ ItemData, matches &Matches, current_index uint, direction Direction, count uint, _ SearchToken, mut _ Window, mut _ App) !uint {
	length := matches.len()
	assert length > 0, 'cannot navigate an empty match set'
	if direction == .prev {
		offset := count % length
		return if current_index >= offset {
			current_index - offset
		} else {
			length - (offset - current_index)
		}
	}
	return (current_index + count) % length
}

pub fn (mut item SearchableItem) match_index_for_direction(matches &Matches, current_index uint, direction Direction, count uint, token SearchToken, mut window Window, mut app App) !uint {
	operation := item.callbacks.match_index_for_direction
	return operation(mut item.data, matches, current_index, direction, count, token, mut window, mut app)!
}

fn missing_find_matches(mut _ ItemData, query arc.Arc[SearchQuery], mut _ Window, mut _ App) !Matches {
	mut owned := query
	owned.drop()
	return error('searchable item find_matches service is not connected')
}

pub fn (mut item SearchableItem) find_matches(query arc.Arc[SearchQuery], mut window Window, mut app App) !Matches {
	operation := item.callbacks.find_matches
	return operation(mut item.data, query, mut window, mut app)!
}

fn default_find_matches_with_token(mut data ItemData, callbacks &ItemCallbacks, query arc.Arc[SearchQuery], mut window Window, mut app App) !MatchesWithToken {
	return with_token(callbacks.find_matches(mut data, query, mut window, mut app)!, SearchToken{})
}

pub fn (mut item SearchableItem) find_matches_with_token(query arc.Arc[SearchQuery], mut window Window, mut app App) !MatchesWithToken {
	operation := item.callbacks.find_matches_with_token
	return operation(mut item.data, &item.callbacks, query, mut window, mut app)!
}

fn missing_active_match_index(mut _ ItemData, _ Direction, _ &Matches, _ SearchToken, mut _ Window, mut _ App) !OptionalIndex {
	return error('searchable item active_match_index service is not connected')
}

pub fn (mut item SearchableItem) active_match_index(direction Direction, matches &Matches, token SearchToken, mut window Window, mut app App) !OptionalIndex {
	operation := item.callbacks.active_match_index
	return operation(mut item.data, direction, matches, token, mut window, mut app)!
}

fn default_set_select_search_options(mut _ ItemData, _ ?SelectSearchOptions, mut _ App) ! {
}

pub fn (mut item SearchableItem) set_select_search_options(search_options ?SelectSearchOptions, mut app App) ! {
	operation := item.callbacks.set_select_search_options
	operation(mut item.data, search_options, mut app)!
}
