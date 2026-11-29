// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// External editor/display-map queries are captured explicitly. Their layout,
// placement, filtering and rendering decisions remain in the translated methods.
pub struct PlayerColor {
pub mut:
	cursor     Color
	selection  Color
	background Color
}

pub struct LineHighlightSpec {
pub mut:
	selection          bool
	breakpoint         bool
	active_stack_frame bool
}

pub enum LineNumberStyle {
	breakpoint
	diff_added
	diff_deleted
	active
	inactive
}

pub struct LayoutTheme {
pub mut:
	debugger_accent              Color
	version_control_added        Color
	version_control_deleted      Color
	version_control_word_added   Color
	version_control_word_deleted Color
	editor_active_line_number    Color
	editor_line_number           Color
	editor_background            Color
	border_variant               Color
	panel_background             Color
	default_text                 Color
	muted_text                   Color
	dark                         bool = true
}

pub struct SelectionInput implements IClone {
pub mut:
	id                  u64
	range               PointRange
	head                DisplayPoint
	reversed            bool
	contiguous_range    ?PointRange
	expanded_line_range PointRange
	active_rows         RowRange
	line_mode           bool
	cursor_shape        CursorShape
	replica_id          u64
	collaborator_id     string
	color               PlayerColor
	user_name           ?string
	hovered             bool
}

pub struct SelectionLayout implements IClone {
pub mut:
	id           u64
	head         DisplayPoint
	cursor_shape CursorShape
	is_newest    bool
	is_local     bool
	range        PointRange
	active_rows  RowRange
	user_name    ?string
}

pub struct SelectionGroup implements IClone {
pub mut:
	color      PlayerColor
	selections []SelectionLayout
}

pub struct SelectionHost implements IClone {
pub mut:
	editor_available           bool = true
	show_local                 bool = true
	focused                    bool = true
	newest_id                  u64
	cursor_offset              bool
	cursor_shape               CursorShape
	line_mode                  bool
	local                      []SelectionInput
	remote                     []SelectionInput
	unfocused                  []SelectionInput
	current_color              PlayerColor
	absent_color               PlayerColor
	leader_id                  ?string
	leader_color               ?PlayerColor
	collaboration              bool
	show_cursor_names          bool
	show_cursor_when_unfocused bool
	dragging                   bool
	hide_drop_cursor           bool
	dragged_range              PointRange
	drop_cursor                ?SelectionInput
	map                        PositionSnapshot
}

pub struct SelectionsOutput implements IClone {
pub mut:
	groups      []SelectionGroup
	active_rows map[int]LineHighlightSpec
	newest_head ?DisplayPoint
}

pub struct CursorGlyph implements IClone {
pub mut:
	point DisplayPoint
	text  string
}

pub struct CursorAnimationResult implements IClone {
pub mut:
	id      u64
	corners []PixelPoint
}

pub struct CursorHost implements IClone {
pub mut:
	show_local                    bool = true
	animation_enabled             bool
	reduce_motion                 bool
	leader_present                bool
	newest_id                     u64
	cursor_shape                  CursorShape
	autoscroll_containing_element bool
	empty_buffer                  bool
	placeholder_grapheme          ?string
	graphemes                     []CursorGlyph
	animation_results             []CursorAnimationResult
}

pub struct NavigationLabel implements IClone {
pub mut:
	text         string
	point        DisplayPoint
	x_offset     f32
	scale_factor f32 = 1
	color        Color
}

pub struct NavigationOverlaySet implements IClone {
pub mut:
	key    int
	labels []NavigationLabel
}

pub struct NavigationLabelLayout implements IClone {
pub mut:
	element UiElement
	origin  PixelPoint
}

pub struct LayoutRowInfo implements IClone {
pub mut:
	buffer_id             ?u64
	buffer_row            ?int
	wrapped_buffer_row    ?int
	multibuffer_row       ?int
	display_to_buffer_row int
	diff_status           ?DiffHunkStatus
	expand                ?ExpandSnapshot
}

pub struct ExpandSnapshot implements IClone {
pub mut:
	direction ExpandDirection
	anchor    string
}

pub enum ExpandDirection {
	up
	down
	up_and_down
}

pub struct LayoutGutterDimensions {
pub mut:
	width           f32
	margin          f32
	left_padding    f32
	right_padding   f32
	fold_area_width f32
	blame_width     f32
}

pub struct Gutter implements IClone {
pub mut:
	line_height     f32
	range           RowRange
	scroll_position ScrollPoint
	dimensions      LayoutGutterDimensions
	bounds          Bounds
	row_infos       []LayoutRowInfo
	folded_rows     map[int]bool
	strip_width     f32
}

pub struct LayoutSettings {
pub mut:
	inline_code_actions            bool = true
	git_gutter_tracked_files       bool = true
	folds                          bool = true
	line_numbers                   bool = true
	relative_numbers               bool
	relative_wrapped               bool
	number_deleted_lines           bool
	min_line_number_digits         int = 4
	minimap                        bool
	singleton                      bool = true
	full_mode                      bool = true
	companion                      bool
	diff_review_enabled            bool
	disable_expand_buttons         bool
	widest_line_number             int = 1
	inline_blame_padding           f32 = 7
	inline_blame_min_column_pixels f32
	icon_size                      f32 = 12
	rem_size                       f32 = 16
	menu_gap                       f32 = 4
	menu_aside_min_width           f32 = 260
	menu_aside_max_width           f32 = 500
	popover_y_padding              f32 = 8
	hover_gap                      f32 = 10
	popover_right_offset           f32 = 8
	minimum_popover_characters     f32 = 20
	minimum_popover_lines          f32 = 4
	file_header_height             f32 = 2
}

pub struct CreaseTrailerLayout implements IClone {
pub mut:
	element UiElement
	bounds  Bounds
}

pub struct PositionedElement implements IClone {
pub mut:
	element UiElement
	origin  PixelPoint
}

pub struct LineNumberSegment implements IClone {
pub mut:
	shaped_line ShapedLine
	bounds      Bounds
	hitbox      ?Hitbox
}

pub struct LineNumberLayout implements IClone {
pub mut:
	segments []LineNumberSegment
}

pub struct IndentGuideSettings {
pub mut:
	coloring            IndentColoring = .fixed
	background_coloring IndentColoring = .disabled
	enabled             bool           = true
	width               f32            = 1
	active_width        f32            = 1
	show_active         bool           = true
	show_inactive       bool           = true
}

pub struct IndentGuideBlock {
pub mut:
	height           int
	excerpt_boundary bool
	buffer_header    bool
}

pub struct IndentGuideSnapshot implements IClone {
pub mut:
	start_row     int
	end_row       int
	preceding_row int
	following_row int
	tab_size      int
	column_width  f32
	depth         int
	active        bool
	settings      IndentGuideSettings
	before        []IndentGuideBlock
	after         []IndentGuideBlock
}

pub struct IndentGuideLayout {
pub mut:
	origin              PixelPoint
	length              f32
	single_indent_width f32
	display_row_range   RowRange
	depth               int
	active              bool
	settings            IndentGuideSettings
}

pub struct IndentGuideBounds {
pub mut:
	offset_y f64
	length   f32
	rows     RowRange
}

pub struct WrapGuide {
pub mut:
	column_width f32
	active       bool
}

pub struct WrapGuideLayout {
pub mut:
	x      f32
	active bool
}

pub struct GutterItemSnapshot implements IClone {
pub mut:
	row     int
	anchor  string
	element UiElement
	status  string
}

pub struct DiffReviewIndicator {
pub mut:
	row    int
	active bool
}

pub struct DiffReviewPosition {
pub mut:
	row        int
	buffer_row ?int
}

pub struct WordDiff implements IClone {
pub mut:
	start          int
	end            int
	display_ranges []PointRange
}

pub struct DisplayDiffHunk implements IClone {
pub mut:
	folded       bool
	rows         RowRange
	status       DiffHunkStatus
	created_file bool
	buffer_range RowRange
	word_diffs   []WordDiff
	controls     UiElement
}

pub struct HunkLayout implements IClone {
pub mut:
	hunk   DisplayDiffHunk
	hitbox ?Hitbox
}

pub struct HunkControlBounds {
pub mut:
	row    int
	bounds Bounds
}

pub struct DiffControlsOutput implements IClone {
pub mut:
	elements []UiElement
	bounds   []HunkControlBounds
}

pub struct BlameEntry implements IClone {
pub mut:
	sha           string
	color_index   u32
	buffer_id     u64
	repository_id ?u64
	details       string
	tags          []string
	element       UiElement
	popover       UiElement
}

pub struct InlineBlameLayout implements IClone {
pub mut:
	element   UiElement
	bounds    Bounds
	buffer_id u64
	entry     BlameEntry
}

pub struct BlameColor implements IClone {
pub mut:
	color Color
	sha   string
}

pub struct BlameRow implements IClone {
pub mut:
	entry ?BlameEntry
}

pub struct InlineHost implements IClone {
pub mut:
	show_code_actions      ?bool
	available_code_actions bool

	code_action_row              ?int
	code_action_element          UiElement
	blame_inline_enabled         bool
	blame_gutter_enabled         bool
	active_tab_accept_prediction bool
	inline_blame                 ?BlameEntry
	blame_rows                   []BlameRow
	blame_popover_visible        bool
	blame_popover_target         PixelPoint
	blame_popover_entry          ?BlameEntry
	markdown_parsing             bool
	workspace_available          bool
	participant_colors           []Color
}

pub enum BlockStyle {
	fixed
	sticky
	flex
	spacer
}

pub enum LayoutBlockKind {
	custom
	folded_buffer
	excerpt_boundary
	buffer_header
	spacer
}

pub struct BlockSnapshot implements IClone {
pub mut:
	id             u64
	row            int
	kind           LayoutBlockKind
	style          BlockStyle
	height         int
	has_height     bool = true
	place_near     bool
	line_folded    bool
	start          DisplayPoint
	end            DisplayPoint
	align_to       DisplayPoint
	fallback_input ?TextLayoutInput
	buffer_id      u64
	element        UiElement
	quantized_size ?PixelSize
	focus_handle   ?u64
}

pub struct BlockLayout implements IClone {
pub mut:
	id               u64
	x_offset         f32
	row              ?int
	element          UiElement
	available_space  PixelSize
	style            BlockStyle
	overlaps_gutter  bool
	is_buffer_header bool
	focus_handle     ?u64
}

pub struct BlockHost implements IClone {
pub mut:
	blocks                   []BlockSnapshot
	focused                  ?BlockSnapshot
	focused_alive            bool
	focused_is_focused       bool
	show_buffer_headers      bool = true
	selected_buffer_ids      []u64
	selections               []PointRange
	latest_selection_anchors map[u64]string
	sticky_header_buffer     ?u64
}

pub struct RenderBlocksOutput implements IClone {
pub mut:
	block_resize_offset int
	non_spacer_blocks   []BlockLayout
	spacer_blocks       []BlockLayout
	row_block_types     map[int]bool
	resized_blocks      map[u64]int
	scroll_width        f32
}

pub struct RenderedBlock implements IClone {
pub mut:
	element  UiElement
	size     PixelSize
	row      int
	x_offset f32
}

pub enum ContextMenuPlacement {
	automatic
	above
	below
}

pub struct ContextMenuLayout {
pub mut:
	y_flipped bool
	bounds    Bounds
}

pub enum CursorPopoverKind {
	edit_prediction
	code_context_menu
}

pub struct SizedPopover implements IClone {
pub mut:
	kind    CursorPopoverKind
	element UiElement
	size    PixelSize
}

pub struct PositionedPopover implements IClone {
pub mut:
	kind   CursorPopoverKind
	bounds Bounds
}

pub struct PopoverPlacement implements IClone {
pub mut:
	items                  []PositionedPopover
	y_flipped              bool
	height                 f32
	max_width_for_stable_x f32
}

pub struct PopoverSizing {
pub mut:
	y_flipped              bool
	height                 f32
	max_width_for_stable_x f32
}

pub struct MeasuredHoverPopover implements IClone {
pub mut:
	element           UiElement
	size              PixelSize
	horizontal_offset f32
}

pub struct PopoverHost implements IClone {
pub mut:
	menu_visible            bool
	menu_from_cursor        bool
	menu_gutter_row         ?int
	menu_min_entries        int = 3
	menu_max_entries        int = 12
	menu_placement          ContextMenuPlacement
	menu                    ?UiElement
	aside                   ?UiElement
	edit_prediction_visible bool
	edit_prediction_height  f32
	edit_prediction         ?UiElement
	mouse_menu_visible      bool
	hover_point             ?DisplayPoint
	hover_elements          []UiElement
	single_debugger_hover   bool
	stable_debugger_origin  ?PixelPoint
	focused                 bool = true
	signature_help          ?UiElement
}

pub struct BreadcrumbHighlight implements IClone {
pub mut:
	range  RowRange
	styles map[string]string
}

pub struct HighlightedSegment implements IClone {
pub mut:
	text       string
	highlights []BreadcrumbHighlight
}

pub struct BreadcrumbFont implements IClone {
pub mut:
	family   string
	features map[string]int
	style    string
	weight   int = 400
}

pub struct BreadcrumbInput implements IClone {
pub mut:
	segments                   []HighlightedSegment
	font                       ?BreadcrumbFont
	prefix                     ?UiElement
	editor_id                  ?u64
	editor_alive               bool = true
	outline_callback_available bool
	has_project_path           bool
	target_abs_path            ?string
	windows_paths              bool
	tab_bar_visible            bool = true
	dirty                      bool
	multibuffer_header         bool
}

pub enum LayoutCodeMenuKind {
	none
	completion
	code_actions
	other
}

pub enum LayoutCodeActionSource {
	none
	indicator
	other
}

pub struct LayoutHost implements IClone {
pub mut:
	code_menu_kind        LayoutCodeMenuKind
	code_action_source    LayoutCodeActionSource
	selection             SelectionHost
	cursors               CursorHost
	theme                 LayoutTheme
	settings              LayoutSettings
	overlays              []NavigationOverlaySet
	rows                  []LayoutRowInfo
	show_line_numbers     ?bool
	relative_rows         map[int]int
	folded_rows           map[int]bool
	folded_buffers        map[u64]bool
	bookmarks             []GutterItemSnapshot
	breakpoints           []GutterItemSnapshot
	run_indicators        []GutterItemSnapshot
	hover_gutter_item     ?GutterItemSnapshot
	task_menu_row         ?int
	task_indicator_row    ?int
	crease_toggles        map[int]UiElement
	crease_trailers       map[int]UiElement
	indent_guides         ?[]IndentGuideSnapshot
	wrap_guides           []WrapGuide
	diff_review_visible   bool
	diff_review_indicator ?DiffReviewIndicator
	hunks                 []DisplayDiffHunk
	visible_offset_range  RowRange
	conflict_rows         map[int]bool
	hovered_diff_hunk_row ?int
	inline                InlineHost
	blocks                BlockHost
	popovers              PopoverHost
}

pub struct LayoutFrame implements IClone {
pub mut:
	editor_width             f32
	visible_rows             RowRange
	content_origin           PixelPoint
	text_origin              PixelPoint
	scroll_position          ScrollPoint
	scroll_pixels            ScrollPoint
	line_height              f32
	em_width                 f32
	em_advance               f32
	text_bounds              Bounds
	gutter_bounds            Bounds
	editor_bounds            Bounds
	viewport_bounds          Bounds
	gutter                   LayoutGutterDimensions
	line_layouts             []LineWithInvisibles
	scroll_width             f32
	right_margin             f32
	extended_right_margin    f32
	gutter_strip_width       f32
	vertical_scrollbar_width f32
	scrollbars_visible       bool
	sticky_header_height     f32
	text_align               TextAlign
	redacted_ranges          []PointRange
	newest_head              ?DisplayPoint
}

pub struct LayoutOutput implements IClone {
pub mut:
	selections           []SelectionGroup
	active_rows          map[int]LineHighlightSpec
	newest_head          ?DisplayPoint
	cursors              []CursorLayout
	navigation           []NavigationLabelLayout
	line_numbers         map[int]LineNumberLayout
	indent_guides        []IndentGuideLayout
	wrap_guides          []WrapGuideLayout
	blocks               RenderBlocksOutput
	crease_toggles       []UiElement
	crease_trailers      []CreaseTrailerLayout
	expand_toggles       []PositionedElement
	hunks                []HunkLayout
	word_diff_highlights []ColoredPointRange
	diff_controls        DiffControlsOutput
	gutter_elements      []UiElement
	inline_code_actions  ?UiElement
	inline_blame         ?InlineBlameLayout
	blamed_rows          []UiElement
	context_menu         ?ContextMenuLayout
}
