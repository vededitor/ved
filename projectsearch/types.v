// SPDX-License-Identifier: GPL-3.0-or-later
// Modified from Zed project_search.rs; exact provenance is recorded in docs/.
module projectsearch

pub const search_on_type_debounce = i64(250)
pub const foreground_batch_size = 64
pub const result_chunk_size = 1024
pub const max_tab_title_len = 24
pub const replace_placeholder = 'Replace in project…'
pub const include_placeholder = 'Include: e.g. src/**/*.rs'
pub const exclude_placeholder = 'Exclude: e.g. vendor/*, *.lock'

@[flag]
pub enum SearchOptions {
	whole_word
	case_sensitive
	include_ignored
	regex
}

pub enum SearchMode {
	manual
	on_type
	refresh
}

pub enum SearchPhase {
	idle
	typing
	confirmed
}

pub enum SearchActivity {
	searching
	waiting_for_scan
}

pub enum SearchStateKind {
	idle
	running
	completed
}

pub enum CompletionKind {
	no_results
	results
}

pub enum InputPanel {
	query
	replacement
	exclude
	include
}

pub enum SearchInputKind {
	query
	include
	exclude
}

pub enum Direction {
	next
	prev
}

pub enum PathStyle {
	posix
	windows
}

pub enum ScrollKind {
	none
	fit
	center
	top
}

pub enum EditorEventKind {
	edited
	selections_changed
	changed
	deactivated
	other
}

pub enum ViewEventKind {
	update_tab
	activate
	editor_event
	dismiss
}

pub enum ItemEventKind {
	update_breadcrumbs
	update_tab
	close_item
	editor_event
}

pub enum ToolbarItemLocation {
	hidden
	primary_left
}

pub enum NativeRequestKind {
	search_stream
	attach_search_stream
	prepare_excerpt_chunk
	anchored_excerpts
	load_regex_language
	prompt
	save
	reload
	open_text_finder
	next_frame
}

pub enum NativeOperationKind {
	replace_one
	replace_all
	navigate
	save
	reload
}

pub enum TaskStatus {
	pending
	ready
	failed
	cancelled
}

pub enum SubscriptionKind {
	excerpts
	workspace
	model
	query_editor
	results_editor
	results_observe
	results_focus
	results_search
	include_editor
	exclude_editor
	view_focus
	toolbar
}

// These value handles preserve shared entity identity. State lives in the one
// owned SearchContext; copying a handle never forks its live state.
pub struct ProjectSearch implements IClone {
pub:
	id u64
}

pub struct ProjectSearchView implements IClone {
pub:
	id u64
}

pub struct ProjectSearchBar implements IClone {
pub:
	id u64
}

pub struct SearchCompletion implements IClone {
pub:
	kind          CompletionKind
	limit_reached bool
}

pub struct SearchState implements IClone {
pub mut:
	kind                SearchStateKind
	activity            SearchActivity
	previous_completion ?SearchCompletion
	completed           ?SearchCompletion
}

pub struct SearchSignature implements IClone {
pub:
	query                string
	included_files       string
	excluded_files       string
	options              SearchOptions
	filters_enabled      bool
	included_opened_only bool
	opened_buffers       ?[]u64
}

pub struct PathMatcher implements IClone {
pub:
	sources    []string
	path_style PathStyle
	native_id  u64
}

pub struct SearchQuery implements IClone {
pub mut:
	text             string
	options          SearchOptions
	included         PathMatcher
	excluded         PathMatcher
	match_full_paths bool
	open_buffers     ?[]u64
	replacement      ?string
	native_id        u64
}

pub struct ProjectSearchSettings implements IClone {
pub:
	search_options  SearchOptions
	filters_enabled bool
}

pub struct EditorSettings implements IClone {
pub mut:
	search_on_type       bool
	use_smartcase_search bool
	search_wrap          bool = true
	center_on_match      bool
	search_options       SearchOptions
	context_lines        int = 2
}

// order is the native PathKey total-order encoding, not a display pathname.
// The adapter must preserve Rust PathKey ordering for non-ASCII/native paths.
pub struct PathKey implements IClone {
pub:
	order   string
	display string
}

pub struct BufferRange implements IClone {
pub:
	start           int
	end             int
	native_start_id u64
	native_end_id   u64
}

pub struct Anchor implements IClone {
pub:
	buffer_id  u64
	excerpt_id u64
	offset     int
	path       PathKey
	native_id  u64
}

pub struct AnchorRange implements IClone {
pub:
	start Anchor
	end   Anchor
}

pub struct BufferState implements IClone {
pub mut:
	id                 u64
	remote_id          u64
	path               PathKey
	text               string
	revision           u64
	native_snapshot_id u64
	project_path       ?ProjectPath
	has_file           bool
	deleted            bool
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct ProjectItemRef implements IClone {
pub:
	id           u64
	native_type  string
	project_path ?ProjectPath
}

pub struct ExcerptRange implements IClone {
pub:
	context BufferRange
	primary BufferRange
}

pub struct ExcerptPath implements IClone {
pub:
	path           PathKey
	buffer_id      u64
	excerpt_ranges []ExcerptRange
	match_ranges   []AnchorRange
}

pub struct MultiBufferState implements IClone {
pub mut:
	id         u64
	capability string
	paths      []ExcerptPath
}

pub struct SearchResultsStatus implements IClone {
pub:
	pending         bool
	results_stale   bool
	query_confirmed bool
}

pub struct Highlight implements IClone {
pub:
	range  AnchorRange
	active bool
}

pub struct EditorState implements IClone {
pub mut:
	id                      u64
	text                    string
	placeholder             string
	single_line             bool
	min_lines               int = 1
	max_lines               int = 4
	offset_content          bool
	use_autoclose           bool = true
	use_selection_highlight bool = true
	searchable              bool = true
	in_project_search       bool
	multibuffer_id          u64
	project_id              u64
	singleton_buffer_id     ?u64
	selection               ?AnchorRange
	selection_head          ?Anchor
	text_selection          BufferRange
	text_selection_reversed bool
	scroll                  ScrollKind
	nav_history_recorded    bool
	active_path             ?ProjectPath
	dirty                   bool
	conflict                bool
	can_autosave            bool
	autosave_on_close       bool
	skip_save_on_close      bool
	folded                  bool
	highlights              []Highlight
	status                  SearchResultsStatus
	language                ?string
	nav_history             ?u64
	history_can_previous    bool = true
	history_can_next        bool = true
}

pub struct SearchHistoryCursor implements IClone {
pub mut:
	index ?int
	draft ?string
}

pub struct ProjectState implements IClone {
pub mut:
	id                       u64
	capability               string
	path_style               PathStyle
	visible_worktrees        int = 1
	query_history            []string
	include_history          []string
	exclude_history          []string
	shared_remote_buffer_ids []u64
}

pub struct WorkspaceItem implements IClone {
pub:
	id        u64
	pane_id   u64
	view_id   ?u64
	editor_id ?u64
	singleton bool
	model_ids []u64
}

pub struct WorkspaceState implements IClone {
pub mut:
	id                    u64
	project_id            u64
	items                 []WorkspaceItem
	active_item           ?u64
	active_pane_id        u64 = 1
	bar_id                ?u64
	modal_active          bool
	can_hide_modal        bool = true
	buffer_search_focused bool
	buffer_search_query   string
	query_suggestion      string
	registered_actions    []WorkspaceAction
}

pub struct ModelState implements IClone {
pub mut:
	id                       u64
	project_id               u64
	workspace_id             u64
	excerpts                 MultiBufferState
	pending_search           ?u64
	match_ranges             []AnchorRange
	active_query             ?SearchQuery
	last_search_query_text   ?string
	search_id                u64
	search_state             SearchState
	phase                    SearchPhase
	reuses_excerpts          bool
	results_refreshed        bool = true
	query_cursor             SearchHistoryCursor
	include_cursor           SearchHistoryCursor
	exclude_cursor           SearchHistoryCursor
	turning_into_text_finder bool
	subscriptions            []u64
}

pub struct ViewState implements IClone {
pub mut:
	id                    u64
	workspace_id          u64
	model_id              u64
	query_editor          u64
	replacement_editor    u64
	results_editor        u64
	include_editor        u64
	exclude_editor        u64
	search_options        SearchOptions
	panels_with_errors    map[InputPanel]string
	active_match_index    ?int
	search_id             u64
	filters_enabled       bool
	replace_enabled       bool
	pending_replace_all   bool
	pending_replace_next  bool
	included_opened_only  bool
	regex_language        ?string
	debounced_search      ?DebouncedSearch
	last_search_signature ?SearchSignature
	subscriptions         []u64
}

pub struct BarState implements IClone {
pub mut:
	id                    u64
	active_project_search ?u64
	subscription          ?u64
}

pub struct DebouncedSearch implements IClone {
pub:
	id          u64
	due_ms      i64
	clear_empty bool
}

pub struct Subscription implements IClone {
pub:
	id          u64
	kind        SubscriptionKind
	source_id   u64
	weak_target u64
}

pub struct ViewEvent implements IClone {
pub:
	view_id      u64
	kind         ViewEventKind
	editor_event EditorEventKind
}

pub struct ItemEvent implements IClone {
pub:
	kind         ItemEventKind
	editor_event EditorEventKind
}

pub enum ResultKind {
	buffer
	limit_reached
	waiting_for_scan
	searching
}

pub struct SearchResult implements IClone {
pub:
	kind      ResultKind
	buffer_id u64
	ranges    []BufferRange
}

pub struct PreparedBuffer implements IClone {
pub:
	buffer         BufferState
	ranges         []BufferRange
	excerpt_ranges []ExcerptRange
}

pub struct PreviousGroup implements IClone {
pub:
	path  PathKey
	start int
	end   int
}

pub struct ReusedResults implements IClone {
pub mut:
	previous_groups       []PreviousGroup
	group_index           int
	previous_ranges       []AnchorRange
	suffix_start          int
	confirmed_ranges      []AnchorRange
	has_seen_path         bool
	last_seen_order       string
	reported_out_of_order bool
}

pub struct SearchChunk implements IClone {
pub:
	results []SearchResult
	end     bool
}

pub struct StreamTask implements IClone {
pub mut:
	id               u64
	weak_model       u64
	search_id        u64
	retained         []u64
	chunks           []SearchChunk
	limit_reached    bool
	reuse            ?ReusedResults
	current          []SearchResult
	chunk_active     bool
	prepared         []PreparedBuffer
	prepared_index   int
	chunk_changed    bool
	waiting          ?u64
	ordered_requests []u64
	ordered_buffers  []u64
	ordered_index    int
	chunk_ends       bool
	closed           bool
	transferred      bool
	status           TaskStatus
	failure          ?string
}

pub struct SearchOperation implements IClone {
pub mut:
	id              u64
	weak_view       u64
	request_id      u64
	kind            NativeRequestKind
	retained        []u64
	continue_search bool
	status          TaskStatus
	failure         ?string
	result_bool     bool
	notify_bar      u64
}

pub struct NativeRequest implements IClone {
pub mut:
	id                 u64
	kind               NativeRequestKind
	weak_target        u64
	project_id         u64
	model_id           u64
	view_id            u64
	editor_id          u64
	stream_id          u64
	native_receiver_id u64
	search_id          u64
	query              ?SearchQuery
	results            []SearchResult
	buffers            []BufferState
	context_lines      int
	message            string
	choices            []string
	format             bool
	force_format       bool
	autosave           bool
	retained           []u64
}

pub struct NativeReply implements IClone {
pub:
	failure   ?string
	cancelled bool
	prepared  []PreparedBuffer
	anchors   []AnchorRange
	language  ?string
	choice    ?int
	boolean   bool
	editor    ?EditorReply
}

pub struct ExcerptApply implements IClone {
pub:
	multibuffer_id u64
	prepared       PreparedBuffer
}

pub struct PathCompileRequest implements IClone {
pub:
	sources    []string
	path_style PathStyle
}

pub struct EditorOperation implements IClone {
pub:
	kind            NativeOperationKind
	editor_id       u64
	project_id      u64
	query           ?SearchQuery
	ranges          []AnchorRange
	navigation_data NavigationData
}

pub struct NavigationData implements IClone {
pub:
	native_id u64
	type_name string
	payload   string
}

pub struct EditorReply implements IClone {
pub:
	dirty          bool
	conflict       bool
	buffers        []BufferState
	selection      ?AnchorRange
	selection_head ?Anchor
	navigated      bool
}

pub struct MatchNavigation implements IClone {
pub:
	editor_id     u64
	ranges        []AnchorRange
	current_index ?int
	direction     Direction
	count         int = 1
	head          ?Anchor
}

pub struct MatchIndexReply implements IClone {
pub:
	index ?int
}

pub struct AnchorCompare implements IClone {
pub:
	multibuffer_id u64
	left           Anchor
	right          Anchor
}

pub enum HistoryAction {
	add
	next
	previous
	current
}

pub struct HistoryRequest implements IClone {
pub:
	project_id u64
	kind       SearchInputKind
	action     HistoryAction
	entries    []string
	cursor     SearchHistoryCursor
	text       string
}

pub struct HistoryReply implements IClone {
pub:
	entries []string
	cursor  SearchHistoryCursor
	text    ?string
}

pub struct DeferredBarAction implements IClone {
pub:
	id          u64
	weak_bar    u64
	opened_only bool
	option      SearchOptions
}

// Native synchronous Rust calls use typed functions and return real values.
// The defaults fail explicitly; asynchronous boundaries are request queues.
pub struct NativeHost implements Owned {
pub mut:
	compile_query    fn (query &SearchQuery) !u64                   = missing_compile_query
	compile_paths    fn (request &PathCompileRequest) !PathMatcher  = missing_compile_paths
	apply_excerpts   fn (request &ExcerptApply) ![]AnchorRange      = missing_apply_excerpts
	editor_operation fn (request &EditorOperation) !EditorReply     = missing_editor_operation
	match_index      fn (request &MatchNavigation) !MatchIndexReply = missing_match_index
	history          fn (request &HistoryRequest) !HistoryReply     = missing_history
	input_width      fn (viewport_width f32) !f32                   = missing_input_width
	compare_anchors  fn (request &AnchorCompare) !int               = missing_compare_anchors
}

pub enum Action {
	deploy
	focus_search
	toggle_focus
	toggle_filters
	toggle_case_sensitive
	toggle_whole_word
	toggle_regex
	toggle_include_ignored
	toggle_replace
	select_previous_match
	select_next_match
	search_in_new
	toggle_all_search_results
	cancel
	deploy_search
	new_search
	new_search_in_directory
	confirm
	tab
	backtab
	replace_next
	replace_all
	toggle_opened_only
	next_history_query
	previous_history_query
	open_text_finder
}

pub struct DeploySearch implements IClone {
pub:
	replace_enabled bool
	regex           ?bool
	case_sensitive  ?bool
	whole_word      ?bool
	include_ignored ?bool
	query           ?string
	included_files  ?string
	excluded_files  ?string
}

pub struct WorkspaceAction implements IClone {
pub:
	action          Action
	requires_search bool
	bar_callback    bool
}

pub struct QuerySeed implements IClone {
pub:
	query_syntax bool
	text         string
}

pub struct Callback implements IClone {
pub:
	weak_target u64
	bar         bool
	action      Action
	focus_id    u64
}

pub struct Element implements IClone {
pub mut:
	id          string
	kind        string
	label       string
	icon        string
	color       string
	tooltip     string
	key_context []string
	styles      []string
	width       f32
	editor_id   u64
	focus_id    u64
	toggled     bool
	disabled    bool
	spinning    bool
	callback    ?Callback
	actions     []Callback
	children    []Element
}

pub struct NativeEffect implements IClone {
pub:
	kind      string
	entity_id u64
	other_id  u64
	message   string
	ranges    []AnchorRange
	paths     []PathKey
	flag      bool
}

pub struct SearchContext implements Owned {
pub mut:
	next_id             u64 = 1
	now_ms              i64
	initialized         bool
	settings            EditorSettings
	host                NativeHost
	projects            map[u64]ProjectState
	workspaces          map[u64]WorkspaceState
	buffers             map[u64]BufferState
	models              map[u64]ModelState
	views               map[u64]ViewState
	bars                map[u64]BarState
	editors             map[u64]EditorState
	excerpt_buffers     map[u64][]u64
	strong_refs         map[u64]int
	subscriptions       map[u64]Subscription
	active_settings     map[u64]ProjectSearchSettings
	streams             map[u64]StreamTask
	operations          map[u64]SearchOperation
	bar_actions         []DeferredBarAction
	requests            []NativeRequest
	replies             map[u64]NativeReply
	request_live        map[u64]bool
	request_retained    map[u64][]u64
	effects             []NativeEffect
	events              []ViewEvent
	notifications       []u64
	model_notifications []u64
	view_notifications  []u64
	logs                []string
	cancelled_requests  []u64
	focused_id          u64
	propagated          bool
	stopped             bool
	window_refreshes    int
	viewport_width      f32 = 1000
}
