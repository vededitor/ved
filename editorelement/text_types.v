// SPDX-License-Identifier: GPL-3.0-or-later
module editorelement

// Native font shaping, chunk renderers and underline rasterization belong to
// GPUI. These are exact supplied snapshots, not estimated font measurements.
pub struct UnderlineStyle {
pub mut:
	color     Color
	thickness f32
	wavy      bool
}

pub struct TextRun implements IClone {
pub mut:
	len              int
	font_id          int
	font_features    map[string]int
	color            Color
	background_color ?Color
	underline        ?UnderlineStyle
	strikethrough    ?UnderlineStyle
}

pub struct TextGlyph {
pub mut:
	index   int
	x       f32
	advance f32
	font_id int
}

// One callback actually invoked by the native text paint operation. The
// origin is absolute logical pixels; the range uses shaped-text byte indices.
pub struct UnderlineCallback {
pub mut:
	range  RowRange
	origin PixelPoint
	width  f32
	style  UnderlineStyle
}

pub struct ShapedLine implements IClone {
pub mut:
	text      string
	len       int
	width     f32
	font_size f32
	ascent    f32
	descent   f32
	runs      []TextRun
	glyphs    []TextGlyph
	pending   bool
}

pub struct UnderlinePaintInput implements IClone {
pub mut:
	line         ShapedLine
	origin       PixelPoint
	line_height  f32
	mask         Bounds
	scale_factor f32
}

pub struct UnderlinePaintRequest implements IClone {
pub mut:
	request_id u64
	input      UnderlinePaintInput
}

// Replay the native drawing recorded immediately before this callback, then
// execute the translated callback. Record zero means that segment was empty.
pub struct UnderlinePaintStep {
pub mut:
	native_record_id u64
	callback         UnderlineCallback
}

// Preparing this result executes the native operation once into a recording.
// Its steps stop exactly where that operation returned, including failure.
// Replaying these records must never rerasterize the line independently.
pub struct UnderlinePaintSample implements IClone {
pub mut:
	input                 UnderlinePaintInput
	steps                 []UnderlinePaintStep
	tail_native_record_id u64
	failure               ?string
}

pub struct ShapingSample implements IClone {
pub mut:
	text      string
	font_size f32
	runs      []TextRun
	line      ShapedLine
}

pub struct ShapeRequest implements IClone {
pub mut:
	request_id u64
	text       string
	font_size  f32
	runs       []TextRun
}

pub struct UnderlineBoundsSample {
pub mut:
	origin PixelPoint
	width  f32
	style  UnderlineStyle
	bounds Bounds
}

pub struct UnderlineBoundsRequest {
pub mut:
	request_id u64
	origin     PixelPoint
	width      f32
	style      UnderlineStyle
}

pub struct ContrastSample {
pub mut:
	foreground Color
	background Color
	minimum    f32
	result     Color
}

pub struct ContrastRequest {
pub mut:
	request_id u64
	foreground Color
	background Color
	minimum    f32
}

pub struct NativeTextPaint implements IClone {
pub mut:
	request_id       u64
	kind             string
	native_record_id u64
	origin           PixelPoint
	width            f32
	line_height      f32
	line             ShapedLine
	style            UnderlineStyle
	exclusions       []PixelRange
}

pub struct ChunkRendererSample implements IClone {
pub mut:
	id              u64
	max_width       f32
	available_width ?f32
	line_height     f32
	element         UiElement
	size            PixelSize
}

pub struct TextHost implements IClone {
pub mut:
	shaping_samples           []ShapingSample
	shape_requests            []ShapeRequest
	underline_paint_samples   []UnderlinePaintSample
	underline_paint_requests  []UnderlinePaintRequest
	underline_bounds_samples  []UnderlineBoundsSample
	underline_bounds_requests []UnderlineBoundsRequest
	contrast_samples          []ContrastSample
	contrast_requests         []ContrastRequest
	chunk_renderers           []ChunkRendererSample
	paint_requests            []NativeTextPaint
	paint_pending             map[u64]bool
	incomplete                bool
}

pub struct ColoredPointRange {
pub mut:
	range PointRange
	color Color
}

pub struct DiagnosticSeverityRange {
pub mut:
	range    RowRange
	severity int
}

pub struct PointDiagnostic {
pub mut:
	column    int
	underline UnderlineStyle
	severity  int
}

pub struct DiagnosticUnderline {
pub mut:
	origin   PixelPoint
	width    f32
	style    UnderlineStyle
	bounds   Bounds
	span     PixelRange
	severity int
	is_point bool
}

pub enum LineFragmentKind {
	text
	element
}

pub struct LineFragment implements IClone {
pub mut:
	kind    LineFragmentKind
	line    ShapedLine
	id      u64
	element ?UiElement
	size    PixelSize
	len     int
}

pub enum InvisibleKind {
	tab
	whitespace
}

// Both UTF-8 byte offsets are retained. Tabs are expanded to spaces by the
// display map; Unicode whitespace can occupy more than one byte.
pub struct Invisible {
pub mut:
	kind              InvisibleKind
	line_start_offset int
	line_end_offset   int
}

pub struct LineWithInvisibles implements IClone {
pub mut:
	fragments                            []LineFragment
	invisibles                           []Invisible
	diagnostic_underline_severity_ranges []DiagnosticSeverityRange
	point_diagnostics                    []PointDiagnostic
	len                                  int
	width                                f32
	font_size                            f32
	pending                              bool
}

pub enum ChunkReplacementKind {
	none
	renderer
	text
}

pub struct HighlightedChunk implements IClone {
pub mut:
	text                          string
	style                         ?EditorTextStyle
	diagnostic_underline_severity ?int
	is_tab                        bool
	is_inlay                      bool
	replacement                   ChunkReplacementKind
	replacement_text              string
	renderer_id                   u64
	constrain_width               bool
}

pub struct LineBuildInput implements IClone {
pub mut:
	style EditorTextStyle
	// crates/editor/src/editor.rs at the pinned revision defines MAX_LINE_LEN.
	max_line_len                  int  = 1024
	max_line_count                int  = 1
	full_mode                     bool = true
	text_width                    f32
	soft_wrapped_rows             []bool
	missing_rows_are_soft_wrapped bool
	bg_segments_per_row           [][]ColoredPointRange
	minimum_contrast              f32
}

pub enum WhitespaceSetting {
	none
	all
	selection
	trailing
	boundary
}

pub struct TextPaintSelection {
pub mut:
	range    PointRange
	color    Color
	is_local bool
}

pub struct InlayCommandHitSample {
pub mut:
	glyph    ?DisplayPoint
	contains bool
}

pub struct TextPaintInput implements IClone {
pub mut:
	bounds                          Bounds
	content_origin                  PixelPoint
	scroll_position                 ScrollPoint
	scroll_pixel_position           ScrollPoint
	line_height                     f32
	em_advance                      f32
	underline_offset                f32
	text_align                      TextAlign
	content_width                   f32
	visible_rows                    RowRange
	lines                           []LineWithInvisibles
	line_elements                   []UiElement
	highlighted_ranges              []ColoredPointRange
	selections                      []TextPaintSelection
	redacted_ranges                 []PointRange
	tab_invisible                   ShapedLine
	space_invisible                 ShapedLine
	whitespace_setting              WhitespaceSetting
	rounded_selection               bool
	drag_ready                      bool
	drag_elapsed_ms                 i64
	drag_delay_ms                   i64
	dragging                        bool
	hovered_links                   bool
	modifiers_modified              bool
	hovered_inlay_command_available bool
	hovered_inlay_command_hits      []InlayCommandHitSample
	crease_trailers                 []UiElement
}

pub struct TextLayoutInput implements IClone {
pub mut:
	rows                    RowRange
	build                   LineBuildInput
	chunks                  []HighlightedChunk
	empty                   bool
	placeholder             ?string
	placeholder_color       Color
	semantic_tokens_enabled bool
	use_tree_sitter         bool
	diagnostics_visible     bool
}

pub struct InlineDiagnostic implements IClone {
pub mut:
	point      DisplayPoint
	start      DisplayPoint
	severity   int
	group_id   u64
	is_primary bool
	message    string
}

pub struct InlineDiagnosticInput implements IClone {
pub mut:
	enabled                        bool
	max_severity                   ?int
	active_group                   ?u64
	diagnostics                    []InlineDiagnostic
	blocked_rows                   []int
	rows                           RowRange
	lines                          []LineWithInvisibles
	trailer_bounds                 map[int]Bounds
	content_origin                 PixelPoint
	scroll_position                ScrollPoint
	scroll_pixel_position          ScrollPoint
	edit_prediction_popover_origin ?PixelPoint
	line_height                    f32
	em_width                       f32
	padding_columns                f32
	minimum_column_width           f32
	font_id                        int
	severity_colors                map[int]Color
}

pub struct DiagnosticInfo implements IClone {
pub mut:
	id             u64
	severity       int
	message        string
	underline      ?UnderlineStyle
	is_unnecessary bool
}

pub struct DiagnosticEntry implements IClone {
pub mut:
	start_offset        int
	end_offset          int
	biased_right_offset int
	diagnostic          DiagnosticInfo
}

pub struct DiagnosticAnchorPoint {
pub mut:
	offset int
	point  DisplayPoint
}

pub struct DiagnosticExcerpt implements IClone {
pub mut:
	buffer_id            u64
	buffer_available     bool = true
	start_offset         int
	end_offset           int
	context_start_offset int
	context_end_offset   int
	anchor_points        []DiagnosticAnchorPoint
}

pub struct DiagnosticBufferRange implements IClone {
pub mut:
	excerpt DiagnosticExcerpt
	entries []DiagnosticEntry
}

pub struct DeletedDiagnosticRange implements IClone {
pub mut:
	anchor_available      bool
	live_anchor_available bool
	excerpt_available     bool
	live_offset           int
	excerpt               DiagnosticExcerpt
	entries               []DiagnosticEntry
}

pub struct PointDiagnosticSnapshot implements IClone {
pub mut:
	buffer_ranges  []DiagnosticBufferRange
	deleted_ranges []DeletedDiagnosticRange
}

pub struct LocatedDiagnostic implements IClone {
pub mut:
	point      DisplayPoint
	diagnostic DiagnosticInfo
}

pub struct DiagnosticProjection {
pub mut:
	point           DisplayPoint
	diagnostic_id   u64
	display_point   DisplayPoint
	intersects_fold bool
	underline       ?UnderlineStyle
}

pub struct PointDiagnosticsInput implements IClone {
pub mut:
	enabled      bool
	visible_rows RowRange
	query_range  PointRange
	snapshot     PointDiagnosticSnapshot
	projections  []DiagnosticProjection
}
