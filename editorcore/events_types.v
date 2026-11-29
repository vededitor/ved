// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// External services have explicit typed requests. Completion methods below
// resume editor-owned logic and reject responses belonging to cancelled work.
pub enum EventExternalOperation {
	activate_workspace_item
	insert_blocks
	resize_blocks
	replace_blocks
	remove_blocks
	inlay_visibility_changed
	reveal_path
	write_clipboard
	propagate
	uuid_v4
	uuid_v7
	open_locations
	refresh_edit_prediction
	refresh_active_diagnostics
	refresh_code_actions
	refresh_single_line_folds
	highlight_matching_brackets
	refresh_outline
	refresh_sticky_headers
	update_visible_prediction
	cleanup_review_comments
	register_language_servers
	refresh_inlay_hints
	telemetry_edit
	refresh_jsx
	refresh_document_highlights
	update_uncommitted_diff
	refresh_runnables
	colorize_brackets
	highlight_selected_text
	invalidate_semantic_buffer
	invalidate_semantic_all
	invalidate_display_semantics
	clear_lsp_folding
	unfold_buffers
	refresh_inline_values
	splice_inlays
	refresh_diagnostics
	update_prediction_settings
	refresh_inline_diagnostics
	toggle_git_blame
	refresh_document_colors
	refresh_document_links
	refresh_document_symbols
	refresh_semantic_tokens
	refresh_folding_ranges
	refresh_code_lens
	pull_diagnostics
	resolve_visible_code_lens
	clear_code_lens
	clear_inline_diagnostics
	clear_document_colors
	detect_language
	language_detection_timer
	scroll_timer
	query_file_folds
	query_editor_folds
	query_editor_selections
	save_file_folds
	read_scroll_position
	apply_folds
	open_project_item
	activate_pane_item
	unpreview_pane_item
	open_workspace_deferred
	report_editor_event
	styled_chunks
	deploy_context_menu
	focus_handle
	finalize_transaction
	set_active_selections
	remove_active_selections
	show_cursor_names
	mouse_moved
	release_language_registration
	hide_hover
	hide_context_menu
	discard_prediction
	git_blame_focus
	git_blame_blur
	render_action_listener
	invoke_action_listener
	remove_action_listener
	font_metrics
	blink_enable
	blink_disable
	highlight_text
	clear_text_highlights
	apply_buffer_edits
	set_buffer_language
}

pub struct EventHostRequest implements IClone {
pub mut:
	id              u64
	editor_id       u64
	operation       EventExternalOperation
	buffer_id       u64
	workspace_id    u64
	project_id      u64
	task_id         u64
	generation      u64
	delay_ms        i64
	flag            bool
	text            string
	ids             []u64
	blocks          []EventBlock
	inlays          []EventInlay
	folds           []RestoredFold
	selections      []Selection
	changes         []EventChange
	highlight_style HighlightStyle
	ranges          []AnchorRange
	offset_ranges   []OffsetRange
	properties      map[string]string
}

pub struct EventBlock implements IClone {
pub mut:
	style       string
	placement   string
	priority    int
	id          u64
	position    Anchor
	height      int
	renderer    string
	display_row int
	header      bool
}

pub enum EventMinimapVisibility {
	disabled
	hidden
	visible
}

pub struct EventMinimapSettings implements IClone {
pub mut:
	visibility             EventMinimapVisibility = .hidden
	current_line_highlight ?string
}

pub struct EventMinimap implements IClone {
pub mut:
	id                     u64
	parent_id              u64
	buffer                 BufferSnapshot
	display                DisplaySnapshot
	scroll                 ScrollState
	text_style             TextStyle
	current_line_highlight string
}

pub struct EventHighlightOptions {
pub mut:
	include_gutter bool
	autoscroll     bool
}

pub struct EventColorFetcher implements IClone {
pub mut:
	callback       ?fn (int, &Theme) Color
	color          Color
	theme_key      string
	indexed_colors []Color
}

pub fn (fetcher &EventColorFetcher) get(index int, theme &Theme) Color {
	if callback := fetcher.callback { return callback(index, theme) }
	if fetcher.indexed_colors.len > 0 {
		return fetcher.indexed_colors[index % fetcher.indexed_colors.len]
	}
	if fetcher.theme_key.len > 0 { return theme.colors[fetcher.theme_key] or { fetcher.color } }
	return fetcher.color
}

pub struct EventRowHighlight implements IClone {
pub mut:
	range   AnchorRange
	index   u64
	color   EventColorFetcher
	options EventHighlightOptions
	type_id string
}

pub struct EventRangeHighlights implements IClone {
pub mut:
	color  EventColorFetcher
	ranges []AnchorRange
}

pub struct EventLineHighlight implements IClone {
pub mut:
	include_gutter   bool
	border           ?Color
	background_color ?Color
	type_id          ?string
}

pub struct EventColoredAnchorRange {
pub mut:
	range AnchorRange
	color Color
}

pub struct EventColoredDisplayRange {
pub mut:
	range DisplayRange
	color Color
}

pub struct EventTextHighlights implements IClone {
pub mut:
	shared bool
	style  HighlightStyle
	ranges []AnchorRange
	merge  bool
}

pub struct EventNavigationOverlay implements IClone {
pub mut:
	covered_text_range ?AnchorRange
	position           Anchor
	element            UiElement
}

pub struct EventInlineHint implements IClone {
pub mut:
	position Anchor
	text     string
}

pub struct EventInlay implements IClone {
pub mut:
	id       u64
	position Anchor
	text     string
	kind     string
}

pub struct EventInlineRefresh implements IClone {
pub mut:
	generation u64
	task_id    u64
	buffer_id  u64
	version    u64
	active     bool
}

pub enum EventBufferEventKind {
	edited
	buffer_ranges_updated
	buffers_removed
	buffers_edited
	reparsed
	diff_hunks_toggled
	language_changed
	settings_changed
	dirty_changed
	saved
	file_handle_changed
	capability_changed
	reloaded
	buffer_diff_changed
	diagnostics_updated
	other
}

pub struct EventBufferEvent implements IClone {
pub mut:
	kind                  EventBufferEventKind
	buffer_id             u64
	buffer_ids            []u64
	ranges                []AnchorRange
	path_key              string
	local                 bool
	is_fresh_registration bool
	has_diff              bool
	transaction_id        ?u64
}

pub enum EventDebugEvent {
	invalidate_inline_value
	other
}

pub struct EventAccentData implements IClone {
pub mut:
	colors    []Color
	overrides []string
}

pub struct EventTextStyleRefinement implements IClone {
pub mut:
	font_family    ?string
	font_size      ?f32
	font_weight    ?int
	line_height    ?f32
	italic         ?bool
	color          ?Color
	font_features  ?map[string]int
	font_fallbacks ?[]string
}

pub struct EventSettings implements IClone {
pub mut:
	minimap                          EventMinimapSettings
	inline_values_enabled            bool   = true
	diagnostics_max_severity         string = 'hint'
	vertical_scroll_margin           f32    = 3
	breadcrumbs                      bool   = true
	cursor_shape                     CursorShape
	should_serialize                 bool = true
	restore_unsaved_buffers          bool = true
	inline_diagnostics               bool
	inline_blame                     bool
	code_lens_inline                 bool
	document_links                   bool = true
	semantic_token_rules             []string
	content_based_language_detection bool = true
	language_detection_enabled       bool = true
	redact_private_values            map[u64]bool
	restore_on_startup               string = 'last_workspace'
	preview_from_multibuffer         bool   = true
	keep_old_preview                 bool
	allow_new_preview                bool = true
	vim_mode                         bool
	edit_prediction_provider         string = 'none'
	ui_font_weight                   int    = 400
	ui_font_family                   string
	rem_size                         f32 = 16
	buffer_font_weight               int = 400
	ui_font_features                 map[string]int
	ui_font_fallbacks                []string
	color_mode_changed               bool
	color_inlays_to_remove           []u64
	color_inlays_to_insert           []EventInlay
}

pub struct EventStoredSelection {
pub mut:
	id       u64
	start    int
	end      int
	reversed bool
}

pub enum EventMetadataStage {
	idle
	file_folds
	editor_folds
	selections
	complete
}

pub struct EventMetadataState implements IClone {
pub mut:
	item_id         u64
	generation      u64
	task_id         u64
	workspace_id    u64
	path            ?string
	stage           EventMetadataStage
	needs_migration bool
}

pub enum EventLspDataKind {
	semantic_tokens
	document_colors
	document_links
	folding_ranges
	code_lens
	document_symbols
}

pub struct EventLspTask {
pub mut:
	id         u64
	generation u64
}

pub struct EventLspTaskSet implements IClone {
pub mut:
	tasks map[string]EventLspTask
}

pub struct EventOffscreenTask {
pub mut:
	buffer_id u64
	task      EventLspTask
}

pub struct EventLanguageDetection {
pub mut:
	generation        u64
	task_id           u64
	buffer_id         u64
	version           u64
	waiting_for_timer bool
	active            bool
}

pub struct EventScrollRefresh {
pub mut:
	generation u64
	task_id    u64
	active     bool
}

pub struct EventBufferLocation implements IClone {
pub mut:
	buffer_id            u64
	ranges               []OffsetRange
	line_offset_from_top ?f32
}

pub enum EventJumpKind {
	point
	row
}

pub struct EventJumpData {
pub mut:
	kind                 EventJumpKind
	anchor               Anchor
	position             Point
	row                  int
	line_offset_from_top f32
}

pub struct EventDeletedRange {
pub mut:
	source         OffsetRange
	buffer_id      u64
	range          OffsetRange
	deleted_anchor ?Anchor
}

pub struct EventPaneItem {
pub mut:
	item_id   u64
	editor_id u64
	buffer_id u64
	singleton bool
}

pub struct EventOpenBufferRequest implements IClone {
pub mut:
	id                   u64
	workspace_id         u64
	pane_id              u64
	buffer_id            u64
	ranges               []OffsetRange
	line_offset_from_top ?f32
	read_only            bool
	split                bool
}

pub struct EventOpenExcerpts implements IClone {
pub mut:
	selections []EventBufferLocation
	split      bool
}

pub struct EventOpenWorkspaceRequest implements IClone {
pub mut:
	id           u64
	workspace_id u64
	selections   []EventBufferLocation
	split        bool
}

pub struct EventHighlightChunk implements IClone {
pub mut:
	text      string
	highlight ?string
}

pub struct EventHighlightToken implements IClone {
pub mut:
	text      string
	highlight ?string
}

pub struct EventTelemetry implements IClone {
pub mut:
	name                         string
	file_extension               ?string
	vim_mode                     bool
	copilot_enabled              bool
	copilot_enabled_for_language bool
	edit_prediction_provider     string
	is_remote                    bool
	save_type                    ?string
}

pub enum EventReportKind {
	opened
	saved
	closed
	other
}

pub struct EventReport {
pub mut:
	kind     EventReportKind
	autosave bool
	name     string
}

pub struct EventAction implements IClone {
pub mut:
	type_id string
	payload map[string]string
}

pub enum EventDispatchPhase {
	capture
	bubble
}

pub struct EventActionRegistration implements IClone {
pub mut:
	id          u64
	type_id     string
	listener_id u64
	renderer_id u64
	erased      bool
}

pub struct EventActionSubscription implements Drop {
pub mut:
	editor_id u64
	id        u64
	active    bool
}

pub struct EventAddon implements IClone {
pub mut:
	type_id  string
	value_id u64
	mutable  bool
}

pub struct EventChange implements IClone {
pub mut:
	range AnchorRange
	text  string
}

pub struct EventBufferChanges implements IClone {
pub mut:
	buffer_id u64
	changes   []EventChange
}

pub struct EventBreadcrumb implements IClone {
pub mut:
	text       string
	highlights []EventColoredAnchorRange
}

pub struct EventOutlineAtCursor implements IClone {
pub mut:
	buffer_id u64
	symbols   []EventBreadcrumb
}

pub struct EventsState implements IClone {
pub mut:
	gutter_hovered               bool
	blocks                       map[u64]EventBlock
	next_block_id                u64 = 1
	focused_block                ?u64
	minimap                      ?EventMinimap
	minimap_visibility           MinimapVisibility
	masked                       bool
	text_style_refinement        ?EventTextStyleRefinement
	row_highlights               map[string][]EventRowHighlight
	row_highlight_keys           []string
	highlight_order              u64
	background_highlights        map[string]EventRangeHighlights
	background_highlight_keys    []string
	gutter_highlights            map[string]EventRangeHighlights
	gutter_highlight_keys        []string
	text_highlights              map[string]EventTextHighlights
	navigation_overlays          map[string][]EventNavigationOverlay
	scrollbar_markers_dirty      bool
	active_indent_guides_dirty   bool
	breadcrumb_header            ?string
	show_cursor_when_unfocused   bool
	inline_values_enabled        bool = true
	inline_value_ids             []u64
	inline_refresh               EventInlineRefresh
	inlays                       map[u64]EventInlay
	next_inlay_id                u64 = 1
	hovered_link_symbol_range    ?AnchorRange
	jsx_tag_autoclose_enabled    map[u64]bool
	registered_buffers           map[u64]u64
	inlay_chunks                 map[u64][]u64
	bracket_highlights           []AnchorRange
	document_symbols             map[u64][]EventBreadcrumb
	document_links               map[u64][]AnchorRange
	runnables                    map[u64][]string
	applicable_language_settings map[string]LanguageSettings
	accent_data                  EventAccentData
	diagnostics_enabled          bool = true
	inline_diagnostics_enabled   bool
	word_completions_enabled     bool
	colors_enabled               bool = true
	inlay_hints_enabled          bool
	use_document_folding_ranges  bool = true
	vertical_scroll_margin       f32  = 3
	code_lens_inline             bool
	document_links_enabled       bool = true
	semantic_token_rules         []string
	disabled_lsp_folding_buffers map[u64]bool
	enable_lsp_data              bool = true
	enable_runnables             bool = true
	enable_code_lens             bool = true
	enable_mouse_wheel_zoom      bool = true
	needs_initial_lsp_refresh    bool = true
	lsp_tasks                    map[u64]EventLspTaskSet
	lsp_offscreen_tasks          map[string]EventOffscreenTask
	lsp_generation               u64
	language_detection           EventLanguageDetection
	post_scroll_refresh          EventScrollRefresh
	metadata                     EventMetadataState
	open_excerpts_events         []EventOpenExcerpts
	last_focused_descendant      ?u64
	cursor_animations            []u64
	navigation_history_enabled   bool = true
	next_action_id               u64
	action_listeners             map[u64]EventActionRegistration
	action_listener_order        []u64
	addons                       map[string]EventAddon
}

// The host owns objects from crates that have not been ported. These fields are
// coherent input snapshots; requests carry all parameters needed by adapters.
pub struct EventsHost implements IClone {
pub mut:
	resolved_file_paths            map[u64]string
	resolved_file_paths_with_root  map[u64]string
	settings                       EventSettings
	requests                       []EventHostRequest
	clipboard                      ?string
	propagated                     bool
	recent_active_editor           ?u64
	project_remote                 bool
	project_visible_worktrees      int = 1
	title                          string
	semantics_provider_available   bool
	inline_values_supported        bool = true
	language_registry_available    bool
	visible_buffer_ids             []u64
	deleted_hunk_ranges            []EventDeletedRange
	file_can_open                  map[u64]bool
	file_is_project                map[u64]bool
	redacted_ranges                map[u64][]OffsetRange
	accent_colors                  []Color
	accent_overrides               []string
	theme_accent_overrides         map[string][]string
	active_pane_id                 u64
	adjacent_pane_id               ?u64
	pane_items                     map[u64][]EventPaneItem
	open_buffer_requests           map[u64]EventOpenBufferRequest
	open_workspace_requests        map[u64]EventOpenWorkspaceRequest
	workspace_alive                bool = true
	alive_focus_handles            map[u64]bool
	hover_focused                  bool
	context_menu_focused           bool
	git_blame_present              bool
	leader_replica_present         bool
	cursor_visible                 bool = true
	last_position_map_available    bool
	telemetry                      []EventTelemetry
	styled_chunks                  []EventHighlightChunk
	styled_chunks_ready            bool
	pending_highlight_json_request ?u64
	outline_at_cursor              ?EventOutlineAtCursor
	lsp_relevant_buffers           map[u64]bool
	pixel_ratio                    f64 = 1
	suggestion_styles              EditPredictionStyles
}

pub fn (mut editor Editor) initialize_events() {
	full := editor.mode.kind == .full
	editor.events = EventsState{
		diagnostics_enabled:         full
		inline_diagnostics_enabled:  full
		enable_lsp_data:             full
		needs_initial_lsp_refresh:   full
		enable_mouse_wheel_zoom:     full
		word_completions_enabled:    full
		colors_enabled:              full
		inlay_hints_enabled:         full
		use_document_folding_ranges: full
		enable_runnables:            full
		enable_code_lens:            full
	}
}

pub fn (mut editor Editor) initialize_events_settings(cx &EditorContext) {
	editor.events.inline_values_enabled = cx.events_host.settings.inline_values_enabled
	editor.state.show_inline_diagnostics = cx.events_host.settings.inline_diagnostics
	editor.state.git_blame_inline_enabled = editor.mode.kind == .full && cx.events_host.settings.inline_blame
	editor.events.vertical_scroll_margin = cx.events_host.settings.vertical_scroll_margin
	editor.state.breadcrumbs_visibility = BreadcrumbsVisibility.from_settings(cx)
	editor.events.code_lens_inline = editor.events.enable_code_lens && cx.events_host.settings.code_lens_inline
	editor.events.document_links_enabled = cx.events_host.settings.document_links
	editor.events.semantic_token_rules = cx.events_host.settings.semantic_token_rules.clone()
	editor.events.minimap_visibility = MinimapVisibility.for_mode(&editor.mode, cx)
}

fn (mut editor Editor) event_request(mut request EventHostRequest, mut cx EditorContext) u64 {
	request.editor_id = editor.id
	request.id = cx.request(EditorRequest{
		editor_id:     editor.id
		buffer_id:     request.buffer_id
		workspace_id:  request.workspace_id
		project_id:    request.project_id
		kind:          'events.${request.operation}'
		payload:       request.properties.clone()
		ranges:        request.ranges.clone()
		offset_ranges: request.offset_ranges.clone()
		text:          request.text.clone()
		task_id:       request.task_id
		delay_ms:      request.delay_ms
	})
	id := request.id
	cx.events_host.requests << request
	return id
}

fn (mut editor Editor) event_external(operation EventExternalOperation, buffer_id u64, mut cx EditorContext) u64 {
	mut request := EventHostRequest{ operation: operation, buffer_id: buffer_id }
	return editor.event_request(mut request, mut cx)
}

fn (editor &Editor) event_emit(kind string, buffer_id u64, mut cx EditorContext) {
	cx.emit(EditorEvent{ editor_id: editor.id, buffer_id: buffer_id, kind: kind })
}

fn (mut editor Editor) event_autoscroll(autoscroll ?Autoscroll) {
	if value := autoscroll { editor.scroll.request = value }
}

fn (mut editor Editor) event_clipboard(text string, mut cx EditorContext) {
	cx.events_host.clipboard = text.clone()
	mut request := EventHostRequest{ operation: .write_clipboard, text: text.clone() }
	editor.event_request(mut request, mut cx)
}

fn (mut editor Editor) event_propagate(mut cx EditorContext) {
	cx.events_host.propagated = true
	editor.event_external(.propagate, 0, mut cx)
}

fn event_anchor_compare(a &Anchor, b &Anchor, buffer &BufferSnapshot) int {
	av := buffer.resolve_anchor(a)
	bv := buffer.resolve_anchor(b)
	return if av < bv {
		-1
	} else if av > bv {
		1
	} else {
		0
	}
}

fn event_range_compare(a &AnchorRange, b &AnchorRange, buffer &BufferSnapshot) int {
	start := event_anchor_compare(a.start, b.start, buffer)
	return if start != 0 { start } else { event_anchor_compare(a.end, b.end, buffer) }
}

fn (editor &Editor) event_latest_selection() ?Selection {
	if editor.selections.len == 0 { return none }
	mut latest := editor.selections[0].clone()
	for selection in editor.selections {
		if selection.id >= latest.id { latest = selection.clone() }
	}
	return latest
}

fn (editor &Editor) event_buffer_info(buffer_id u64) ?BufferInfo {
	if editor.buffer.singleton && (buffer_id == editor.buffer.id || buffer_id == 0) {
		return BufferInfo{
			id:                                 editor.buffer.id
			text:                               editor.buffer.text.clone()
			version:                            editor.buffer.version
			file:                               editor.buffer.file
			language:                           editor.buffer.language.clone()
			settings:                           editor.buffer.settings.clone()
			content_language_detection_enabled: editor.buffer.content_language_detection_enabled
		}
	}
	if buffer_id in editor.buffer.buffers { return editor.buffer.buffers[buffer_id].clone() }
	return none
}

fn (editor &Editor) event_buffer_ids() []u64 {
	mut ids := []u64{}
	for excerpt in editor.buffer.excerpts {
		if excerpt.buffer_id !in ids { ids << excerpt.buffer_id }
	}
	if editor.buffer.singleton && editor.buffer.id !in ids { ids << editor.buffer.id }
	for id, _ in editor.buffer.buffers { if id !in ids { ids << id } }
	return ids
}

fn (editor &Editor) event_active_buffer_id() u64 {
	selection := editor.event_latest_selection() or { return editor.buffer.id }
	head := selection.head()
	if head.buffer_id != 0 { return head.buffer_id }
	offset := editor.buffer.resolve_anchor(head)
	for excerpt in editor.buffer.excerpts {
		if offset >= excerpt.range.start && offset <= excerpt.range.end { return excerpt.buffer_id }
	}
	return editor.buffer.id
}

fn (editor &Editor) event_point(anchor Anchor) DisplayPoint {
	return editor.display.display_point_for_anchor(anchor)
}

fn event_cancel(task_id u64, mut cx EditorContext) {
	if task_id != 0 && task_id !in cx.cancelled_tasks { cx.cancelled_tasks << task_id }
}

fn (editor &Editor) event_resolve_buffer_anchor(anchor Anchor, cx &EditorContext) ?int {
	if editor.buffer.singleton && (anchor.buffer_id == 0 || anchor.buffer_id == editor.buffer.id) {
		return editor.buffer.resolve_anchor(anchor)
	}
	if snapshot := cx.buffers[anchor.buffer_id] { return snapshot.resolve_anchor(anchor) }
	info := editor.event_buffer_info(anchor.buffer_id) or { return none }
	if info.version != anchor.version { return none }
	return event_clip_utf8(info.text, anchor.offset, anchor.bias == .right)
}

fn event_can_resolve_anchor(snapshot &BufferSnapshot, anchor Anchor) bool {
	if anchor.kind != .offset || anchor_key(anchor) in snapshot.anchor_positions { return true }
	if anchor.version == snapshot.version { return true }
	for edit in snapshot.edits {
		if edit.before_version == anchor.version || edit.after_version == anchor.version {
			return true
		}
	}
	return false
}
