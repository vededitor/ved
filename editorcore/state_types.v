// SPDX-License-Identifier: GPL-3.0-or-later
// Types supporting editor.rs:1820-5247. Host values represent unavailable crates;
// editor-local decisions and continuations are implemented in state_*.v.
module editorcore

pub struct StateSize implements IClone {
pub mut:
	width  f64
	height f64
}

pub struct StateRect implements IClone {
pub mut:
	x      f64
	y      f64
	width  f64
	height f64
}

pub enum StateCapability {
	read_write
	read_only
}

pub enum StateAutoindentKind {
	none
	each_line
	block
}

pub struct StateAutoindent implements IClone {
pub mut:
	kind                    StateAutoindentKind
	original_indent_columns []?int
}

pub struct StateSearchStatus implements IClone {
pub mut:
	stale           bool
	pending         bool
	query_confirmed bool
}

pub struct StateSettledScroll implements IClone {
pub mut:
	range  StateSize
	width  f64
	bounds StateSize
}

pub struct StateSearchHold implements IClone {
pub mut:
	status             StateSearchStatus
	line_number_digits int
	settled            ?StateSettledScroll
}

pub struct StateSerialization implements IClone {
pub mut:
	restore_unsaved_buffers bool
	workspace_id            ?u64
	scroll_row              int
	scroll_offset           StateSize
}

pub struct StateKeyContext implements IClone {
pub mut:
	tags   []string
	values map[string]string
}

pub fn (mut context StateKeyContext) add(tag string) {
	if tag !in context.tags { context.tags << tag }
}

pub struct StateOutlineItem implements IClone {
pub mut:
	depth                 int
	range                 AnchorRange
	selection_range       AnchorRange
	source_range_for_text AnchorRange
	text                  string
	highlight_ranges      []OffsetRange
	name_ranges           []OffsetRange
	body_range            ?AnchorRange
	annotation_range      ?AnchorRange
}

pub struct StateDocumentHighlight implements IClone {
pub mut:
	range AnchorRange
	write bool
}

pub struct StateHighlightTask implements IClone {
pub mut:
	id           u64
	snapshot     BufferSnapshot
	query        string
	query_range  AnchorRange
	search_range PointRange
	debounced    bool
}

pub struct StateDocumentTask implements IClone {
pub mut:
	id        u64
	cursor    Anchor
	buffer_id u64
	position  int
	head_word OffsetRange
	tail_word OffsetRange
}

pub struct StateSnippetTabstop implements IClone {
pub mut:
	ranges  []OffsetRange
	choices ?[]string
}

pub struct Snippet implements IClone {
pub mut:
	text     string
	tabstops []StateSnippetTabstop
}

pub struct StateSnippetState implements IClone {
pub mut:
	active_index int
	ranges       [][]AnchorRange
	choices      []?[]string
}

pub struct StateBracketPair implements IClone {
pub mut:
	start   string
	end     string
	enabled bool = true
	close   bool = true
}

pub struct StateAutocloseRegion implements IClone {
pub mut:
	selection_id u64
	range        AnchorRange
	pair         StateBracketPair
}

pub enum StateMenuKind {
	completions
	code_actions
	other
}

pub struct StateContextMenu implements IClone {
pub mut:
	id                    u64
	kind                  StateMenuKind
	visible               bool
	origin                ?Anchor
	choices               []string
	buffer_id             u64
	buffer_range          AnchorRange
	primary_scroll_handle u64
	sort_order            string
	has_aside             bool
}

pub struct StateMouseMenu implements IClone {
pub mut:
	context_focus_handle u64
	id                   u64
	focus_handle         u64
	x                    f64
	y                    f64
	items                []StateMenuItem
}

pub enum StateMenuAction {
	separator
	clear_run_status
	run_to_cursor
	invert_breakpoint
	toggle_breakpoint
	edit_log
	edit_condition
	edit_hit_condition
	toggle_git_blame
	toggle_bookmark
	edit_bookmark
}

pub struct StateMenuItem implements IClone {
pub mut:
	label      string
	action     StateMenuAction
	anchor     Anchor
	row        int
	breakpoint ?StateBreakpoint
}

pub struct StateBreakpoint implements IClone {
pub mut:
	anchor        Anchor
	buffer_id     u64
	enabled       bool = true
	log_message   ?string
	condition     ?string
	hit_condition ?string
	verified      ?bool
}

pub struct StateBookmark implements IClone {
pub mut:
	anchor    Anchor
	buffer_id u64
}

pub struct StateRunnable implements IClone {
pub mut:
	position        Point
	column          int
	status          string
	extra_variables map[string]string
}

pub struct StateGutterElement implements IClone {
pub mut:
	kind             string
	icon             string
	color            string
	size             string = 'xsmall'
	button_size      string = 'none'
	transparent      bool   = true
	warning          bool
	tooltip_title    string
	tooltip_meta     string
	tooltip_action   string
	tooltip_enabled  bool = true
	row              int
	anchor           ?Anchor
	breakpoint       ?StateBreakpoint
	primary_intent   string
	secondary_intent string
	focus_handle     u64
}

pub struct StateRenderedMenu implements IClone {
pub mut:
	menu      StateContextMenu
	style     EditorStyle
	max_lines int
	max_size  StateSize
	aside     bool
}

pub struct StateSnippetEdit implements IClone {
pub mut:
	range   PointRange
	snippet Snippet
}

pub struct StateTransactionEntry implements IClone {
pub mut:
	buffer_id      u64
	file_path      ?string
	edited_ranges  []PointRange
	edited_offsets []OffsetRange
	buffer         BufferSnapshot
}

pub struct StateProjectTransaction implements IClone {
pub mut:
	entries []StateTransactionEntry
}

pub struct StateWorkspaceEditor implements IClone {
pub mut:
	editor_id u64
	pane_id   u64
	buffer_id u64
	singleton bool
}

pub struct StateTransactionView implements IClone {
pub mut:
	title         string
	entries       []StateTransactionEntry
	context_lines int
	highlights    []AnchorRange
}

pub struct StateProjectEvent implements IClone {
pub mut:
	kind             string
	buffer_id        u64
	server_id        ?u64
	repository_id    ?u64
	shared           bool
	snippet_edits    []StateSnippetEdit
	transaction      StateProjectTransaction
	new_project_path string
	new_abs_path     string
}

pub struct StateTaskContext implements IClone {
pub mut:
	buffer_id u64
	location  AnchorRange
	variables map[string]string
}

pub struct StateSettings implements IClone {
pub mut:
	diagnostics_max_severity   string = 'hint'
	inline_diagnostics_enabled bool
	cursor_blink               bool = true
	cursor_shape               CursorShape
	selection_highlight        bool = true
	selection_menu             bool
	restore_unsaved_buffers    bool = true
	inline_blame_enabled       bool
	inline_code_lens           bool
	show_value_hints           bool
	breadcrumbs                bool = true
	jupyter_enabled            bool
	minimap_enabled            bool
	current_line_highlight     string = 'all'
	multi_cursor_modifier      string = 'alt'
	snippet_sort_order         string
	show_breakpoints           bool = true
	show_bookmarks             bool = true
	vim_mode                   bool
	lsp_debounce_ms            int
	use_autoclose              bool = true
	brackets                   []StateBracketPair
	transaction_context_lines  int = 1
}

// Only facts owned by other crates live in this adapter. Operations are sent as
// EditorRequests; the matching completion methods below re-enter editor logic.
pub struct StateHost implements IClone {
pub mut:
	vertical_split_direction    string = 'right'
	horizontal_split_direction  string = 'down'
	unicode_searches            map[u64]StateUnicodeSearch
	settings                    StateSettings
	next_editor_id              u64 = 1
	next_focus_handle           u64 = 1
	next_menu_id                u64 = 1
	next_selection_id           u64 = 1
	window_text_style           EditorStyle
	file_paths                  map[u64]string
	project_paths               map[u64]string
	project_absolute_paths      map[string]string
	language_names              map[u64]string
	project_buffers             map[u64]bool
	buffer_repositories         map[u64]u64
	relevant_servers            map[u64][]u64
	workspace_editors           []StateWorkspaceEditor
	active_editor_id            ?u64
	workspace_serialization_id  ?u64
	debug_sessions              []u64
	breakpoint_verification     map[string]bool
	runnables                   []StateRunnable
	folded_buffer_ranges        []OffsetRange
	folded_display_rows         []int
	expanded_diff_hunks         bool
	buffer_read_only            bool
	buffer_rewrapping           bool
	widest_line_number          int
	scroll_range                OffsetRange
	scroll_width                f64
	visible_line_count          ?f64
	native_scroll_anchor        Anchor
	native_scroll_offset        StateSize
	local_player_color          string
	readonly_player             PlayerColor
	readonly_player_color       string
	secondary_keystroke_display string = 'Ctrl'
	focused_handle              ?u64
	contains_focused_handles    []u64
	secondary_modifier          bool
	alt_modifier                bool
	shift_modifier              bool
	platform_modifier           bool
	modifier_count              int
	text_hitbox_hovered         bool
	mouse_position              StateSize
	mouse_previous_valid        Point
	mouse_unclipped_column      int
	inlay_glyph                 bool
	run_to_cursor_available     bool
	should_auto_hide_scrollbars bool
	custom_context_menu_id      ?u64
	addon_context_tags          []string
	addon_context_values        map[string]string
	uses_lsp_document_symbols   bool
	lsp_symbols_at_cursor       ?[]StateOutlineItem
	errors                      []string
	transaction_views           []StateTransactionView
}

pub struct StateState implements IClone {
pub mut:
	components                                StateExternalComponents
	last_bounds                               ?StateRect
	last_right_margin                         f64
	last_horizontal_scrollbar_visible         bool
	number_deleted_lines                      bool
	searchable                                bool = true
	leader_id                                 ?u64
	completion_provider_id                    ?u64
	semantics_provider_id                     ?u64
	collaboration_hub_id                      ?u64
	bookmark_store_id                         ?u64
	breakpoint_store_id                       ?u64
	bookmarks_tab_state                       ?u64
	code_action_providers                     []u64
	subscriptions                             []string
	diagnostics_max_severity                  string
	show_inline_diagnostics                   bool
	soft_wrap_mode_override                   ?string
	show_local_selections                     bool = true
	show_horizontal_scrollbar                 bool
	show_vertical_scrollbar                   bool
	offset_content                            bool
	breadcrumbs_visibility                    BreadcrumbsVisibility
	show_gutter                               bool
	show_line_numbers                         ?bool
	show_indent_guides                        ?bool
	disable_expand_excerpt_buttons            bool
	delegate_expand_excerpts                  bool
	delegate_open_excerpts                    bool
	show_git_diff_gutter                      ?bool
	show_code_actions                         ?bool
	show_runnables                            ?bool
	show_bookmarks                            ?bool
	show_breakpoints                          ?bool
	show_diff_review_button                   bool
	show_wrap_guides                          ?bool
	allow_git_diff_scrollbar_markers          bool
	in_project_search                         bool
	search_results_hold                       ?StateSearchHold
	custom_context_menu_id                    ?u64
	placeholder_text                          ?string
	placeholder_display                       ?DisplaySnapshot
	cursor_shape                              CursorShape
	cursor_offset_on_selection                bool
	cursor_visible                            bool
	cursor_blink_enabled                      bool
	current_line_highlight                    ?string
	collapse_matches                          bool
	clip_at_line_ends                         bool
	buffer_serialization                      ?StateSerialization
	use_modal_editing                         bool
	use_autoclose                             bool = true
	use_auto_surround                         bool = true
	use_selection_highlight                   bool = true
	autoindent_mode                           StateAutoindent
	input_enabled                             bool = true
	expects_character_input                   bool = true
	selection_mark_mode                       bool
	selection_drag_active                     bool
	pending_selection                         ?Selection
	line_mode                                 bool
	pending_inline_input                      bool
	inline_blame_popover                      bool
	hover_visible                             bool
	signature_help_visible                    bool
	signature_count                           int
	debugger_hover_keyboard                   bool
	active_edit_prediction                    bool
	stale_edit_prediction_in_menu             bool
	edit_prediction_preview_active            bool
	edit_prediction_preview_released_too_fast bool
	edit_prediction_requires_modifier         bool
	show_edit_prediction_in_menu              bool
	menu_edit_predictions_policy              string = 'by_provider'
	edit_prediction_settings                  string = 'disabled'
	in_leading_whitespace                     bool
	navigation_preview                        bool
	active_diagnostic_group                   bool
	context_menu                              ?StateContextMenu
	context_menu_options                      map[string]string
	mouse_context_menu                        ?StateMouseMenu
	completion_tasks                          []u64
	next_completion_id                        u64
	snippet_stack                             []StateSnippetState
	autoclose_regions                         []StateAutocloseRegion
	document_highlights_task                  ?StateDocumentTask
	quick_selection_highlight_task            ?StateHighlightTask
	debounced_selection_highlight_task        ?StateHighlightTask
	debounced_selection_highlight_complete    bool
	last_selection_from_search                bool
	sticky_headers                            ?[]StateOutlineItem
	sticky_headers_snapshot                   ?BufferSnapshot
	sticky_headers_task                       u64
	outline_symbols_at_cursor                 ?[]StateOutlineItem
	outline_symbols_task                      u64
	show_cursor_names                         bool
	cursor_name_timers                        []u64
	show_git_blame_gutter                     bool
	show_git_blame_inline                     bool
	git_blame_inline_enabled                  bool
	blame_present                             bool
	blame_static                              bool
	blame_max_author_length                   int
	show_selection_menu                       ?bool
	gutter_hover_button                       bool
	diff_review_drag_active                   bool
	diff_review_overlays                      []u64
	load_diff_task                            ?u64
	new_file_tasks                            map[u64]string
	initialization_ready                      bool
}

pub struct StateUnicodeSearch implements IClone {
pub mut:
	task    StateHighlightTask
	windows []OffsetRange
}

// Unported component handles are typed values, not missing editor methods.
// Their Rust constructor states (None, empty, or ready) remain explicit here.
pub struct StateExternalHandle {
pub mut:
	id u64
}

pub struct StateExternalTask {
pub mut:
	id        ?u64
	completed bool = true
}

pub struct StateExternalComponents implements IClone {
pub mut:
	columnar_selection_state                 ?u64
	deferred_selection_effects_state         ?DeferredSelectionEffectsState
	ime_transaction                          ?u64
	inline_diagnostics_update                StateExternalTask
	inline_diagnostics                       []StateExternalHandle
	hard_wrap                                ?int
	use_relative_line_numbers                ?bool
	nav_history                              ?u64
	inline_blame_popover_show_task           ?StateExternalTask
	auto_signature_help                      ?bool
	find_all_references_task_sources         []u64
	code_actions_for_selection               ?u64
	runnables_for_selection_toggle           StateExternalTask
	linked_editing_range_task                ?StateExternalTask
	auto_replace_emoji_shortcode             bool
	remote_id                                ?u64
	pending_mouse_down                       ?u64
	prev_pressure_stage                      ?int
	edit_prediction_provider                 ?u64
	pixel_position_of_newest_cursor          ?PixelPoint
	last_position_map                        ?StatePositionMap
	expect_bounds_change                     ?Bounds
	gutter_dimensions                        GutterDimensions
	hovered_cursors                          map[string]u64
	edit_predictions_hidden_for_vim_mode     bool
	show_edit_predictions_override           ?bool
	show_completions_on_input_override       ?bool
	show_git_blame_inline_delay_task         ?StateExternalTask
	blame_subscription                       ?u64
	pending_blame_hover_observation          ?u64
	bookmarks_tab_subscription               ?u64
	gutter_diff_review_indicator             ?u64
	stored_review_comments                   []StateExternalHandle
	next_review_comment_id                   u64
	hovered_diff_hunk_row                    ?int
	next_color_inlay_id                      u64
	linked_edit_ranges                       map[u64][]AnchorRange
	previous_search_ranges                   ?[]AnchorRange
	next_scroll_position                     NextScrollCursorCenterTopBottom
	scroll_cursor_center_top_bottom_task     StateExternalTask
	toggle_fold_multiple_buffers             StateExternalTask
	serialize_selections                     StateExternalTask
	serialize_folds                          StateExternalTask
	diff_hunk_renderer                       ?u64
	diff_hunk_action_target                  ?u64
	folding_newlines                         StateExternalTask
	select_next_options                      ?u64
	on_local_selections_changed              ?u64
	suppress_selection_callback              bool
	bracket_fetched_tree_sitter_chunks       map[u64][]StateExternalHandle
	refresh_matching_bracket_highlights_task StateExternalTask
	colorize_brackets_task                   StateExternalTask
}
