// SPDX-License-Identifier: GPL-3.0-or-later
module workspacesearchable

import sync
import sync.arc
import modules.gpui.gpuisubscription

struct ItemMutex implements Owned, Drop {
	lock &sync.RwMutex = sync.new_rwmutex()
mut:
	disposed bool
}

fn (mutex &ItemMutex) begin() {
	assert mutex.lock.try_wlock(), 'searchable entity is already borrowed'
}

fn (mutex &ItemMutex) end() { mutex.lock.unlock() }

fn (mutex &ItemMutex) begin_read() {
	assert mutex.lock.try_rlock(), 'searchable entity is already mutably borrowed'
}

fn (mutex &ItemMutex) end_read() { mutex.lock.runlock() }

fn (mut mutex ItemMutex) drop() {
	if mutex.disposed { return }
	mutex.disposed = true
	mutex.lock.destroy()
	unsafe { free(mutex.lock) }
}

struct EntityState implements Owned, Drop {
	id u64
mut:
	mutex ItemMutex
	item  SearchableItem
}

fn (mut state EntityState) drop() {
	state.item.drop()
	state.mutex.drop()
}

pub struct SearchableItemHandle implements Owned, IClone, Drop {
	inner arc.Arc[EntityState] @[required]
}

pub fn new_handle(id u64, item SearchableItem) SearchableItemHandle {
	return SearchableItemHandle{ inner: arc.new(EntityState{ id: id, item: item }) }
}

pub fn (mut handle SearchableItemHandle) drop() { handle.inner.drop() }

pub fn (handle &SearchableItemHandle) boxed_clone() SearchableItemHandle {
	return SearchableItemHandle{ inner: handle.inner.clone() }
}

pub fn (handle &SearchableItemHandle) clone() SearchableItemHandle { return handle.boxed_clone() }

pub fn (handle &SearchableItemHandle) item_id() u64 { return handle.inner.get().id }

pub fn (handle &SearchableItemHandle) equals(other &SearchableItemHandle) bool {
	return handle.item_id() == other.item_id()
}

pub fn (handle &SearchableItemHandle) downgrade() WeakSearchableItemHandle {
	return WeakSearchableItemHandle{ inner: handle.inner.downgrade(), entity_id: handle.item_id() }
}

pub struct WeakSearchableItemHandle implements Owned, Drop {
	inner     arc.Weak[EntityState] @[required]
	entity_id u64
}

pub fn (mut weak WeakSearchableItemHandle) drop() { weak.inner.drop() }

pub fn (weak &WeakSearchableItemHandle) upgrade(_ &App) ?SearchableItemHandle {
	owner := weak.inner.upgrade() or { return none }
	return SearchableItemHandle{ inner: owner }
}

pub fn (weak &WeakSearchableItemHandle) id() u64 { return weak.entity_id }

pub fn (weak &WeakSearchableItemHandle) equals(other &WeakSearchableItemHandle) bool {
	return weak.id() == other.id()
}

pub struct IdHasher implements Owned {
pub:
	write_u64 fn (u64) ! = missing_hash
}

fn missing_hash(_ u64) ! { return error('entity ID hasher is not connected') }

pub fn (weak &WeakSearchableItemHandle) hash(hasher &IdHasher) ! { hasher.write_u64(weak.id())! }

pub struct AnyWeakEntity implements Owned, Drop {
	inner arc.Weak[EntityState] @[required]
pub:
	entity_id u64
}

pub fn (mut weak AnyWeakEntity) drop() { weak.inner.drop() }

pub fn (weak WeakSearchableItemHandle) into_any() AnyWeakEntity {
	return AnyWeakEntity{ inner: weak.inner.clone(), entity_id: weak.entity_id }
}

pub fn (weak &AnyWeakEntity) upgrade(_ &App) ?AnyView {
	inner := weak.inner.upgrade() or { return none }
	return AnyView{ inner: inner }
}

pub struct AnyView implements Owned, Drop {
	inner arc.Arc[EntityState] @[required]
}

pub fn (mut view AnyView) drop() { view.inner.drop() }

pub fn (view &AnyView) item_id() u64 { return view.inner.get().id }

pub fn view_from_owned(handle SearchableItemHandle) AnyView {
	return AnyView{ inner: handle.inner.clone() }
}

pub fn view_from_borrowed(handle &SearchableItemHandle) AnyView {
	return AnyView{ inner: handle.inner.clone() }
}

pub fn (handle &SearchableItemHandle) subscribe_to_search_events(mut window Window, mut app App, handler SearchEventHandler) !gpuisubscription.Subscription {
	operation := window.subscribe
	return operation(handle, handler, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) supported_options(_ &App) SearchOptions {
	state := handle.inner.get()
	state.mutex.begin_read()
	defer { state.mutex.end_read() }
	return state.item.supported_options()
}

pub fn (handle &SearchableItemHandle) search_bar_visibility_changed(visible bool, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	state.item.search_bar_visibility_changed(visible, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) has_filtered_search_ranges() bool {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	return state.item.has_filtered_search_ranges()
}

pub fn (handle &SearchableItemHandle) toggle_filtered_search_ranges(enabled ?FilteredSearchRange, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	state.item.toggle_filtered_search_ranges(enabled, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) get_matches(mut window Window, mut app App) !MatchesWithToken {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	return state.item.get_matches(mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) clear_matches(mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	state.item.clear_matches(mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) update_matches(matches &Matches, active_match_index ?uint, token SearchToken, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	assert matches.type_id() == state.item.data.match_type, 'search match type mismatch'
	state.item.update_matches(matches, active_match_index, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) query_suggestion(seed_query_override ?SeedQuerySetting, mut window Window, mut app App) !string {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	return state.item.query_suggestion(seed_query_override, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) activate_match(index uint, matches &Matches, token SearchToken, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	assert matches.type_id() == state.item.data.match_type, 'search match type mismatch'
	state.item.activate_match(index, matches, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) select_matches(matches &Matches, token SearchToken, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	assert matches.type_id() == state.item.data.match_type, 'search match type mismatch'
	state.item.select_matches(matches, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) replace(value MatchRef, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	mut owned := value
	defer { owned.drop() }
	assert owned.type_id() == state.item.data.match_type, 'search match type mismatch'
	state.item.replace(owned.get(), query, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) replace_all(mut matches MatchIterator, query &SearchQuery, token SearchToken, mut window Window, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	previous_type := matches.expected_type
	matches.expected_type = state.item.data.match_type
	defer { matches.expected_type = previous_type }
	state.item.replace_all(mut matches, query, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) match_index_for_direction(matches &Matches, current_index uint, direction Direction, count uint, token SearchToken, mut window Window, mut app App) !uint {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	assert matches.type_id() == state.item.data.match_type, 'search match type mismatch'
	return state.item.match_index_for_direction(matches, current_index, direction, count, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) find_matches(query arc.Arc[SearchQuery], mut window Window, mut app App) !Matches {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	result := state.item.find_matches(query, mut window, mut app)!
	assert result.type_id() == state.item.data.match_type, 'search task returned a different match type'
	return result
}

pub fn (handle &SearchableItemHandle) find_matches_with_token(query arc.Arc[SearchQuery], mut window Window, mut app App) !MatchesWithToken {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	result := state.item.find_matches_with_token(query, mut window, mut app)!
	assert result.values.type_id() == state.item.data.match_type, 'search task returned a different match type'
	return result
}

pub fn (handle &SearchableItemHandle) active_match_index(direction Direction, matches &Matches, token SearchToken, mut window Window, mut app App) !OptionalIndex {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	if matches.type_id() != state.item.data.match_type { return OptionalIndex{} }
	return state.item.active_match_index(direction, matches, token, mut window, mut app)!
}

pub fn (handle &SearchableItemHandle) set_select_search_options(search_options ?SelectSearchOptions, mut app App) ! {
	mut state := unsafe { handle.inner.get() }
	state.mutex.begin()
	defer { state.mutex.end() }
	state.item.set_select_search_options(search_options, mut app)!
}
