// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed terminal_element.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module terminalelement

import sync.arc

pub struct Hsla implements Copy {
pub mut:
	h f32
	s f32
	l f32
	a f32
}

pub struct Point implements Copy {
pub mut:
	x f32
	y f32
}

pub struct Size implements Copy {
pub mut:
	width  f32
	height f32
}

pub struct Bounds implements Copy {
pub mut:
	origin Point
	size   Size
}

pub struct GridPoint implements Copy {
pub:
	line   int
	column u64
}

pub struct GridRange implements Copy {
pub:
	start GridPoint
	end   GridPoint
}

pub struct DisplayCursor implements Copy {
pub:
	line int
	col  u64
}

pub struct LayoutPoint implements Copy {
pub:
	line   int
	column int
}

pub struct TerminalBounds implements Copy {
pub:
	line_height f32
	cell_width  f32
	bounds      Bounds
}

pub enum ColorKind {
	named
	rgb
	indexed
}

pub enum NamedColor {
	black
	red
	green
	yellow
	blue
	magenta
	cyan
	white
	bright_black
	bright_red
	bright_green
	bright_yellow
	bright_blue
	bright_magenta
	bright_cyan
	bright_white
	foreground
	background
	cursor
	dim_black
	dim_red
	dim_green
	dim_yellow
	dim_blue
	dim_magenta
	dim_cyan
	dim_white
	bright_foreground
	dim_foreground
}

pub struct Color implements Copy {
pub:
	kind  ColorKind
	named NamedColor
	r     u8
	g     u8
	b     u8
	index u8
}

pub struct Theme implements Copy {
pub:
	black             Hsla
	red               Hsla
	green             Hsla
	yellow            Hsla
	blue              Hsla
	magenta           Hsla
	cyan              Hsla
	white             Hsla
	bright_black      Hsla
	bright_red        Hsla
	bright_green      Hsla
	bright_yellow     Hsla
	bright_blue       Hsla
	bright_magenta    Hsla
	bright_cyan       Hsla
	bright_white      Hsla
	dim_black         Hsla
	dim_red           Hsla
	dim_green         Hsla
	dim_yellow        Hsla
	dim_blue          Hsla
	dim_magenta       Hsla
	dim_cyan          Hsla
	dim_white         Hsla
	foreground        Hsla
	ansi_background   Hsla
	background        Hsla
	bright_foreground Hsla
	dim_foreground    Hsla
	cursor            Hsla
	selection         Hsla
	search_match      Hsla
	link_hover        Hsla
}

pub struct Decoration implements Copy {
pub:
	color     ?Hsla
	thickness f32
	wavy      bool
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub struct FontFeature implements IClone {
pub:
	tag   string
	value u32
}

pub struct Font implements IClone {
pub mut:
	family        string
	fallbacks     []string
	has_fallbacks bool
	features      []FontFeature
	weight        f32 = 400
	style         FontStyle
}

pub enum LengthKind {
	pixels
	rems
}

pub struct AbsoluteLength implements Copy {
pub:
	kind  LengthKind
	value f32
}

pub struct TextRun implements IClone {
pub mut:
	len           u64
	font          Font
	color         Hsla
	background    ?Hsla
	underline     ?Decoration
	strikethrough ?Decoration
}

pub struct TextStyle implements IClone {
pub mut:
	font          Font
	font_size     AbsoluteLength
	line_height   f32
	background    ?Hsla
	color         Hsla
	underline     ?Decoration
	strikethrough ?Decoration
}

pub struct HighlightStyle implements Copy {
pub:
	color         ?Hsla
	underline     ?Decoration
	font_weight   ?f32
	font_style    ?FontStyle
	background    ?Hsla
	strikethrough ?Decoration
	fade_out      ?f32
}

pub struct HoverHighlight implements Copy {
pub:
	range GridRange
	style HighlightStyle
}

pub struct Cell implements IClone {
pub:
	character         rune  = ` `
	fg                Color = Color{ named: .foreground }
	bg                Color = Color{ named: .background }
	inverse           bool
	wide_spacer       bool
	dim               bool
	bold              bool
	italic            bool
	underline         bool
	undercurl         bool
	strikeout         bool
	hyperlink_present bool
	zero_width        []rune
}

pub struct IndexedCell implements IClone {
pub:
	point GridPoint
	cell  Cell
}

// The borrowed Rust cell getter is an independent owning snapshot: no nested reference escapes.
pub interface TerminalLayoutCell {
	point() GridPoint
	cell() Cell
}

pub struct BorrowedIndexedCell implements IClone {
pub:
	value IndexedCell
}

pub struct Cells implements Owned {
pub mut:
	values []IndexedCell
}

pub struct BatchedTextRun implements IClone {
pub mut:
	start_point LayoutPoint
	text        string
	cell_count  u64
	style       TextRun
	font_size   AbsoluteLength
}

pub struct BlockElementLayoutRect implements Copy {
pub:
	point       LayoutPoint
	num_columns u64
	num_lines   u64
	color       Hsla
}

pub struct LayoutRect implements Copy {
pub:
	point     LayoutPoint
	num_cells u64
	color     Hsla
}

pub struct BackgroundRegion implements Copy {
pub mut:
	start_line int
	end_line   int
	start_col  int
	end_col    int
	color      Hsla
}

pub struct Regions implements Owned {
pub mut:
	values []BackgroundRegion
}

pub struct GridLayout implements Owned {
pub mut:
	text_runs   []BatchedTextRun
	block_rects []BlockElementLayoutRect
	rects       []LayoutRect
}

pub struct ContrastEntry implements Copy {
	fg    Hsla
	bg    Hsla
	value Hsla
}

pub struct ContrastCache implements Owned {
mut:
	values []ContrastEntry
}

pub struct Native implements IClone, Drop {
pub:
	id   u64
	core arc.Arc[NativeCore]
}

struct NativeCore implements Drop {
	id      u64
	release fn (u64) = missing_release
mut:
	state shared NativeParents
}

struct NativeParents {
mut:
	keepers []Native
}

pub struct WeakNative implements IClone, Drop {
pub:
	id   u64
	core arc.Weak[NativeCore]
}

pub struct Natives implements Owned {
pub mut:
	values []Native
}

pub enum TerminalMode {
	standalone
	embedded
}

pub enum ContentKind {
	scrollable
	inline
}

pub struct ContentMode implements Copy {
pub:
	kind            ContentKind
	displayed_lines u64
	total_lines     u64
}

pub enum MouseInputMode {
	terminal
	local_selection
}

pub enum CursorShape {
	hidden
	block
	underline
	bar
	hollow_block
}

pub enum PaintedCursorShape {
	block
	underline
	bar
	hollow
}

pub struct Cursor implements Copy {
pub:
	point GridPoint
	shape CursorShape
}

pub struct HoverWord implements Copy {
pub:
	id         u64
	word_match GridRange
}

pub struct TerminalSnapshot implements IClone {
pub mut:
	cells               []IndexedCell
	display_offset      u64
	cursor              Cursor
	cursor_char         rune = ` `
	selection           ?GridRange
	search_matches      []GridRange
	last_hovered_word   ?HoverWord
	scrolled_to_top     bool
	scrolled_to_bottom  bool
	bottom_row_occupied bool
	alt_screen          bool
	mouse_mode          bool
	selection_started   bool
}

pub struct RegisteredHover implements IClone {
pub:
	id      u64
	tooltip string
}

pub struct ViewSnapshot implements IClone {
pub mut:
	mode             TerminalMode
	content_mode     ContentMode
	mouse_input_mode MouseInputMode
	scroll_top       f32
	read_only        bool
	marked_text      []string
	marked_range     ?Utf16Range
	hovers           []RegisteredHover
	focused          bool
	terminal_bounds  TerminalBounds
}

pub struct Settings implements IClone {
pub mut:
	buffer_font_size       f32 = 14
	buffer_font            Font
	terminal_families      []string
	terminal_fallbacks     []string
	has_terminal_fallbacks bool
	terminal_features      []FontFeature
	has_terminal_features  bool
	terminal_weight        ?f32
	terminal_font_size     ?f32
	line_height            f32 = 1
	minimum_contrast       f32
	rounded_selection      bool
}

pub struct WindowSnapshot implements IClone {
pub mut:
	text_style         TextStyle
	rem_size           f32 = 16
	scale_factor       f32 = 1
	content_mask       Bounds
	mouse_position     Point
	secondary_modifier bool
	active_drag        bool
	focus_focused      bool
	hitbox_hovered     bool
	hitbox_bounds      Bounds
}

pub struct Snapshot implements IClone {
pub mut:
	terminal       TerminalSnapshot
	view           ViewSnapshot
	settings       Settings
	window         WindowSnapshot
	theme          Theme
	remote_project bool
}

pub enum SnapshotKind {
	terminal
	view
	settings
	window
	theme
	workspace
}

pub struct SnapshotRequest implements Copy {
pub:
	kind   SnapshotKind
	target u64
	focus  u64
	hitbox u64
}

pub enum Operation {
	track_focus
	occlude_mouse
	request_layout
	begin_prepaint
	end_prepaint
	begin_paint
	end_paint
	set_size
	sync_terminal
	focus
	mouse_down
	mouse_drag
	mouse_move
	mouse_up
	notify
	scroll_wheel
	modifiers_changed
	prepaint_element
	paint_element
	paint_quad
	paint_shaped
	paint_cursor
	paint_highlight
	begin_mask
	end_mask
	begin_rem
	end_rem
	cursor_pointer
	cursor_ibeam
	clear_marked
	commit_text
	set_marked
	invalidate_coordinates
	telemetry_edit
	log_grid
	log_paint
	log_error
	font_advance
	adjusted_font_size
}

pub struct FloatRange implements Copy {
pub:
	start f32
	end   f32
}

pub struct Command implements IClone {
pub:
	op                Operation
	target            u64
	other             u64
	third             u64
	text              string
	font              Font
	bounds            Bounds
	position          Point
	dimensions        TerminalBounds
	color             Hsla
	line_height       f32
	width             f32
	height            f32
	value             f32
	optional_value    ?f32
	boolean           bool
	relative_height   bool
	mouse             MouseEvent
	mouse_mode        MouseInputMode
	cursor_shape      PaintedCursorShape
	lines             []FloatRange
	count_a           u64
	count_b           u64
	count_c           u64
	count_d           u64
	count_e           u64
	duration_ns       i64
	total_duration_ns i64
	global_id         ?u64
	inspector_id      ?u64
}

pub struct Reply implements Copy {
pub:
	id      u64
	value   f32
	boolean bool
}

pub enum ResourceKind {
	interactivity
	hitbox
	tooltip
	block_wrapper
}

pub struct CreateRequest implements IClone {
pub:
	kind       ResourceKind
	target     u64
	text       string
	child      u64
	bounds     Bounds
	dimensions TerminalBounds
}

pub struct ShapeRequest implements IClone {
pub:
	text       string
	font_size  f32
	style      TextRun
	cell_width ?f32
}

pub struct ShapedLine implements IClone {
pub:
	owner Native
	width f32
}

pub enum DebugKind {
	string
	f32
	absolute_length
	font
	text_run
	hsla
}

pub struct DebugRequest implements IClone {
pub:
	kind   DebugKind
	text   string
	value  f32
	length AbsoluteLength
	font   Font
	style  TextRun
	color  Hsla
}

pub struct Host implements IClone {
pub:
	owner      Native
	snapshot   fn (u64, SnapshotRequest) !Snapshot   = missing_snapshot
	call       fn (u64, &Command) !Reply             = missing_call
	create     fn (u64, &CreateRequest) !Native      = missing_create
	shape      fn (u64, &ShapeRequest) !ShapedLine   = missing_shape
	contrast   fn (u64, Hsla, Hsla, f32) !Hsla       = missing_contrast
	palette    fn (u64, Color, Theme) !Hsla          = missing_palette
	bind       fn (u64, Callback) !                  = missing_bind
	bind_input fn (u64, u64, TerminalInputHandler) ! = missing_bind_input
	debug      fn (u64, &DebugRequest) !string       = missing_debug
}

pub struct Interactivity implements IClone {
pub mut:
	owner         Native
	tracked_focus Native
	element_id    []Native
	occlude_mouse bool
}

pub struct BlockProperties implements IClone {
pub:
	owner  Native
	height u8
	render fn (u64, u64, TerminalBounds) !Native = missing_render
}

pub struct TerminalElement implements Owned {
pub mut:
	terminal           Native
	terminal_view      Native
	workspace          WeakNative
	focus              Native
	focused            bool
	cursor_visible     bool
	interactivity      Interactivity
	mode               TerminalMode
	block_below_cursor []BlockProperties
	host               Host
}

pub struct CursorLayout implements IClone {
pub:
	shape  PaintedCursorShape
	bounds Bounds
	color  Hsla
	text   []ShapedLine
}

pub struct ColoredRange implements Copy {
pub:
	range GridRange
	color Hsla
}

pub struct LayoutState implements Owned {
pub mut:
	hitbox                      Native
	batched_text_runs           []BatchedTextRun
	block_element_rects         []BlockElementLayoutRect
	rects                       []LayoutRect
	relative_highlighted_ranges []ColoredRange
	cursor                      []CursorLayout
	ime_cursor_bounds           ?Bounds
	background_color            Hsla
	dimensions                  TerminalBounds
	display_offset              u64
	hyperlink_tooltip           []Native
	block_below_cursor_element  []Native
	base_text_style             TextStyle
	content_mode                ContentMode
}

pub enum MouseButton {
	left
	middle
	right
	navigate_back
	navigate_forward
}

pub struct Modifiers implements Copy {
pub:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub enum TouchPhase {
	moved
	started
	ended
	cancelled
}

pub enum ScrollSource {
	pointer
	touch
}

pub enum ScrollDeltaKind {
	lines
	pixels
}

pub enum Phase {
	capture
	bubble
}

pub struct MouseEvent implements Copy {
pub mut:
	position           Point
	button             MouseButton
	pressed_button     ?MouseButton
	phase              Phase = .bubble
	secondary_modifier bool
	delta              Point
	click_count        u64
	modifiers          Modifiers
	first_mouse        bool
	capslock           bool
	touch_phase        TouchPhase
	scroll_source      ScrollSource
	delta_kind         ScrollDeltaKind
}

pub enum CallbackKind {
	left_down
	mouse_move
	mouse_up
	other_down
	scroll
	modifiers
}

pub struct Callback implements IClone {
pub:
	kind          CallbackKind
	button        MouseButton
	host          Host
	terminal      []Native
	view          []Native
	focus         []Native
	hitbox        []Native
	weak_view     []WeakNative
	hitbox_bounds Bounds
	mouse_mode    MouseInputMode
}

pub struct Utf16Range implements Copy {
pub:
	start u64
	end   u64
}

pub struct Utf16Selection implements Copy {
pub:
	range    Utf16Range
	reversed bool
}

pub struct TerminalInputHandler implements IClone {
pub:
	terminal_view Native
	workspace     WeakNative
	cursor_bounds ?Bounds
	host          Host
}

pub struct Texts implements Owned {
pub mut:
	values []string
}

pub struct HighlightLines implements Owned {
pub:
	present bool
	start_y f32
	lines   []FloatRange
}

pub struct BlockRect implements Copy {
pub:
	column int
	line   int
	width  int
	height int
}
