module gpuitextsystem

import math

pub const subpixel_variants_x = u8(4)
pub const subpixel_variants_y = u8(1)
pub const max_reported_missing_glyphs = 1024

pub type FontId = u64
pub type FontFamilyId = u64
pub type GlyphId = u32

pub enum FallbackFontClass {
	proportional
	monospace
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub enum TextRenderingMode {
	platform_default
	grayscale
	subpixel
}

pub type FontWeight = f32

pub const thin = FontWeight(100)
pub const extra_light = FontWeight(200)
pub const light = FontWeight(300)
pub const normal = FontWeight(400)
pub const medium = FontWeight(500)
pub const semibold = FontWeight(600)
pub const bold = FontWeight(700)
pub const extra_bold = FontWeight(800)
pub const black = FontWeight(900)
pub const all_weights = [thin, extra_light, light, normal, medium, semibold, bold, extra_bold,
	black]!

pub fn underline_y_offset(line_height f32, ascent f32, descent f32) f32 {
	return (line_height - ascent - descent) / 2 + ascent + descent * 0.618
}

pub fn new_font_weight(weight f32) FontWeight { return FontWeight(weight) }

pub fn default_font_weight() FontWeight { return normal }

pub fn (weight FontWeight) fmt() string { return '${f32(weight)}' }

pub fn (weight FontWeight) hash() u32 { return math.f32_bits(f32(weight)) }

pub fn font_weight_schema_name() string { return 'FontWeight' }

pub fn font_weight_json_schema() string {
	return '{"type":"number","minimum":100,"maximum":900,"default":400,"description":"Font weight value between 100 (thin) and 900 (black)"}'
}

pub fn (style FontStyle) fmt() string {
	return match style {
		.normal { 'Normal' }
		.italic { 'Italic' }
		.oblique { 'Oblique' }
	}
}

pub struct Font implements IClone {
pub:
	family    string
	features  []string
	fallbacks ?[]string
	weight    FontWeight = normal
	style     FontStyle
}

pub fn font(family string) Font { return Font{ family: family } }

pub fn default_font() Font { return font('.SystemUIFont'.to_owned()) }

pub fn (value Font) bold() Font {
	return Font{ family: value.family, features: value.features, fallbacks: value.fallbacks, weight: bold, style: value.style }
}

pub fn (value Font) italic() Font {
	return Font{ family: value.family, features: value.features, fallbacks: value.fallbacks, weight: value.weight, style: .italic }
}

fn (value &Font) key() string {
	return '${value.family}|${value.features.join(',')}|${value.fallbacks}|${value.weight.hash()}|${int(value.style)}'
}

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Size {
pub:
	width  f32
	height f32
}

pub struct Bounds {
pub:
	origin Point
	size   Size
}

fn (bounds Bounds) scale(factor f32) Bounds {
	return Bounds{Point{bounds.origin.x * factor, bounds.origin.y * factor}, Size{bounds.size.width * factor, bounds.size.height * factor}}
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Decoration {
pub:
	thickness f32
	color     Hsla
	wavy      bool
}

pub struct FontMetrics {
pub:
	units_per_em              u32 = 1000
	ascent_units              f32
	descent_units             f32
	line_gap_units            f32
	underline_position_units  f32
	underline_thickness_units f32
	cap_height_units          f32
	x_height_units            f32
	bounding_box_units        Bounds
}

pub fn (m FontMetrics) ascent(size f32) f32 { return m.ascent_units / f32(m.units_per_em) * size }

pub fn (m FontMetrics) descent(size f32) f32 { return m.descent_units / f32(m.units_per_em) * size }

pub fn (m FontMetrics) line_gap(size f32) f32 {
	return m.line_gap_units / f32(m.units_per_em) * size
}

pub fn (m FontMetrics) underline_position(size f32) f32 {
	return m.underline_position_units / f32(m.units_per_em) * size
}

pub fn (m FontMetrics) underline_thickness(size f32) f32 {
	return m.underline_thickness_units / f32(m.units_per_em) * size
}

pub fn (m FontMetrics) cap_height(size f32) f32 {
	return m.cap_height_units / f32(m.units_per_em) * size
}

pub fn (m FontMetrics) x_height(size f32) f32 {
	return m.x_height_units / f32(m.units_per_em) * size
}

pub fn (m FontMetrics) bounding_box(size f32) Bounds {
	return m.bounding_box_units.scale(size / f32(m.units_per_em))
}

pub struct RenderGlyphParams {
pub:
	font_id            FontId
	glyph_id           GlyphId
	font_size          f32
	subpixel_x         u8
	subpixel_y         u8
	scale_factor       f32 = 1
	is_emoji           bool
	subpixel_rendering bool
	dilation           u8
}

fn canonical_float_bits(value f32) u32 {
	return if value == 0 {
		u32(0)
	} else if math.is_nan(f64(value)) {
		u32(0x7fc00000)
	} else {
		math.f32_bits(value)
	}
}

pub fn (params RenderGlyphParams) hash() string {
	return '${params.font_id}:${params.glyph_id}:${canonical_float_bits(params.font_size)}:${params.subpixel_x}:${params.subpixel_y}:${canonical_float_bits(params.scale_factor)}:${params.is_emoji}:${params.subpixel_rendering}:${params.dilation}'
}

pub struct TextRun implements IClone {
pub:
	len              int
	font             Font
	color            Hsla
	background_color ?Hsla
	underline        ?Decoration
	strikethrough    ?Decoration
}

pub struct FontRun {
pub mut:
	len     int
	font_id FontId
}

pub struct DecorationRun {
pub mut:
	len              int
	color            Hsla
	background_color ?Hsla
	underline        ?Decoration
	strikethrough    ?Decoration
}

// Placeholder contracts for the separately translated line/line_layout modules.
pub struct LineLayout implements IClone {
pub:
	width     f32
	font_size f32
	len       int
}

pub struct WrappedLayout implements IClone {
pub:
	line            LineLayout
	wrap_boundaries []int
}

pub struct ShapedLine {
pub:
	layout          LineLayout
	text            string
	decoration_runs []DecorationRun
}

pub struct WrappedLine {
pub:
	layout          WrappedLayout
	text            string
	decoration_runs []DecorationRun
}

pub struct RasterizedGlyph {
pub:
	size  Size
	bytes []u8
}

// Literal aliases return static references; caller-selected names borrow their owner.
const sans_alias = 'IBM Plex Sans'
const mono_alias = 'Lilex'

pub fn font_name_with_fallbacks['a](name &'a string, system &'a string) &'a string {
	return match *name {
		'.SystemUIFont' { system }
		'.ZedSans', 'Zed Plex Sans' { &sans_alias }
		'.ZedMono', 'Zed Plex Mono' { &mono_alias }
		else { name }
	}
}

pub fn font_name_with_fallbacks_shared['a](name &'a string, system &'a string) &'a string {
	return font_name_with_fallbacks(name, system)
}

pub fn (run &TextRun) with_len(len int) TextRun {
	return TextRun{ len: len, font: run.font.clone(), color: run.color, background_color: run.background_color, underline: run.underline, strikethrough: run.strikethrough }
}
