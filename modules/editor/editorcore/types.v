// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

pub const file_header_height = 2
pub const buffer_header_padding = f32(0.25)
pub const multi_buffer_excerpt_header_height = 1
pub const cursor_blink_interval_ms = i64(500)
pub const max_line_len = 1024
pub const min_navigation_history_row_delta = 10
pub const max_selection_history_len = 1024
pub const min_language_detection_len = 20
pub const language_detection_debounce_timeout_ms = i64(200)
pub const cursors_visible_for_ms = i64(2000)
pub const code_actions_debounce_timeout_ms = i64(250)
pub const selection_highlight_debounce_timeout_ms = i64(100)
pub const code_action_timeout_ms = i64(5000)
pub const format_timeout_ms = i64(5000)
pub const scroll_center_top_bottom_debounce_timeout_ms = i64(1000)
pub const lsp_request_debounce_timeout_ms = i64(50)
pub const edit_prediction_key_context = 'edit_prediction'
pub const minimap_font_size = f32(2)

pub enum Bias {
	left
	right
}

pub enum Direction {
	prev
	next
}

pub enum AnchorKind {
	offset
	min
	max
}

pub struct Point {
pub mut:
	row    int
	column int
}

pub struct DisplayPoint {
pub mut:
	row    int
	column int
}

pub struct PixelPoint {
pub mut:
	x f32
	y f32
}

pub struct PixelSize {
pub mut:
	width  f32
	height f32
}

pub struct Bounds {
pub mut:
	origin PixelPoint
	size   PixelSize
}

pub struct OffsetRange {
pub mut:
	start int
	end   int
}

pub struct RowRange {
pub mut:
	start int
	end   int
}

pub struct PointRange {
pub mut:
	start Point
	end   Point
}

pub struct DisplayRange {
pub mut:
	start DisplayPoint
	end   DisplayPoint
}

pub struct Anchor {
pub mut:
	offset     int
	version    u64
	bias       Bias
	buffer_id  u64
	excerpt_id u64
	kind       AnchorKind
}

pub struct AnchorRange {
pub mut:
	start Anchor
	end   Anchor
}

pub enum SelectionGoalKind {
	none
	horizontal
	horizontal_range
}

pub struct SelectionGoal {
pub mut:
	kind       SelectionGoalKind
	column     f32
	end_column f32
}

pub struct Selection implements IClone {
pub mut:
	id       u64
	start    Anchor
	end      Anchor
	reversed bool
	goal     SelectionGoal
}

pub struct PointSelection {
pub mut:
	id       u64
	start    Point
	end      Point
	reversed bool
	goal     SelectionGoal
}

pub struct TextEdit implements IClone {
pub mut:
	range   OffsetRange
	text    string
	ordinal int
}

pub struct BufferEdit implements IClone {
pub mut:
	before_version  u64
	after_version   u64
	range           OffsetRange
	inserted_length int
	restore         bool
}

pub struct BufferTransaction implements IClone {
pub mut:
	id              u64
	before_text     string
	after_text      string
	before_version  u64
	after_version   u64
	timestamp_ms    i64
	before_excerpts []Excerpt
	after_excerpts  []Excerpt
	before_buffers  map[u64]BufferInfo
	after_buffers   map[u64]BufferInfo
	before_dirty    bool
	after_dirty     bool
}

pub struct BufferFile implements IClone {
pub mut:
	path          string
	absolute_path string
	file_name     string
	worktree_id   u64
	private       bool
	local         bool = true
	deleted       bool
}

pub struct LanguageSettings implements IClone {
pub mut:
	tab_size                      int = 4
	hard_tabs                     bool
	indent_list_on_tab            bool
	use_autoclose                 bool   = true
	use_auto_surround             bool   = true
	soft_wrap                     string = 'none'
	preferred_line_length         int    = 80
	comment_prefixes              []string
	wrap_comments                 bool = true
	format_on_save                string
	show_wrap_guides              bool
	show_edit_predictions         bool = true
	show_completions_on_input     bool = true
	show_completion_documentation bool = true
	colorize_brackets             bool
	semantic_tokens               string = 'off'
	lsp_insert_mode               string = 'replace_suffix'
}

pub struct BufferInfo implements IClone {
pub mut:
	id                                 u64
	text                               string
	version                            u64
	file                               ?BufferFile
	language                           string
	settings                           LanguageSettings
	dirty                              bool
	read_only                          bool
	capability                         string = 'read_write'
	remote_selections                  []RemoteSelection
	content_language_detection_enabled bool = true
}

pub struct Excerpt implements IClone {
pub mut:
	id            u64
	buffer_id     u64
	range         OffsetRange
	buffer_range  OffsetRange
	primary_range ?OffsetRange
	context_start Point
	context_end   Point
}

// A host supplies coherent MultiBuffer snapshots. The in-memory adapter keeps
// byte-based edits and versioned anchors executable without a Rust backend.
pub struct BufferSnapshot implements IClone {
pub mut:
	id                                 u64
	title_override                     ?string
	text                               string
	version                            u64
	singleton                          bool = true
	excerpts                           []Excerpt
	buffers                            map[u64]BufferInfo
	file                               ?BufferFile
	language                           string
	settings                           LanguageSettings
	dirty                              bool
	read_only                          bool
	capability                         string = 'read_write'
	edits                              []BufferEdit
	transactions                       []BufferTransaction
	redo_transactions                  []BufferTransaction
	active_transaction                 ?BufferTransaction
	transaction_depth                  int
	next_transaction_id                u64 = 1
	next_version                       u64 = 1
	remote_selections                  []RemoteSelection
	anchor_positions                   map[string]int
	content_language_detection_enabled bool = true
}

pub struct DisplayRowInfo implements IClone {
pub mut:
	buffer_row          ?int
	wrapped_buffer_row  ?int
	buffer_column_start int
	buffer_id           u64
	excerpt_id          u64
	header              bool
	block               bool
	soft_wrapped        bool
	deleted             bool
	line_length         int
	text                string
	wrap_row            ?int
	fold_row            ?int
	soft_wrap_indent    ?int
}

pub struct DisplayMapping {
pub mut:
	buffer_point  Point
	display_point DisplayPoint
	bias          Bias
}

pub struct DisplaySnapshot implements IClone {
pub mut:
	buffer           BufferSnapshot
	rows             []DisplayRowInfo
	mappings         []DisplayMapping
	glyph_x          map[string]f32
	folded_ranges    []AnchorRange
	folded_buffers   []u64
	folded_rows      []int
	masked           bool
	placeholder_text string
	wrap_width       ?f32
	soft_wrap        SoftWrap
}

pub struct ScrollState implements IClone {
pub mut:
	anchor               Anchor
	x                    f64
	y                    f64
	offset_x             f32
	offset_y             f32
	visible_line_count   f64
	visible_column_count f64
	request              ?Autoscroll
	ongoing_scroll       bool
}

pub struct Autoscroll implements IClone {
pub mut:
	kind   string = 'fit'
	center bool
	anchor ?Anchor
	offset f32
}

pub enum ModeKind {
	single_line
	auto_height
	full
	minimap
}

pub enum SizingBehavior {
	default
	exclude_overscroll_margin
	size_by_content
}

pub struct EditorMode implements IClone {
pub mut:
	kind                                    ModeKind = .full
	min_lines                               int      = 1
	max_lines                               ?int
	scale_ui_elements_with_buffer_font_size bool = true
	show_active_line_background             bool = true
	sizing_behavior                         SizingBehavior
	parent_id                               ?u64
}

pub enum SoftWrapKind {
	git_diff
	none
	editor_width
	bounded
}

pub struct SoftWrap {
pub mut:
	kind                  SoftWrapKind
	preferred_line_length int
}

pub enum CursorShape {
	bar
	block
	underline
	hollow
}

pub struct Color {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

pub struct UnderlineStyle {
pub mut:
	thickness f32
	color     ?Color
	wavy      bool
}

pub struct HighlightStyle implements IClone {
pub mut:
	color            ?Color
	background_color ?Color
	font_weight      ?int
	italic           ?bool
	underline        ?UnderlineStyle
	strikethrough    ?UnderlineStyle
	fade_out         ?f32
}

pub struct TextStyle implements IClone {
pub mut:
	font_id        int
	font_family    string
	font_size      f32 = 14
	line_height    f32 = 20
	font_weight    int = 400
	italic         bool
	color          Color
	font_features  map[string]int
	font_fallbacks []string
}

pub struct PlayerColor {
pub mut:
	cursor     Color
	background Color
	selection  Color
}

pub struct StatusColors {
pub mut:
	hint            Color
	hint_background Color
	error           Color
	warning         Color
	success         Color
}

pub struct Theme implements IClone {
pub mut:
	name       string
	appearance string = 'dark'
	colors     map[string]Color
	syntax     map[string]HighlightStyle
	status     StatusColors
	players    []PlayerColor
	accents    []Color
}

pub struct EditPredictionStyles implements IClone {
pub mut:
	insertion  HighlightStyle
	whitespace HighlightStyle
}

pub struct EditorStyle implements IClone {
pub mut:
	background             Color
	border                 Color
	local_player           PlayerColor
	text                   TextStyle
	scrollbar_width        f32
	syntax                 map[string]HighlightStyle
	status                 StatusColors
	inlay_hints_style      HighlightStyle
	edit_prediction_styles EditPredictionStyles
	unnecessary_code_fade  f32
	show_underlines        bool = true
}

pub struct FontMetrics {
pub mut:
	available   bool
	em_width    f32
	em_advance  f32
	line_height f32
	descent     f32
	digit_width f32
}

pub struct Modifiers {
pub mut:
	shift    bool
	control  bool
	alt      bool
	platform bool
	function bool
}

pub struct UiElement implements IClone {
pub mut:
	kind     string
	id       string
	text     string
	icon     string
	color    string
	children []UiElement
	styles   map[string]string
	action   string
	payload  map[string]string
	disabled bool
}

pub struct EditorWindow implements IClone {
pub mut:
	id             u64
	focused_handle ?u64
	modifiers      Modifiers
	active         bool = true
	bounds         Bounds
	font_metrics   FontMetrics
	text_style     TextStyle
	mouse_position PixelPoint
	rem_size       f32 = 16
}

pub struct EditorRequest implements IClone {
pub mut:
	id            u64
	editor_id     u64
	buffer_id     u64
	workspace_id  u64
	project_id    u64
	kind          string
	payload       map[string]string
	ranges        []AnchorRange
	offset_ranges []OffsetRange
	text          string
	task_id       u64
	delay_ms      i64
}

pub struct EditorEvent implements IClone {
pub mut:
	editor_id              u64
	buffer_id              u64
	kind                   string
	text                   string
	ranges                 []AnchorRange
	payload                map[string]string
	local                  bool
	transaction_id         ?u64
	buffer_ids             []u64
	excerpt_anchors        []Anchor
	selections_by_buffer   map[u64]EventBufferSelectionRanges
	utf16_range_to_replace ?OffsetRange
	folded                 bool
	split                  bool
	autoscroll             bool
	total_count            int
	anchor                 ?Anchor
	is_deactivate          bool
	lines                  int
	direction              string
	path_key               string
}

pub struct EventBufferSelectionRanges implements IClone {
pub mut:
	ranges      []OffsetRange
	line_offset ?int
}

pub struct EditorSettings implements IClone {
pub mut:
	minimap_enabled        bool
	breadcrumbs            bool = true
	inlay_hint_background  bool
	excerpt_context_lines  int  = 2
	min_line_number_digits int  = 4
	show_line_numbers      bool = true
	show_git_diff_gutter   bool = true
	show_code_actions      bool = true
	show_runnables         bool = true
	show_breakpoints       bool = true
	show_bookmarks         bool = true
	show_indent_guides     bool = true
	show_wrap_guides       bool
	show_gutter            bool   = true
	show_folds             bool   = true
	current_line_highlight string = 'all'
	multi_cursor_modifier  string = 'alt'
	buffer_font_size       f32    = 14
	ui_font_size           f32    = 14
	buffer_font_family     string
	buffer_font_features   map[string]int
	buffer_font_fallbacks  []string
	buffer_line_height     f32  = 1.618
	scrollbar_width        f32  = 12
	show_underlines        bool = true
	unnecessary_code_fade  f32
	format_timeout_ms      i64 = 5000
	default_language       string
	ui_font_family         string
	ui_font_features       map[string]int
	ui_font_weight         int = 400
}

@[heap]
pub struct Editor {
pub mut:
	id                         u64
	mode                       EditorMode
	buffer                     BufferSnapshot
	display                    DisplaySnapshot
	selections                 []Selection
	project_id                 ?u64
	workspace_id               ?u64
	focus_handle               u64
	read_only                  bool
	style                      ?EditorStyle
	scroll                     ScrollState
	state                      StateState
	editing                    EditingState
	events                     EventsState
	change_list                ChangeList
	selection_history          SelectionHistory
	add_selections_state       ?AddSelectionsState
	select_next_state          ?SelectNextState
	select_prev_state          ?SelectNextState
	select_syntax_node_history SelectSyntaxNodeHistory
	deferred_selection_effects ?DeferredSelectionEffectsState
	lookup_key                 ?string
}

pub struct EditorContext {
pub mut:
	next_id                            u64 = 1
	now_ms                             i64
	platform                           string = 'linux'
	settings                           EditorSettings
	language_settings                  LanguageSettings
	theme                              Theme
	font_metrics                       FontMetrics
	editors                            map[u64]&Editor
	buffers                            map[u64]BufferSnapshot
	requests                           []EditorRequest
	emitted_events                     []EditorEvent
	notifications                      []u64
	errors                             []string
	logs                               []string
	registrations                      []string
	key_bindings                       map[string]string
	cancelled_tasks                    []u64
	state_host                         StateHost
	editing_host                       EditingHost
	events_host                        EventsHost
	foundation_host                    FoundationHost
	erased_factory_registered          bool
	excerpt_context_factory_registered bool
}

pub struct EditorSnapshot implements IClone {
pub mut:
	mode                               EditorMode
	show_gutter                        bool
	offset_content                     bool
	sticky_line_number_digits          int
	show_line_numbers                  ?bool
	number_deleted_lines               bool
	show_git_diff_gutter               ?bool
	show_code_actions                  ?bool
	show_runnables                     ?bool
	show_breakpoints                   ?bool
	show_bookmarks                     ?bool
	git_blame_gutter_max_author_length ?int
	display_snapshot                   DisplaySnapshot
	placeholder_display_snapshot       ?DisplaySnapshot
	is_focused                         bool
	scroll_anchor                      ScrollState
	current_line_highlight             string
	gutter_hovered                     bool
	semantic_tokens_enabled            bool
}

pub struct RemoteSelection implements IClone {
pub mut:
	replica_id      u64
	selection       Selection
	cursor_shape    CursorShape
	collaborator_id u64
	is_agent        bool
	line_mode       bool
	user_name       ?string
	color           PlayerColor
}

pub struct GutterDimensions {
pub mut:
	left_padding            f32
	right_padding           f32
	width                   f32
	margin                  f32
	git_blame_entries_width ?f32
}

pub struct CharacterDimensions {
pub mut:
	em_width    f32
	em_advance  f32
	line_height f32
}
