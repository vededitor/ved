// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Native display/scroll APIs supply these snapshots. The calculations and event
// decisions from element.rs remain in the translated methods below.
pub struct ScrollPoint {
pub mut:
	x f64
	y f64
}

pub struct ScrollRange {
pub mut:
	start f64
	end   f64
}

pub struct PathStep implements IClone {
pub mut:
	kind     string
	position PixelPoint
	control  PixelPoint
}

pub enum ScrollBeyondLastLine {
	one_page
	off
	vertical_scroll_margin
}

pub enum ScrollbarVisibility {
	auto
	system
	always
	never
}

pub enum ScrollbarDiagnostics {
	none
	error
	warning
	information
	all
}

pub enum ScrollbarThumbState {
	idle
	hovered
	dragging
}

pub enum MinimapVisibility {
	auto
	always
	never
}

pub enum MinimapThumb {
	always
	hover
}

pub enum MinimapThumbBorder {
	full
	left_only
	left_open
	right_open
	none
}

pub struct ScrollbarAxes {
pub mut:
	horizontal bool
	vertical   bool
}

pub struct ActiveScrollbarState {
pub mut:
	axis        Axis
	thumb_state ScrollbarThumbState
}

pub struct ScrollbarSettings {
pub mut:
	show            ScrollbarVisibility  = .auto
	axes            ScrollbarAxes        = ScrollbarAxes{ horizontal: true, vertical: true }
	git_diff        bool                 = true
	search_results  bool                 = true
	selected_text   bool                 = true
	selected_symbol bool                 = true
	diagnostics     ScrollbarDiagnostics = .all
	cursors         bool                 = true
}

pub struct MinimapSettings {
pub mut:
	show              MinimapVisibility = .auto
	on_active_editor  bool
	thumb             MinimapThumb       = .hover
	thumb_border      MinimapThumbBorder = .left_only
	max_width_columns int                = 80
}

pub struct ScrollbarLayoutInformation {
pub mut:
	editor_bounds   Bounds
	scroll_range    PixelSize
	glyph_grid_cell PixelSize
}

pub struct CursorMarker {
pub mut:
	position DisplayPoint
	color    Color
}

pub struct RemoteScrollbarCursor {
pub mut:
	head            DisplayPoint
	color           Color
	collaborator_id u64
}

pub struct ScrollbarCursors implements IClone {
pub mut:
	markers         []CursorMarker
	any_non_visible bool
}

pub struct ColoredRowRange {
pub mut:
	start int
	end   int
	color Color
}

pub struct ScrollbarLayout implements IClone {
pub mut:
	hitbox         Hitbox
	visible_range  ScrollRange
	text_unit_size f32
	thumb_bounds   ?Bounds
	thumb_state    ScrollbarThumbState
}

pub struct ScrollbarAxisLayout implements IClone {
pub mut:
	layout ScrollbarLayout
	axis   Axis
}

pub struct EditorScrollbars implements IClone {
pub mut:
	vertical       ?ScrollbarLayout
	horizontal     ?ScrollbarLayout
	visible        bool
	cursor_markers []CursorMarker
}

pub struct MinimapLayout implements IClone {
pub mut:
	minimap                      UiElement
	thumb_layout                 ScrollbarLayout
	minimap_scroll_top           f64
	minimap_line_height          f32
	thumb_border_style           MinimapThumbBorder
	max_scroll_top               f64
	thumb_pixels_per_editor_line ?f32
}

pub struct PointClip {
pub mut:
	point DisplayPoint
	left  DisplayPoint
	right DisplayPoint
	bias  ?Bias
}

// The display-map adapter supplies exceptions for folds, expanded tabs,
// multibyte glyph interiors and inlays. Every other point is a plain text point
// clipped to the supplied display-line lengths; no buffer coordinate mapping is
// fabricated here.
pub struct PositionSnapshot implements IClone {
pub mut:
	line_lengths []int
	clips        []PointClip
	inlay_spans  []PointRange
}

pub struct PositionMap implements IClone {
pub mut:
	size                     PixelSize
	line_height              f32 = 1
	scroll_position          ScrollPoint
	scroll_pixel_position    ScrollPoint
	scroll_max               ScrollPoint
	em_advance               f32 = 1
	em_layout_width          f32 = 1
	visible_row_range        RowRange
	line_layouts             []LineWithInvisibles
	snapshot                 PositionSnapshot
	text_align               TextAlign
	content_width            f32
	content_origin           PixelPoint
	text_hitbox              Hitbox
	gutter_hitbox            Hitbox
	inline_blame_bounds      ?InlineBlameBounds
	display_hunks            []HunkLayout
	diff_hunk_control_bounds []HunkControlBounds
}

pub struct InlineBlameBounds implements IClone {
pub mut:
	bounds    Bounds
	buffer_id u64
	entry     BlameEntry
}

pub struct PointForPosition {
pub mut:
	previous_valid  DisplayPoint
	next_valid      DisplayPoint
	nearest_valid   DisplayPoint
	exact_unclipped DisplayPoint
}

pub struct CursorName implements IClone {
pub mut:
	string     string
	color      Color
	is_top_row bool
}

pub struct CursorLayout implements IClone {
pub mut:
	origin           PixelPoint
	block_width      f32
	line_height      f32
	color            Color
	cursor_shape     CursorShape
	block_text       ?ShapedLine
	cursor_name      ?UiElement
	animated_corners ?[4]PixelPoint
	// Native path construction can reject invalid animation geometry.
	animated_path_valid bool = true
}

pub struct HighlightedRangeLine {
pub mut:
	start_x f32
	end_x   f32
}

pub struct HighlightedRange implements IClone {
pub mut:
	start_y       f32
	line_height   f32
	lines         []HighlightedRangeLine
	color         Color
	corner_radius f32
}

pub struct GeometryPalette {
pub mut:
	track_background                Color
	track_border                    Color
	thumb_background                Color
	thumb_hover_background          Color
	thumb_active_background         Color
	thumb_border                    Color
	minimap_thumb_background        Color
	minimap_thumb_hover_background  Color
	minimap_thumb_active_background Color
	minimap_thumb_border            Color
	diff_added                      Color
	diff_modified                   Color
	diff_deleted                    Color
	error                           Color
	warning                         Color
	info                            Color
	hint                            Color
}

pub enum MarkerDiffKind {
	added
	modified
	deleted
}

pub struct GeometryDiffHunk {
pub mut:
	range RowRange
	kind  MarkerDiffKind
}

pub enum MarkerHighlightKind {
	search
	selected_text
	symbol_read
	symbol_write
	other
}

pub struct GeometryBackgroundHighlights implements IClone {
pub mut:
	kind   MarkerHighlightKind
	ranges []PointRange
}

pub struct GeometryDiagnostic {
pub mut:
	range PointRange
	// LSP severity ordering: error=1, warning=2, information=3, hint=4.
	severity int = 1
}

pub struct ScrollbarMarkerState implements IClone {
pub mut:
	dirty           bool = true
	markers         []PaintCommand
	scrollbar_size  PixelSize
	pending_refresh u64
}

pub struct ScrollbarMarkerRefresh implements IClone {
pub mut:
	scrollbar     ScrollbarLayout
	settings      ScrollbarSettings
	palette       GeometryPalette
	is_singleton  bool
	show_git_diff bool
	hunks         []GeometryDiffHunk
	highlights    []GeometryBackgroundHighlights
	diagnostics   []GeometryDiagnostic
}

pub struct ScrollbarMouseCallbacks implements IClone {
pub mut:
	layout                   EditorScrollbars
	mouse_position           PixelPoint
	installed_while_dragging bool
}

pub struct MinimapMouseCallbacks implements IClone {
pub mut:
	layout                   MinimapLayout
	mouse_position           PixelPoint
	installed_while_dragging bool
}

pub struct GeometryMouseEvent {
pub mut:
	kind         string
	position     PixelPoint
	capture      bool
	left_pressed bool
	dragging     bool
}

pub struct GeometryHost implements IClone {
pub mut:
	show_scrollbars          ScrollbarAxes = ScrollbarAxes{ horizontal: true, vertical: true }
	settings                 ScrollbarSettings
	minimap_settings         MinimapSettings
	palette                  GeometryPalette
	active_drag              bool
	hovered_hitboxes         []u64
	is_singleton             bool = true
	allow_git_diff_markers   bool
	has_diff_hunks           bool
	has_diagnostics          bool
	scrollbars_visible       bool
	show_indent_guides       ?bool
	local_heads              []DisplayPoint
	pending_head             ?DisplayPoint
	remote_cursors           []RemoteScrollbarCursor
	leader_id                ?u64
	local_cursor_color       Color
	active_scrollbar_state   ?ActiveScrollbarState
	minimap_thumb_state      ?ScrollbarThumbState
	minimap_editor_id        ?u64
	active_editor_id         ?u64
	minimap_font_size        f32 = 2
	minimap_font_size_is_rem bool
	line_height_is_relative  bool       = true
	mode                     EditorMode = .full
	current_scroll           ScrollPoint
	hunks                    []GeometryDiffHunk
	background_highlights    []GeometryBackgroundHighlights
	diagnostics              []GeometryDiagnostic
	marker_state             ScrollbarMarkerState
	marker_refreshes         map[u64]ScrollbarMarkerRefresh
	scrollbar_callbacks      ?ScrollbarMouseCallbacks
	minimap_callbacks        ?MinimapMouseCallbacks
}
