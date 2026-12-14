// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesearchable

import modules.gpui.gpuisubscription

pub struct SearchToken implements Copy {
	number u64
}

pub fn new_search_token(value u64) SearchToken { return SearchToken{ number: value } }

pub fn (token &SearchToken) value() u64 { return token.number }

pub enum SearchEventKind {
	matches_invalidated
	active_match_changed
}

pub struct SearchEvent implements Owned, IClone {
pub:
	kind SearchEventKind
}

pub enum Direction {
	next
	prev
}

pub fn (direction Direction) opposite() Direction {
	return if direction == .prev { .next } else { .prev }
}

pub struct SearchOptions implements Copy {
pub:
	case            bool
	word            bool
	regex           bool
	replacement     bool
	selection       bool
	select_all      bool
	find_in_results bool
}

pub enum FilteredSearchRange {
	default_range
	selection
}

pub struct SelectSearchOptions implements Copy {
pub:
	case_sensitive bool
	whole_word     bool
}

pub enum SeedQuerySetting {
	always
	selection
	never
}

pub struct SearchQuery implements Owned {
pub:
	query       string
	replacement string
}

pub struct App implements Owned {
pub mut:
	notifications int
}

pub struct Window implements Owned {
pub:
	subscribe fn (&SearchableItemHandle, SearchEventHandler, mut Window, mut App) !gpuisubscription.Subscription = missing_subscribe
pub mut:
	notifications int
}

pub struct SearchEventHandler implements Owned, Drop {
pub:
	payload string
	call    fn (&string, &SearchEvent, mut Window, mut App) ! = missing_event_handler
}

pub fn (handler &SearchEventHandler) invoke(event &SearchEvent, mut window Window, mut app App) ! {
	handler.call(&handler.payload, event, mut window, mut app)!
}

pub fn (mut handler SearchEventHandler) drop() {
	unsafe { handler.payload.free() }
}

fn missing_event_handler(_ &string, _ &SearchEvent, mut _ Window, mut _ App) ! {
	return error('search event handler is not connected')
}

fn missing_subscribe(_ &SearchableItemHandle, handler SearchEventHandler, mut _ Window, mut _ App) !gpuisubscription.Subscription {
	mut owned := handler
	owned.drop()
	return error('GPUI search-event subscription service is not connected')
}

pub struct ItemData implements Owned, Drop {
pub:
	match_type u64
pub mut:
	payload       string
	notifications int
}

pub fn (mut data ItemData) drop() {
	unsafe { data.payload.free() }
}

pub struct SearchableItem implements Owned, Drop {
pub mut:
	data ItemData
pub:
	callbacks ItemCallbacks
}

pub fn new_item(match_type u64, payload string, callbacks ItemCallbacks) SearchableItem {
	return SearchableItem{ data: ItemData{ match_type: match_type, payload: payload }, callbacks: callbacks }
}

pub fn (mut item SearchableItem) drop() { item.data.drop() }
