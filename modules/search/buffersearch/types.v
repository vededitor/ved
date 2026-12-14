// SPDX-License-Identifier: GPL-3.0-or-later
// Modified from Zed buffer_search.rs at the revision recorded in docs/.
module buffersearch

import sync.arc

pub const max_buffer_search_history_size = 50

@[flag]
pub enum SearchOptions {
	whole_word
	case_sensitive
	include_ignored
	regex
	one_match_per_line
	backwards
}

pub enum Direction {
	next
	prev
}

pub enum Event {
	update_location
	dismissed
}

pub enum ToolbarItemLocation {
	hidden
	primary_left
	secondary
}

pub enum BufferKind {
	singleton
	multibuffer
	other
}

pub enum FilteredSearchRange {
	selection
	defaults
}

pub enum SeedQuerySetting {
	always
	selection
	never
}

pub enum EditorEvent {
	focused
	blurred
	edited
	other
}

pub enum SearchEvent {
	matches_invalidated
	active_match_changed
}

pub struct SupportedOptions implements IClone {
pub:
	case            bool
	word            bool
	regex           bool
	replacement     bool
	selection       bool
	select_all      bool
	find_in_results bool
}

pub struct SearchSettings implements IClone {
pub mut:
	options              SearchOptions
	search_wrap          bool = true
	use_smartcase_search bool
	seed_query           SeedQuerySetting = .selection
	macos                bool
}

pub struct Deploy implements IClone {
pub:
	focus                    bool = true
	replace_enabled          bool
	selection_search_enabled bool
}

pub fn deploy_replace() Deploy { return Deploy{ replace_enabled: true } }

pub struct SelectSearchOptions implements IClone {
pub:
	case_sensitive bool
	whole_word     bool
}

// The searchable interface is external. Its snapshot supplies only facts read
// synchronously by buffer_search.rs; operations go through Host or Effect.
pub struct SearchableItem implements Owned, IClone {
pub:
	handle                NativeHandle
	focus_handle          u64
	options               SupportedOptions
	buffer_kind           BufferKind
	editor_id             ?u64
	split_editor          []NativeHandle
	split_editor_visible  bool
	is_split              bool
	has_any_buffer_folded bool
}

pub struct InputEditor implements Owned, IClone {
pub:
	handle NativeHandle
pub mut:
	text                    string
	placeholder             ?string
	language                []NativeHandle
	min_lines               int = 1
	max_lines               int = 4
	offset_content          bool
	use_autoclose           bool = true
	use_selection_highlight bool = true
}

// AnyVec's payload is owned and opaque to this module. Native adapters retain
// the source match identity and token, and interpret its representation.
pub struct SearchMatch implements IClone {
pub:
	id      u64
	payload []u8
}

pub struct MatchSet implements Owned, IClone {
pub:
	item    WeakHandle
	matches []SearchMatch
	token   u64
}

pub struct SearchQuery implements Owned, IClone {
pub:
	text        string
	options     SearchOptions
	replacement ?string
	compiled    NativeHandle
}

pub struct QuerySpec implements IClone {
pub:
	text               string
	regex              bool
	whole_word         bool
	case_sensitive     bool
	one_match_per_line bool
	include_ignored    bool
	include_paths      []string
	exclude_paths      []string
	match_full_paths   bool
}

pub struct PendingExternalQuery implements IClone {
pub:
	text    string
	options SearchOptions
}

struct PendingSearch implements Owned, IClone {
	id             u64
	item           WeakHandle
	query_text     string
	add_to_history bool
	done           SearchSender
mut:
	activate_after         bool
	activate_only_deployed bool
	pasteboard_after       bool
}

pub enum RequestKind {
	find_matches
	load_regex_language
}

pub struct Request implements Owned, IClone {
pub:
	id         u64
	kind       RequestKind
	bar        WeakHandle
	item       []WeakHandle
	start_item []NativeHandle
	query      []arc.Arc[SearchQuery]
	languages  []NativeHandle
}

pub enum EffectKind {
	create_query_editor
	create_replacement_editor
	subscribe_query
	subscribe_replacement
	subscribe_search_events
	subscribe_item_focus
	subscribe_split_editor
	cancel_search
	set_language_registry
	set_query_language
	set_query_placeholder
	set_replacement_placeholder
	edit_query
	edit_replacement
	query_autoscroll_fit
	select_query
	visibility
	filtered_ranges
	select_search_options
	clear_matches
	update_matches
	activate_match
	select_matches
	replace
	replace_all
	invalidate_character_coordinates
	focus
	write_find_pasteboard
	read_find_pasteboard_deferred
	no_more_matches
	fold_all
	unfold_all
	toggle_soft_wrap
	toggle_outline
	copy_path
	copy_relative_path
	notify
	propagate
	stop_propagation
}

pub struct Effect implements IClone {
pub:
	kind           EffectKind
	item_id        u64
	request_id     u64
	text           string
	metadata       string
	enabled        bool
	index          ?int
	matches        []SearchMatch
	token          u64
	query          []SearchQuery
	range          ?FilteredSearchRange
	select_options ?SelectSearchOptions
pub mut:
	owner      []NativeHandle
	dispatched bool
}

pub struct MatchNavigation implements IClone {
pub:
	item_id   u64
	direction Direction
	matches   []SearchMatch
	token     u64
	index     int
	count     int = 1
}

pub struct IndexReply {
pub:
	index ?int
}

pub enum HistoryAction {
	add
	current
	next
	previous
}

pub struct HistoryCursor implements IClone {
pub mut:
	index ?int
	draft ?string
}

pub struct HistoryRequest implements IClone {
pub:
	action                       HistoryAction
	entries                      []string
	cursor                       HistoryCursor
	query                        string
	max_size                     int  = max_buffer_search_history_size
	replace_previous_if_contains bool = true
}

pub struct HistoryReply implements IClone {
pub:
	entries []string
	cursor  HistoryCursor
	query   ?string
}

pub struct Host implements Owned {
pub:
	apply_effect              fn (&Effect) !                     = missing_apply_effect
	compile_query             fn (&QuerySpec) !NativeHandle      = missing_compile_query
	query_suggestion          fn (u64, SeedQuerySetting) !string = missing_query_suggestion
	active_match_index        fn (&MatchNavigation) !IndexReply  = missing_active_match_index
	match_index_for_direction fn (&MatchNavigation) !int         = missing_match_index_for_direction
	history                   fn (&HistoryRequest) !HistoryReply = missing_history
	should_navigate_history   fn (u64, Direction) !bool          = missing_should_navigate_history
	input_width               fn (f32) !f32                      = missing_input_width
}

// The bar owns all state and native leases. Reads borrow &BufferSearchBar;
// mutations borrow mut. Arc clones retain shared queries; snapshots clone data.
pub struct BufferSearchBar implements Owned {
	identity NativeHandle
	host     Host
pub mut:
	query_editor                         InputEditor
	query_editor_has_focus               bool
	replacement_editor                   InputEditor
	replacement_editor_has_focus         bool
	active_searchable_item               []SearchableItem
	active_match_index                   ?int
	active_searchable_item_subscriptions []NativeHandle
	pending_external_query               []PendingExternalQuery
	active_search                        []arc.Arc[SearchQuery]
	searchable_items_with_matches        map[u64]MatchSet
	search_options                       SearchOptions
	default_options                      SearchOptions
	configured_options                   SearchOptions
	query_error                          ?string
	dismissed                            bool = true
	search_history                       []string
	search_history_cursor                HistoryCursor
	replace_enabled                      bool
	selection_search_enabled             ?FilteredSearchRange
	regex_language                       []NativeHandle
	splittable_editor                    []WeakHandle
	splittable_editor_subscription       []NativeHandle
	settings                             SearchSettings
	focused_handle                       u64
	events                               []Event
	locations                            []ToolbarItemLocation
	effects                              []Effect
	requests                             []Request
	errors                               []string
mut:
	pending_search   []PendingSearch
	next_request     u64 = 1
	language_request ?u64
}
