// SPDX-License-Identifier: Apache-2.0
module gpuistyle

import math
import sync.arc
import modules.gpui.gpuiscene
import modules.gpui.gpuitaffy

pub type Point = gpuiscene.Point
pub type Size = gpuiscene.Size
pub type Bounds = gpuiscene.Bounds
pub type Hsla = gpuiscene.Hsla
pub type ContentMask = gpuiscene.ContentMask
pub type BorderStyle = gpuiscene.BorderStyle

pub struct GridLocation {
pub mut:
	row    gpuitaffy.GridLine
	column gpuitaffy.GridLine
}

pub type IndexRange = gpuiscene.IndexRange

pub struct TextStorage {
	text string
}

pub struct SharedString {
	storage arc.Arc[TextStorage]
}

pub fn shared_string(value string) SharedString { return SharedString{arc.new(TextStorage{value})} }

pub fn (value &SharedString) clone() SharedString { return SharedString{value.storage.clone()} }

pub fn (value &'a SharedString) text['a]() &'a string { return &value.storage.get().text }

pub fn (value &SharedString) len() int { return value.storage.get().text.len }

pub fn (value &SharedString) str() string { return value.storage.get().text.clone() }

pub enum LengthKind {
	pixels
	rems
	fraction
	auto
}

pub struct Length {
pub:
	kind  LengthKind
	value f32
}

pub fn pixels(value f32) Length { return Length{.pixels, value} }

pub fn rems(value f32) Length { return Length{.rems, value} }

pub fn fraction(value f32) Length { return Length{.fraction, value} }

pub fn auto_length() Length { return Length{ kind: .auto } }

pub fn (length Length) to_pixels(base f32, rem_size f32) f32 {
	return match length.kind {
		.pixels { length.value }
		.rems { length.value * rem_size }
		.fraction { length.value * base }
		.auto { 0 }
	}
}

pub struct LengthEdges {
pub:
	top    Length
	right  Length
	bottom Length
	left   Length
}

pub struct LengthSize {
pub:
	width  Length
	height Length
}

pub struct LengthCorners {
pub:
	top_left     Length
	top_right    Length
	bottom_right Length
	bottom_left  Length
}

pub fn (edges LengthEdges) to_pixels(rem_size f32) gpuiscene.Edges {
	return gpuiscene.Edges{edges.top.to_pixels(0, rem_size), edges.right.to_pixels(0, rem_size), edges.bottom.to_pixels(0, rem_size), edges.left.to_pixels(0, rem_size)}
}

pub fn (corners LengthCorners) clamped(size Size, rem_size f32) gpuiscene.Corners {
	a := corners.top_left.to_pixels(0, rem_size)
	b := corners.top_right.to_pixels(0, rem_size)
	c := corners.bottom_right.to_pixels(0, rem_size)
	d := corners.bottom_left.to_pixels(0, rem_size)
	mut factor := f32(1)
	for value in [if a + b > 0 { size.width / (a + b) } else { f32(1) },
		if d + c > 0 { size.width / (d + c) } else { f32(1) }, if a + d > 0 {
			size.height / (a + d)
		} else {
			f32(1)
		}, if b + c > 0 { size.height / (b + c) } else { f32(1) }] {
		factor = f32(math.min(factor, value))
	}
	return gpuiscene.Corners{a * factor, b * factor, c * factor, d * factor}
}

pub struct Rgba {
pub:
	r f32
	g f32
	b f32
	a f32
}

pub fn rgba_to_hsla(color Rgba) Hsla {
	maximum := f32(math.max(color.r, math.max(color.g, color.b)))
	minimum := f32(math.min(color.r, math.min(color.g, color.b)))
	lightness := (maximum + minimum) / 2
	if maximum == minimum { return Hsla{ h: 0, s: 0, l: lightness, a: color.a } }
	delta := maximum - minimum
	saturation := if lightness > 0.5 {
		delta / (2 - maximum - minimum)
	} else {
		delta / (maximum + minimum)
	}
	mut hue := if maximum == color.r {
		(color.g - color.b) / delta + if color.g < color.b { f32(6) } else { f32(0) }
	} else if maximum == color.g {
		(color.b - color.r) / delta + 2
	} else {
		(color.r - color.g) / delta + 4
	}
	hue /= 6
	return Hsla{hue, saturation, lightness, color.a}
}

fn hue_channel(p f32, q f32, t f32) f32 {
	v := if t < 0 {
		t + 1
	} else if t > 1 {
		t - 1
	} else {
		t
	}
	if v < 1.0 / 6 { return p + (q - p) * 6 * v }
	if v < 0.5 { return q }
	if v < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - v) * 6 }
	return p
}

pub fn hsla_to_rgba(color Hsla) Rgba {
	if color.s == 0 { return Rgba{color.l, color.l, color.l, color.a} }
	q := if color.l < 0.5 { color.l * (1 + color.s) } else { color.l + color.s - color.l * color.s }
	p := 2 * color.l - q
	return Rgba{hue_channel(p, q, color.h + 1.0 / 3), hue_channel(p, q, color.h), hue_channel(p, q, color.h - 1.0 / 3), color.a}
}

pub fn blend_color(destination Hsla, source Hsla) Hsla {
	if source.a == 0 { return destination }
	if source.a == 1 { return source }
	d := hsla_to_rgba(destination)
	s := hsla_to_rgba(source)
	alpha := s.a + d.a * (1 - s.a)
	if alpha == 0 { return Hsla{} }
	return rgba_to_hsla(Rgba{(s.r * s.a + d.r * d.a * (1 - s.a)) / alpha, (s.g * s.a + d.g * d.a * (1 - s.a)) / alpha, (s.b * s.a + d.b * d.a * (1 - s.a)) / alpha, alpha})
}

pub enum BackgroundTag {
	solid
	pattern_slash
	checkerboard
	linear_gradient
}

pub struct ColorStop {
pub:
	color    Hsla
	position f32
}

pub struct Background {
pub:
	tag         BackgroundTag
	solid       Hsla
	colors      [2]ColorStop
	color_count int
}

pub fn solid_background(color Hsla) Background { return Background{ solid: color } }

pub fn (background Background) is_transparent() bool {
	if background.tag == .linear_gradient {
		for i in 0 .. background.color_count {
			if background.colors[i].color.a != 0 { return false }
		}
		return true
	}
	return background.solid.a == 0
}

pub struct Fill {
pub:
	background Background
}

pub fn (fill Fill) color() ?Background { return fill.background }

pub fn default_fill() Fill { return Fill{} }

pub fn fill_from_hsla(color Hsla) Fill { return Fill{solid_background(color)} }

pub fn fill_from_rgba(color Rgba) Fill { return fill_from_hsla(rgba_to_hsla(color)) }

pub fn fill_from_background(background Background) Fill { return Fill{background} }

pub enum ObjectFit {
	fill
	contain
	cover
	scale_down
	none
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

pub enum Visibility {
	visible
	hidden
}

pub enum WhiteSpace {
	normal
	nowrap
}

pub enum TextOverflowKind {
	truncate
	truncate_start
	truncate_middle
}

pub struct TextOverflow {
pub:
	kind TextOverflowKind
	text SharedString
}

pub fn (overflow &TextOverflow) clone() TextOverflow {
	return TextOverflow{overflow.kind, overflow.text.clone()}
}

pub enum TextAlign {
	left
	center
	right
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub struct FontFeature {
pub:
	tag   string
	value u32
}

pub struct Font {
pub:
	family        SharedString
	features      []FontFeature
	fallbacks     []SharedString
	has_fallbacks bool
	weight        int = 400
	style         FontStyle
}

pub fn (font &Font) clone() Font {
	mut features := []FontFeature{}
	for feature in font.features { features << FontFeature{feature.tag.clone(), feature.value} }
	mut fallbacks := []SharedString{}
	for fallback in font.fallbacks { fallbacks << fallback.clone() }
	return Font{ family: font.family.clone(), features: features, fallbacks: fallbacks, has_fallbacks: font.has_fallbacks, weight: font.weight, style: font.style }
}

pub struct UnderlineStyle {
pub:
	thickness f32
	color     ?Hsla
	wavy      bool
}

pub struct StrikethroughStyle {
pub:
	thickness f32
	color     ?Hsla
}

pub struct TextRun {
pub mut:
	len int
pub:
	font             Font
	color            Hsla
	background_color ?Hsla
	underline        ?UnderlineStyle
	strikethrough    ?StrikethroughStyle
}

pub fn (run &TextRun) clone() TextRun {
	return TextRun{ len: run.len, font: run.font.clone(), color: run.color, background_color: run.background_color, underline: run.underline, strikethrough: run.strikethrough }
}

pub struct TextStyle {
pub mut:
	color              Hsla = Hsla{ a: 1 }
	font_family        SharedString
	font_features      []FontFeature
	font_fallbacks     []SharedString
	has_font_fallbacks bool
	font_size          Length = Length{ kind: .rems, value: 1 }
	line_height        Length = Length{ kind: .fraction, value: 1.61803398875 }
	font_weight        int    = 400
	font_style         FontStyle
	background_color   ?Hsla
	underline          ?UnderlineStyle
	strikethrough      ?StrikethroughStyle
	white_space        WhiteSpace
	text_overflow      []TextOverflow
	text_align         TextAlign
	line_clamp         ?int
}

pub fn default_text_style() TextStyle {
	return TextStyle{ font_family: shared_string('.SystemUIFont'.to_owned()) }
}

pub fn (style &TextStyle) clone() TextStyle {
	font := style.font()
	return TextStyle{ color: style.color, font_family: font.family, font_features: font.features, font_fallbacks: font.fallbacks, has_font_fallbacks: font.has_fallbacks, font_size: style.font_size, line_height: style.line_height, font_weight: style.font_weight, font_style: style.font_style, background_color: style.background_color, underline: style.underline, strikethrough: style.strikethrough, white_space: style.white_space, text_overflow: clone_text_overflow(&style.text_overflow), text_align: style.text_align, line_clamp: style.line_clamp }
}

pub struct HighlightStyle {
pub:
	color            ?Hsla
	font_weight      ?int
	font_style       ?FontStyle
	background_color ?Hsla
	underline        ?UnderlineStyle
	strikethrough    ?StrikethroughStyle
	fade_out         ?f32
}

pub struct HighlightRange {
pub:
	range IndexRange
	style HighlightStyle
}

pub enum AlignItems {
	start
	end
	flex_start
	flex_end
	center
	baseline
	stretch
}

pub type AlignSelf = AlignItems
pub type JustifyItems = AlignItems
pub type JustifySelf = AlignItems

pub enum AlignContent {
	start
	end
	flex_start
	flex_end
	center
	stretch
	space_between
	space_evenly
	space_around
}

pub type JustifyContent = AlignContent

pub enum Display {
	flex
	block
	grid
	none
}

pub enum FlexWrap {
	no_wrap
	wrap
	wrap_reverse
}

pub enum FlexDirection {
	row
	column
	row_reverse
	column_reverse
}

pub enum Overflow {
	visible
	clip
	hidden
	scroll
}

pub enum Position {
	relative
	absolute
}

pub struct OverflowAxes {
pub:
	x Overflow
	y Overflow
}

pub struct BoxShadow {
pub mut:
	color         Hsla
	offset        Point
	blur_radius   f32
	spread_radius f32
	inset         bool
}

pub fn new_box_shadow(offset_x f32, offset_y f32, color Hsla) BoxShadow {
	return BoxShadow{ color: color, offset: Point{offset_x, offset_y} }
}

pub fn (shadow BoxShadow) with_blur_radius(radius f32) BoxShadow {
	return BoxShadow{ ...shadow, blur_radius: radius }
}

pub fn (shadow BoxShadow) with_spread_radius(radius f32) BoxShadow {
	return BoxShadow{ ...shadow, spread_radius: radius }
}

pub fn (shadow BoxShadow) with_inset() BoxShadow { return BoxShadow{ ...shadow, inset: true } }

// Refineable derives are represented with optional fields; nested refinements
// borrow the containing style and do not create another owner.
pub struct TextStyleRefinement {
pub mut:
	color            ?Hsla
	font_family      []SharedString
	font_features    [][]FontFeature
	font_fallbacks   [][]SharedString
	font_size        ?Length
	line_height      ?Length
	font_weight      ?int
	font_style       ?FontStyle
	background_color ?Hsla
	underline        ?UnderlineStyle
	strikethrough    ?StrikethroughStyle
	white_space      ?WhiteSpace
	text_overflow    []TextOverflow
	text_align       ?TextAlign
	line_clamp       ?int
}

pub fn (text &TextStyleRefinement) is_some() bool {
	return text.color != none || text.font_family.len > 0 || text.font_features.len > 0 || text.font_fallbacks.len > 0 || text.font_size != none || text.line_height != none || text.font_weight != none || text.font_style != none || text.background_color != none || text.underline != none || text.strikethrough != none || text.white_space != none || text.text_overflow.len > 0 || text.text_align != none || text.line_clamp != none
}

pub struct Style implements Drop {
pub mut:
	display                 Display = .block
	visibility              Visibility
	overflow                OverflowAxes
	scrollbar_width         Length
	allow_concurrent_scroll bool
	restrict_scroll_to_axis bool
	position                Position
	inset                   LengthEdges = LengthEdges{auto_length(), auto_length(), auto_length(), auto_length()}
	size                    LengthSize  = LengthSize{auto_length(), auto_length()}
	min_size                LengthSize  = LengthSize{auto_length(), auto_length()}
	max_size                LengthSize  = LengthSize{auto_length(), auto_length()}
	aspect_ratio            ?f32
	margin                  LengthEdges
	padding                 LengthEdges
	border_widths           LengthEdges
	align_items             ?AlignItems
	align_self              ?AlignSelf
	align_content           ?AlignContent
	justify_content         ?JustifyContent
	gap                     LengthSize
	flex_direction          FlexDirection
	flex_wrap               FlexWrap
	flex_basis              Length = auto_length()
	flex_grow               f32
	flex_shrink             f32 = 1
	background              ?Fill
	border_color            ?Hsla
	border_style            BorderStyle
	corner_radii            LengthCorners
	box_shadow              []BoxShadow
	text                    TextStyleRefinement
	mouse_cursor            ?string
	opacity                 ?f32
	grid_rows               ?GridTemplate
	grid_cols               ?GridTemplate
	grid_location           ?GridLocation
	debug                   bool
	debug_below             bool
}

pub fn default_style() Style { return Style{} }

pub struct StyleRefinement {
pub mut:
	display                 ?Display
	visibility              ?Visibility
	overflow                ?OverflowAxes
	scrollbar_width         ?Length
	allow_concurrent_scroll ?bool
	restrict_scroll_to_axis ?bool
	position                ?Position
	inset                   ?LengthEdges
	size                    ?LengthSize
	min_size                ?LengthSize
	max_size                ?LengthSize
	aspect_ratio            ?f32
	margin                  ?LengthEdges
	padding                 ?LengthEdges
	border_widths           ?LengthEdges
	align_items             ?AlignItems
	align_self              ?AlignSelf
	align_content           ?AlignContent
	justify_content         ?JustifyContent
	gap                     ?LengthSize
	flex_direction          ?FlexDirection
	flex_wrap               ?FlexWrap
	flex_basis              ?Length
	flex_grow               ?f32
	flex_shrink             ?f32
	background              ?Fill
	border_color            ?Hsla
	border_style            ?BorderStyle
	corner_radii            ?LengthCorners
	box_shadow              ?[]BoxShadow
	text                    TextStyleRefinement
	mouse_cursor            ?string
	opacity                 ?f32
	grid_rows               ?GridTemplate
	grid_cols               ?GridTemplate
	grid_location           []GridLocation
	debug                   ?bool
	debug_below             ?bool
}

pub fn (mut value StyleRefinement) style() &StyleRefinement { return value }

pub fn (mut value StyleRefinement) grid_location_mut() &GridLocation {
	if value.grid_location.len == 0 { value.grid_location << GridLocation{} }
	return &value.grid_location[0]
}

fn clone_text_overflow(values &[]TextOverflow) []TextOverflow {
	mut result := []TextOverflow{}
	for i in 0 .. values.len { result << values[i].clone() }
	return result
}

@[markused]
pub fn (mut style Style) drop() {
 drop_owned(style.box_shadow)
 drop_owned(style.text)
 drop_owned(style.mouse_cursor)
}
