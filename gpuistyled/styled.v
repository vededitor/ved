// Translated from crates/gpui/src/styled.rs, top800 rank 425.
// Source revision: 1ee5d079e0c70319134f3579db345be210b808bb.
module gpuistyled

// Typed adapters for sibling GPUI style values. Length keeps its unit instead of
// collapsing rems, relative lengths, pixels, and auto into one numeric value.
pub enum LengthUnit {
	pixels
	rems
	relative
	auto
}

pub struct Length {
pub:
	unit  LengthUnit
	value f32
}

pub fn px(value f32) Length { return Length{ unit: .pixels, value: value } }

pub fn rems(value f32) Length { return Length{ unit: .rems, value: value } }

pub fn relative(value f32) Length { return Length{ unit: .relative, value: value } }

pub enum Display {
	block
	flex
	grid
	none
}

pub enum WhiteSpace {
	normal
	nowrap
}

pub enum FlexDirection {
	column
	column_reverse
	row
	row_reverse
}

pub enum FlexWrap {
	wrap
	wrap_reverse
	no_wrap
}

pub enum AlignItems {
	flex_start
	flex_end
	center
	baseline
	stretch
}

pub enum AlignSelf {
	start
	end
	flex_start
	flex_end
	center
	baseline
	stretch
}

pub enum AlignContent {
	center
	flex_start
	flex_end
	space_between
	space_around
	space_evenly
	stretch
}

pub enum JustifyContent {
	start
	end
	center
	space_between
	space_around
	space_evenly
}

pub enum BorderStyle {
	solid
	dashed
}

pub enum TextAlign {
	left
	center
	right
}

pub enum FontStyle {
	normal
	italic
}

pub enum Overflow {
	visible
	hidden
	scroll
}

pub enum TruncatePosition {
	end
	start
	middle
}

pub struct TextOverflow implements IClone {
pub:
	position TruncatePosition
	marker   string
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Fill implements IClone {
pub:
	color    Hsla
	gradient []Hsla
}

pub struct FontFeatures implements IClone {
pub:
	values map[string]int
}

pub struct Font implements IClone {
pub:
	family    string
	features  FontFeatures
	fallbacks ?[]string
	weight    f32 = 400
	style     FontStyle
}

pub struct UnderlineStyle {
pub mut:
	thickness Length
	color     ?Hsla
	wavy      bool
}

pub struct StrikethroughStyle {
pub:
	thickness Length
	color     ?Hsla
}

pub enum GridTemplateMinSize {
	zero
	min_content
	max_content
}

pub struct GridTemplate {
pub:
	repeat   u16
	min_size GridTemplateMinSize
}

pub enum PlacementKind {
	auto
	line
	span
}

pub struct GridPlacement {
pub:
	kind PlacementKind
	line i16
	span u16
}

pub struct GridRange {
pub mut:
	start GridPlacement
	end   GridPlacement
}

pub struct GridLocation {
pub mut:
	column GridRange
	row    GridRange
}

pub struct TextStyleRefinement implements IClone {
pub mut:
	white_space      ?WhiteSpace
	text_overflow    ?TextOverflow
	text_align       ?TextAlign
	line_clamp       ?uint
	color            ?Hsla
	font_weight      ?f32
	background_color ?Hsla
	font_size        ?Length
	font_style       ?FontStyle
	underline        ?UnderlineStyle
	strikethrough    ?StrikethroughStyle
	font_family      ?string
	font_features    ?FontFeatures
	font_fallbacks   ?[]string
	line_height      ?Length
}

pub struct StyleRefinement implements IClone {
pub mut:
	display         ?Display
	scrollbar_width ?Length
	flex_direction  ?FlexDirection
	flex_grow       ?f32
	flex_shrink     ?f32
	flex_basis      ?Length
	flex_wrap       ?FlexWrap
	align_items     ?AlignItems
	align_self      ?AlignSelf
	justify_content ?JustifyContent
	align_content   ?AlignContent
	aspect_ratio    ?f32
	background      ?Fill
	border_style    ?BorderStyle
	text            TextStyleRefinement
	opacity         ?f32
	grid_cols       ?GridTemplate
	grid_rows       ?GridTemplate
	grid_location   ?GridLocation
	overflow_x      ?Overflow
	overflow_y      ?Overflow
	debug           ?bool
	debug_below     ?bool
}

// A trait for elements that can be styled.
// Use this to opt-in to a utility CSS-like styling API.
// gate on rust-analyzer so rust-analyzer never needs to expand this macro, it takes up to 10 seconds to expand due to inefficiencies in rust-analyzers proc-macro srv
// V has no Rust trait default-method expansion: Styled owns the refinement and
// keeps the same consuming fluent interface. Native elements attach the result
// through this typed adapter. Each by-value method moves this builder.
pub struct Styled implements Owned {
pub mut:
	refinement StyleRefinement
}

pub fn new() Styled { return Styled{} }

pub fn from_style(style StyleRefinement) Styled { return Styled{ refinement: style } }

// Sibling overflow_style_methods! adapter used by truncate and line_clamp.
pub fn (self Styled) overflow_hidden() Styled {
	mut result := self
	result.refinement.overflow_x = Overflow.hidden
	result.refinement.overflow_y = Overflow.hidden
	return result
}

pub fn (mut self Styled) style() &StyleRefinement {
	return &self.refinement
}

pub fn (self Styled) block() Styled {
	mut result := self
	result.refinement.display = Display.block
	return result
}

pub fn (self Styled) flex() Styled {
	mut result := self
	result.refinement.display = Display.flex
	return result
}

pub fn (self Styled) grid() Styled {
	mut result := self
	result.refinement.display = Display.grid
	return result
}

pub fn (self Styled) hidden() Styled {
	mut result := self
	result.refinement.display = Display.none
	return result
}

pub fn (self Styled) scrollbar_width(width Length) Styled {
	mut result := self
	result.refinement.scrollbar_width = width
	return result
}

pub fn (self Styled) whitespace_normal() Styled {
	mut result := self
	result.refinement.text.white_space = WhiteSpace.normal
	return result
}

pub fn (self Styled) whitespace_nowrap() Styled {
	mut result := self
	result.refinement.text.white_space = WhiteSpace.nowrap
	return result
}

pub fn (self Styled) text_ellipsis() Styled {
	mut result := self
	result.refinement.text.text_overflow = TextOverflow{ position: .end, marker: '…' }
	return result
}

pub fn (self Styled) text_ellipsis_start() Styled {
	mut result := self
	result.refinement.text.text_overflow = TextOverflow{ position: .start, marker: '…' }
	return result
}

pub fn (self Styled) text_ellipsis_middle() Styled {
	mut result := self
	result.refinement.text.text_overflow = TextOverflow{ position: .middle, marker: '…' }
	return result
}

pub fn (self Styled) text_overflow(overflow TextOverflow) Styled {
	mut result := self
	result.refinement.text.text_overflow = overflow
	return result
}

pub fn (self Styled) text_align(align TextAlign) Styled {
	mut result := self
	result.refinement.text.text_align = align
	return result
}

pub fn (self Styled) text_left() Styled {
	return self.text_align(.left)
}

pub fn (self Styled) text_center() Styled {
	return self.text_align(.center)
}

pub fn (self Styled) text_right() Styled {
	return self.text_align(.right)
}

pub fn (self Styled) truncate() Styled {
	return self.overflow_hidden().whitespace_nowrap().text_ellipsis()
}

pub fn (self Styled) line_clamp(lines uint) Styled {
	mut result := self
	result.refinement.text.line_clamp = lines
	return result.overflow_hidden()
}

pub fn (self Styled) flex_col() Styled {
	mut result := self
	result.refinement.flex_direction = FlexDirection.column
	return result
}

pub fn (self Styled) flex_col_reverse() Styled {
	mut result := self
	result.refinement.flex_direction = FlexDirection.column_reverse
	return result
}

pub fn (self Styled) flex_row() Styled {
	mut result := self
	result.refinement.flex_direction = FlexDirection.row
	return result
}

pub fn (self Styled) flex_row_reverse() Styled {
	mut result := self
	result.refinement.flex_direction = FlexDirection.row_reverse
	return result
}

pub fn (self Styled) flex_1() Styled {
	mut result := self
	result.refinement.flex_grow = 1.0
	result.refinement.flex_shrink = 1.0
	result.refinement.flex_basis = relative(0.0)
	return result
}

pub fn (self Styled) flex_auto() Styled {
	mut result := self
	result.refinement.flex_grow = 1.0
	result.refinement.flex_shrink = 1.0
	result.refinement.flex_basis = Length{ unit: .auto }
	return result
}

pub fn (self Styled) flex_initial() Styled {
	mut result := self
	result.refinement.flex_grow = 0.0
	result.refinement.flex_shrink = 1.0
	result.refinement.flex_basis = Length{ unit: .auto }
	return result
}

pub fn (self Styled) flex_none() Styled {
	mut result := self
	result.refinement.flex_grow = 0.0
	result.refinement.flex_shrink = 0.0
	result.refinement.flex_basis = Length{ unit: .auto }
	return result
}

pub fn (self Styled) flex_basis(basis Length) Styled {
	mut result := self
	result.refinement.flex_basis = basis
	return result
}

pub fn (self Styled) flex_grow(grow f32) Styled {
	mut result := self
	result.refinement.flex_grow = grow
	return result
}

pub fn (self Styled) flex_grow_0() Styled {
	mut result := self
	result.refinement.flex_grow = 0.0
	return result
}

pub fn (self Styled) flex_grow_1() Styled {
	mut result := self
	result.refinement.flex_grow = 1.0
	return result
}

pub fn (self Styled) flex_shrink(shrink f32) Styled {
	mut result := self
	result.refinement.flex_shrink = shrink
	return result
}

pub fn (self Styled) flex_shrink_0() Styled {
	mut result := self
	result.refinement.flex_shrink = 0.0
	return result
}

pub fn (self Styled) flex_shrink_1() Styled {
	mut result := self
	result.refinement.flex_shrink = 1.0
	return result
}

pub fn (self Styled) flex_wrap() Styled {
	mut result := self
	result.refinement.flex_wrap = FlexWrap.wrap
	return result
}

pub fn (self Styled) flex_wrap_reverse() Styled {
	mut result := self
	result.refinement.flex_wrap = FlexWrap.wrap_reverse
	return result
}

pub fn (self Styled) flex_nowrap() Styled {
	mut result := self
	result.refinement.flex_wrap = FlexWrap.no_wrap
	return result
}

pub fn (self Styled) items_start() Styled {
	mut result := self
	result.refinement.align_items = AlignItems.flex_start
	return result
}

pub fn (self Styled) items_end() Styled {
	mut result := self
	result.refinement.align_items = AlignItems.flex_end
	return result
}

pub fn (self Styled) items_center() Styled {
	mut result := self
	result.refinement.align_items = AlignItems.center
	return result
}

pub fn (self Styled) items_baseline() Styled {
	mut result := self
	result.refinement.align_items = AlignItems.baseline
	return result
}

pub fn (self Styled) items_stretch() Styled {
	mut result := self
	result.refinement.align_items = AlignItems.stretch
	return result
}

pub fn (self Styled) self_start() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.start
	return result
}

pub fn (self Styled) self_end() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.end
	return result
}

pub fn (self Styled) self_flex_start() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.flex_start
	return result
}

pub fn (self Styled) self_flex_end() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.flex_end
	return result
}

pub fn (self Styled) self_center() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.center
	return result
}

pub fn (self Styled) self_baseline() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.baseline
	return result
}

pub fn (self Styled) self_stretch() Styled {
	mut result := self
	result.refinement.align_self = AlignSelf.stretch
	return result
}

pub fn (self Styled) justify_start() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.start
	return result
}

pub fn (self Styled) justify_end() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.end
	return result
}

pub fn (self Styled) justify_center() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.center
	return result
}

pub fn (self Styled) justify_between() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.space_between
	return result
}

pub fn (self Styled) justify_around() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.space_around
	return result
}

pub fn (self Styled) justify_evenly() Styled {
	mut result := self
	result.refinement.justify_content = JustifyContent.space_evenly
	return result
}

pub fn (self Styled) content_normal() Styled {
	mut result := self
	result.refinement.align_content = none
	return result
}

pub fn (self Styled) content_center() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.center
	return result
}

pub fn (self Styled) content_start() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.flex_start
	return result
}

pub fn (self Styled) content_end() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.flex_end
	return result
}

pub fn (self Styled) content_between() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.space_between
	return result
}

pub fn (self Styled) content_around() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.space_around
	return result
}

pub fn (self Styled) content_evenly() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.space_evenly
	return result
}

pub fn (self Styled) content_stretch() Styled {
	mut result := self
	result.refinement.align_content = AlignContent.stretch
	return result
}

pub fn (self Styled) aspect_ratio(ratio f32) Styled {
	mut result := self
	result.refinement.aspect_ratio = ratio
	return result
}

pub fn (self Styled) aspect_square() Styled {
	mut result := self
	result.refinement.aspect_ratio = 1.0
	return result
}

pub fn (self Styled) bg(fill Fill) Styled {
	mut result := self
	result.refinement.background = fill
	return result
}

pub fn (self Styled) border_dashed() Styled {
	mut result := self
	result.refinement.border_style = BorderStyle.dashed
	return result
}

pub fn (mut self Styled) text_style() &TextStyleRefinement {
	return &self.refinement.text
}

pub fn (self Styled) text_color(color Hsla) Styled {
	mut result := self
	result.refinement.text.color = color
	return result
}

pub fn (self Styled) font_weight(weight f32) Styled {
	mut result := self
	result.refinement.text.font_weight = weight
	return result
}

pub fn (self Styled) text_bg(bg Hsla) Styled {
	mut result := self
	result.refinement.text.background_color = bg
	return result
}

pub fn (self Styled) text_size(size Length) Styled {
	mut result := self
	result.refinement.text.font_size = size
	return result
}

pub fn (self Styled) text_xs() Styled {
	mut result := self
	result.refinement.text.font_size = rems(0.75)
	return result
}

pub fn (self Styled) text_sm() Styled {
	mut result := self
	result.refinement.text.font_size = rems(0.875)
	return result
}

pub fn (self Styled) text_base() Styled {
	mut result := self
	result.refinement.text.font_size = rems(1.0)
	return result
}

pub fn (self Styled) text_lg() Styled {
	mut result := self
	result.refinement.text.font_size = rems(1.125)
	return result
}

pub fn (self Styled) text_xl() Styled {
	mut result := self
	result.refinement.text.font_size = rems(1.25)
	return result
}

pub fn (self Styled) text_2xl() Styled {
	mut result := self
	result.refinement.text.font_size = rems(1.5)
	return result
}

pub fn (self Styled) text_3xl() Styled {
	mut result := self
	result.refinement.text.font_size = rems(1.875)
	return result
}

pub fn (self Styled) italic() Styled {
	mut result := self
	result.refinement.text.font_style = FontStyle.italic
	return result
}

pub fn (self Styled) not_italic() Styled {
	mut result := self
	result.refinement.text.font_style = FontStyle.normal
	return result
}

pub fn (self Styled) underline() Styled {
	mut result := self
	result.refinement.text.underline = UnderlineStyle{ thickness: px(1) }
	return result
}

pub fn (self Styled) line_through() Styled {
	mut result := self
	result.refinement.text.strikethrough = StrikethroughStyle{ thickness: px(1) }
	return result
}

pub fn (self Styled) text_decoration_none() Styled {
	mut result := self
	result.refinement.text.underline = none
	return result
}

pub fn (self Styled) text_decoration_color(color Hsla) Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.color = color
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_solid() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.wavy = false
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_wavy() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.wavy = true
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_0() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.thickness = px(0)
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_1() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.thickness = px(1)
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_2() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.thickness = px(2)
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_4() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.thickness = px(4)
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) text_decoration_8() Styled {
	mut result := self
	mut decoration := result.refinement.text.underline or { UnderlineStyle{} }
	decoration.thickness = px(8)
	result.refinement.text.underline = decoration
	return result
}

pub fn (self Styled) font_family(family_name string) Styled {
	mut result := self
	result.refinement.text.font_family = family_name
	return result
}

pub fn (self Styled) font_features(features FontFeatures) Styled {
	mut result := self
	result.refinement.text.font_features = features
	return result
}

pub fn (self Styled) font(font Font) Styled {
	mut result := self
	result.refinement.text.font_family = font.family
	result.refinement.text.font_features = font.features
	result.refinement.text.font_weight = font.weight
	result.refinement.text.font_style = font.style
	result.refinement.text.font_fallbacks = font.fallbacks
	return result
}

pub fn (self Styled) line_height(line_height Length) Styled {
	mut result := self
	result.refinement.text.line_height = line_height
	return result
}

pub fn (self Styled) opacity(opacity f32) Styled {
	mut result := self
	result.refinement.opacity = opacity
	return result
}

pub fn (self Styled) grid_cols(cols u16) Styled {
	mut result := self
	result.refinement.grid_cols = GridTemplate{ repeat: cols, min_size: .zero }
	return result
}

pub fn (self Styled) grid_cols_min_content(cols u16) Styled {
	mut result := self
	result.refinement.grid_cols = GridTemplate{ repeat: cols, min_size: .min_content }
	return result
}

pub fn (self Styled) grid_cols_max_content(cols u16) Styled {
	mut result := self
	result.refinement.grid_cols = GridTemplate{ repeat: cols, min_size: .max_content }
	return result
}

pub fn (self Styled) grid_rows(rows u16) Styled {
	mut result := self
	result.refinement.grid_rows = GridTemplate{ repeat: rows, min_size: .zero }
	return result
}

pub fn (self Styled) grid_rows_min_content(rows u16) Styled {
	mut result := self
	result.refinement.grid_rows = GridTemplate{ repeat: rows, min_size: .min_content }
	return result
}

pub fn (self Styled) grid_rows_max_content(rows u16) Styled {
	mut result := self
	result.refinement.grid_rows = GridTemplate{ repeat: rows, min_size: .max_content }
	return result
}

pub fn (self Styled) col_start(start i16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column.start = GridPlacement{ kind: .line, line: start }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) col_start_auto() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column.start = GridPlacement{}
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) col_end(end i16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column.end = GridPlacement{ kind: .line, line: end }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) col_end_auto() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column.end = GridPlacement{}
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) col_span(span u16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column = GridRange{ start: GridPlacement{ kind: .span, span: span }, end: GridPlacement{ kind: .span, span: span } }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) col_span_full() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.column = GridRange{ start: GridPlacement{ kind: .line, line: 1 }, end: GridPlacement{ kind: .line, line: -1 } }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_start(start i16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row.start = GridPlacement{ kind: .line, line: start }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_start_auto() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row.start = GridPlacement{}
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_end(end i16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row.end = GridPlacement{ kind: .line, line: end }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_end_auto() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row.end = GridPlacement{}
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_span(span u16) Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row = GridRange{ start: GridPlacement{ kind: .span, span: span }, end: GridPlacement{ kind: .span, span: span } }
	result.refinement.grid_location = location
	return result
}

pub fn (self Styled) row_span_full() Styled {
	mut result := self
	mut location := result.refinement.grid_location or { GridLocation{} }
	location.row = GridRange{ start: GridPlacement{ kind: .line, line: 1 }, end: GridPlacement{ kind: .line, line: -1 } }
	result.refinement.grid_location = location
	return result
}

// Draws a debug border around this element.
pub fn (self Styled) debug() Styled {
	mut result := self
	result.refinement.debug = true
	return result
}

// Draws a debug border on all conforming elements below this element.
pub fn (self Styled) debug_below() Styled {
	mut result := self
	result.refinement.debug_below = true
	return result
}
