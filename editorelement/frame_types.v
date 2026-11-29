// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

pub enum SoftWrapKind {
	git_diff
	none
	editor_width
	bounded
}

pub struct SoftWrap {
pub mut:
	kind   SoftWrapKind = .editor_width
	column int
}

pub enum CurrentLineHighlight {
	none
	gutter
	line
	all
}

pub enum DocumentColorsMode {
	none
	inlay
	background
	border
}

pub enum IndentColoring {
	disabled
	fixed
	indent_aware
}

pub struct LineHighlight {
pub mut:
	background     Color
	border         ?Color
	include_gutter bool
	type_id        u64
}

pub struct DocumentColors implements IClone {
pub mut:
	mode   DocumentColorsMode
	ranges []ColoredPointRange
}

pub struct SelectedBufferRange implements IClone {
pub mut:
	selection_id u64
	buffer_ids   []u64
}

pub struct SelectionAnchor implements IClone {
pub mut:
	selection_id u64
	buffer_id    u64
	anchor       string
}

pub struct DebugRange implements IClone {
pub mut:
	buffer_id     u64
	buffer_range  RowRange
	display_range PointRange
	value         string
	color         PlayerColor
}

pub struct StickyHeaderLine implements IClone {
pub mut:
	offset  f32
	element UiElement
}

pub struct StickyHeaders implements IClone {
pub mut:
	lines []StickyHeaderLine
}

// These are results of methods on the external Editor/DisplayMap, not local
// approximations of buffer coordinate conversion or native font shaping.
pub struct FrameSnapshot implements IClone {
pub mut:
	max_point                 DisplayPoint
	longest_row               int
	scroll_position           ScrollPoint
	position                  PositionSnapshot
	rows                      []LayoutRowInfo
	highlighted_rows          map[int]LineHighlight
	highlighted_ranges        []ColoredPointRange
	highlighted_gutter_ranges []ColoredPointRange
	redacted_ranges           []PointRange
	document_colors           ?DocumentColors
	diff_review_drag_rows     ?RowRange
	selected_buffer_ranges    []SelectedBufferRange
	selection_anchors         []SelectionAnchor
	newest_selection_anchor   ?SelectionAnchor
	current_selection_head    ?int
	show_git_diff_gutter      ?bool
	show_bookmarks            ?bool
	show_breakpoints          ?bool
	all_diff_hunks_expanded   bool
	debug_ranges              []DebugRange
	debug_excerpts            []DebugExcerptRange
	debug_projections         []DebugRangeProjection
}

pub struct SnapshotUpdate implements IClone {
pub mut:
	kind                string
	snapshot            FrameSnapshot
	layout              ?LayoutHost
	visible_chunks      ?[]HighlightedChunk
	longest_line_chunks ?[]HighlightedChunk
}

pub struct FrozenScrollState {
pub mut:
	range        PixelSize
	editor_width f32
}

pub struct FrameHost implements IClone {
pub mut:
	snapshot                     FrameSnapshot
	gutter                       LayoutGutterDimensions
	git_gutter_width             ?f32
	vertical_scroll_margin       f32
	scroll_beyond_last_line      ScrollBeyondLastLine = .off
	current_line_highlight       CurrentLineHighlight = .all
	unstaged_hollow              bool                 = true
	staged_statuses              map[string]bool
	tracked_files_gutter         bool           = true
	indent_coloring              IndentColoring = .fixed
	indent_background_coloring   IndentColoring = .disabled
	indent_accents               []Color
	gutter_runnables             bool = true
	gutter_bookmarks             bool = true
	gutter_breakpoints           bool = true
	sticky_scroll_enabled        bool
	buffer_headers_enabled       bool = true
	sticky_headers               ?StickyHeaders
	sticky_buffer_header         ?UiElement
	sticky_header_excerpt_id     ?u64
	file_header_height           int = 2
	header_bottom_padding        f32
	inline_blame_location_inline bool = true
	longest_line_blame           ?UiElement
	inline_blame_padding         f32
	longest_line_chunks          []HighlightedChunk
	visible_chunks               []HighlightedChunk
	empty                        bool
	placeholder                  ?string
	semantic_tokens_enabled      bool
	use_tree_sitter              bool = true
	longest_use_tree_sitter      bool = true
	diagnostics_visible          bool = true
	line_chunks                  map[int][]HighlightedChunk
	min_contrast                 f32
	max_line_len                 int    = 1024
	tab_symbol                   string = '→'
	space_symbol                 string = '·'
	whitespace                   WhitespaceSetting
	text_paint_state             TextPaintInput
	rounded_selection            bool = true
	point_diagnostics            PointDiagnosticsInput
	inline_diagnostics           []InlineDiagnostic
	inline_diagnostic_config     InlineDiagnosticInput
	edit_prediction_popover      ?UiElement
	edit_prediction_origin       ?PixelPoint
	mouse_context_menu           ?UiElement
	show_diff_hunk_renderer      bool
	search_results_hold          bool
	frozen_scroll_state          ?FrozenScrollState
	vertical_autoscroll_scrolled bool
	needs_horizontal_autoscroll  bool
	horizontal_autoscroll        ?ScrollPoint
	clamp_scroll_left            bool = true
	updates                      []SnapshotUpdate
	request_pending              bool
	debug_assertions             bool
	breakpoint_verified          map[int]bool
	breakpoint_enabled           map[int]bool
	diff_review_button           ?UiElement
}

pub struct ActionAvailability implements IClone {
pub mut:
	pending_inline_input           bool
	multibuffer                    bool
	lsp_data                       bool = true
	can_accept_inlay_hint          bool
	inline_diagnostics             bool
	supports_minimap               bool
	blame                          bool
	blame_revision_target          bool
	blame_previous_revision_target bool
	read_only                      bool
	wrap_selections_in_tag         bool
	can_format_selections          bool
}

pub enum ActionResultPolicy {
	direct
	log_error
	detach_log_error
	optional_notify
	optional_log
	scroll
	rewrap
	handle_input
}

pub struct ActionBinding implements IClone {
pub mut:
	id            u64
	editor_id     u64
	action_type   string
	handler       string
	policy        ActionResultPolicy
	scroll_unit   string
	scroll_amount f64
}

pub struct ActionContinuation implements IClone {
pub mut:
	binding ActionBinding
}

pub struct ActionReply implements IClone {
pub mut:
	has_task bool
	task_id  u64
	error    ?string
}

pub struct ActionEvent implements IClone {
pub mut:
	registration_id u64
	phase           DispatchPhase = .bubble
	text            string
	data            map[string]string
}

pub struct EditorState implements IClone {
pub mut:
	id                                      u64
	alive                                   bool       = true
	mode                                    EditorMode = .full
	min_lines                               int        = 1
	max_lines                               ?int
	sizing_behavior                         SizingBehavior
	style                                   ?EditorStyle
	soft_wrap                               SoftWrap
	scale_ui_elements_with_buffer_font_size bool = true
	parent_editor_id                        ?u64
	parent_editor_alive                     bool
	singleton                               bool = true
	read_only                               bool
	show_active_line_background             bool = true
	focus_handle                            u64
	key_context                             string
	availability                            ActionAvailability
	custom_actions                          []string
	bindings                                []ActionBinding
	pending_actions                         map[u64]ActionContinuation
	key_callbacks                           map[u64]PositionMap
	inlay_toggle_modifiers                  ?Modifiers
	hover_focused                           bool
	has_pending_selection                   bool
	autoscroll_request                      ?string
	wrap_width                              ?f32
	renderer_widths                         map[u64]f32
	last_bounds                             ?Bounds
	last_position_map                       ?PositionMap
	last_right_margin                       f32
	last_horizontal_scrollbar_visible       bool
	visible_line_count                      f64
	visible_column_count                    f64
	gutter_dimensions                       LayoutGutterDimensions
}

pub struct EditorRequestLayoutState {
pub mut:
	prepaint_depth     int
	max_prepaint_depth int = 5
}

pub struct EditorPrepaintGuard {
pub mut:
	depth    int
	released bool
}

pub struct LineNumberPaintContinuation implements IClone {
pub mut:
	editor_id    u64
	hitbox_id    u64
	cursor_style string
}

pub struct LayoutRequest implements IClone {
pub mut:
	id              u64
	width           ?f32
	height          ?f32
	width_relative  bool = true
	height_relative bool
	measured        bool
	state           EditorRequestLayoutState
}

pub struct KnownDimensions {
pub mut:
	width  ?f32
	height ?f32
}

pub struct EditorLayout implements IClone {
pub mut:
	ready                     bool
	position_map              PositionMap
	hitbox                    Hitbox
	gutter_hitbox             Hitbox
	content_origin            PixelPoint
	scrollbars_layout         ?EditorScrollbars
	minimap                   ?MinimapLayout
	mode                      EditorMode
	visible_display_row_range RowRange
	text_align                TextAlign
	content_width             f32
	ui                        LayoutOutput
	text                      TextPaintInput
	frame                     LayoutFrame
	highlighted_rows          map[int]LineHighlight
	highlighted_gutter_ranges []ColoredPointRange
	document_colors           ?DocumentColors
	inline_diagnostics        map[int]UiElement
	edit_prediction_popover   ?UiElement
	mouse_context_menu        ?UiElement
	sticky_buffer_header      ?UiElement
	sticky_headers            ?StickyHeaders
	bookmarks                 []UiElement
	breakpoints               []UiElement
	test_indicators           []UiElement
	diff_review_button        ?UiElement
	show_git_diff_gutter      bool
	all_diff_hunks_expanded   bool
}
