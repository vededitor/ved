// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui_apple/src/text_system.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module appletext

import modules.project.lsplogstore as native
import sync.arc

pub const subpixel_variants_x = f32(4)

pub struct FontId {
pub:
	value int
}

pub struct GlyphId {
pub:
	value u32
}

pub enum FontStyle {
	normal
	italic
	oblique
}

pub enum FontkitStyle {
	normal
	italic
	oblique
}

pub struct FontFeature implements IClone {
pub:
	tag   string
	value u32
}

pub struct FontFeatures implements IClone {
pub:
	values []FontFeature
}

pub struct FontFallbacks implements IClone {
pub:
	families []string
}

pub struct Font implements IClone {
pub:
	family    string
	features  FontFeatures
	fallbacks ?FontFallbacks
	weight    f32 = 400
	style     FontStyle
}

pub struct FontKey implements IClone {
pub:
	family    string
	features  FontFeatures
	fallbacks ?FontFallbacks
}

pub struct FontProperties {
pub:
	style   FontkitStyle
	weight  f32
	stretch f32 = 1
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

pub struct PointI {
pub:
	x int
	y int
}

pub struct SizeI {
pub:
	width  int
	height int
}

pub struct BoundsI {
pub:
	origin PointI
	size   SizeI
}

pub struct Rect {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub struct RectI {
pub:
	x      int
	y      int
	width  int
	height int
}

pub struct Vector2 {
pub:
	x f32
	y f32
}

pub struct Metrics {
pub:
	units_per_em        u32
	ascent              f32
	descent             f32
	line_gap            f32
	underline_position  f32
	underline_thickness f32
	cap_height          f32
	x_height            f32
	bounding_box        Rect
}

pub struct FontMetrics {
pub:
	units_per_em        u32
	ascent              f32
	descent             f32
	line_gap            f32
	underline_position  f32
	underline_thickness f32
	cap_height          f32
	x_height            f32
	bounding_box        Bounds
}

pub struct FontFace implements IClone {
pub:
	owner              native.Entity @[required]
	full_name          string
	postscript_name    ?string
	properties         FontProperties
	metrics            Metrics
	traits_are_numbers [4]bool
}

pub fn (face &FontFace) clone() FontFace {
	postscript := if name := face.postscript_name { ?string(name.clone()) } else { none }
	return FontFace{ owner: face.owner.clone(), full_name: face.full_name.clone(), postscript_name: postscript, properties: face.properties, metrics: face.metrics, traits_are_numbers: face.traits_are_numbers }
}

pub fn (face &'a FontFace) native['a]() &'a native.NativeLease { return face.owner.lease() }

fn (face &FontFace) postscript() ?string {
	if name := face.postscript_name { return name.clone() }
	return none
}

pub struct NativeFont implements IClone {
pub:
	owner           native.Entity @[required]
	postscript_name string
}

pub fn (font &NativeFont) clone() NativeFont {
	return NativeFont{ owner: font.owner.clone(), postscript_name: font.postscript_name.clone() }
}

pub struct FontHandle implements IClone {
pub:
	owner native.Entity @[required]
}

pub fn (handle &FontHandle) clone() FontHandle { return FontHandle{ owner: handle.owner.clone() } }

pub struct FontDescriptor implements IClone {
pub:
	owner native.Entity @[required]
}

pub fn (descriptor &FontDescriptor) clone() FontDescriptor {
	return FontDescriptor{ owner: descriptor.owner.clone() }
}

pub struct DescriptorArray {
pub:
	owner       native.Entity @[required]
	descriptors []FontDescriptor
}

pub enum AttributeKind {
	string_value
	number
	other
}

pub struct NativeAttribute {
pub:
	owner  native.Entity @[required]
	kind   AttributeKind
	text   string
	number ?i64
}

pub struct NativeString {
pub:
	owner native.Entity @[required]
	text  string
}

pub struct FontBytes implements IClone {
pub:
	embedded bool
	bytes    []u8
}

pub struct RenderGlyphParams {
pub:
	font_id            FontId
	glyph_id           GlyphId
	font_size          f32
	subpixel_variant   PointI
	scale_factor       f32 = 1
	is_emoji           bool
	subpixel_rendering bool
	dilation           u8
}

pub enum ColorSpace {
	rgb
	gray
}

pub enum HintingOptions {
	none
}

pub enum RasterizationOptions {
	grayscale_aa
}

pub struct RasterConfig {
pub:
	bitmap_size                  SizeI
	bits_per_component           int = 8
	bytes_per_row                int
	color_space                  ColorSpace
	alpha_mode                   u32
	translation                  Point
	scale                        f32
	font_size                    f64
	glyph_id                     u32
	glyph_position               Point
	text_fill                    bool = true
	allows_antialiasing          bool = true
	should_antialias             bool = true
	allows_subpixel_positioning  bool = true
	should_subpixel_position     bool = true
	allows_subpixel_quantization bool
	should_subpixel_quantize     bool
	smooth_fonts                 bool
	gray_fill                    f64
	alpha                        f64 = 1
}

pub struct RasterizedGlyph {
pub:
	size  SizeI
	bytes []u8
}

pub struct FontRun {
pub:
	font_id FontId
	len     int
}

pub struct Utf16Range {
pub:
	start int
	len   int
}

pub struct NativeGlyphRun {
pub:
	font           []NativeFont
	glyph_count    i64
	glyphs         []u32
	positions      []Point
	string_indices []i64
}

pub struct NativeLine {
pub:
	owner native.Entity @[required]
	runs  []NativeGlyphRun
	width f64
}

pub struct ShapedGlyph {
pub:
	id       GlyphId
	position Point
	index    int
	is_emoji bool
}

pub struct ShapedRun {
pub:
	font_id FontId
pub mut:
	glyphs []ShapedGlyph
}

pub struct LineLayout {
pub:
	runs      []ShapedRun
	font_size f32
	width     f32
	ascent    f32
	descent   f32
	len       int
}

pub enum TextRenderingMode {
	grayscale
}

pub struct Hsla {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}

pub struct Rgba {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}

// Missing CoreText, CoreGraphics, font-kit and GPUI functions are required typed
// native adapters. Every returned native owner must obey create/get-rule lifetime
// semantics; drawing may borrow the staging bytes only until the call returns.
pub interface Backend {
	new_memory_source() native.Entity
	new_system_source() native.Entity
	all_families_collection() native.Entity
	matching_descriptors(collection &native.Entity) ?DescriptorArray
	copy_attribute(descriptor &FontDescriptor, key &string) ?NativeAttribute
	memory_families(source &native.Entity) ![]string
	font_from_embedded(bytes arc.Arc[[]u8]) !FontHandle
	font_from_memory(bytes arc.Arc[[]u8], index u32) !FontHandle
	add_memory_fonts(source &native.Entity, fonts []FontHandle) !
	select_memory_family(source &native.Entity, name &string) ![]FontHandle
	select_system_family(source &native.Entity, name &string) ![]FontHandle
	load_font(handle &FontHandle) !FontFace
	apply_features(font FontFace, features &FontFeatures, fallbacks ?FontFallbacks) !FontFace
	best_match(properties &[]FontProperties, requested FontProperties) !int
	typographic_bounds(font &FontFace, glyph u32) !Rect
	advance(font &FontFace, glyph u32) !Vector2
	glyph_for_char(font &FontFace, ch rune) ?u32
	font_from_native(font &NativeFont) FontFace
	raster_bounds(font &FontFace, glyph u32, size f32, scale f32, hinting HintingOptions, rasterization RasterizationOptions) !RectI
	draw_glyph(font &FontFace, config &RasterConfig, mut bytes []u8) !
	new_attributed_string() native.Entity
	attribute_length(text &native.Entity) int
	append_text(text &native.Entity, value &string, range Utf16Range)
	set_font_attribute(text &native.Entity, range Utf16Range, font &FontFace, font_size f32)
	shape_line(text &native.Entity) NativeLine
	font_smoothing_preference() ?NativeAttribute
	hsla_to_rgba(color Hsla) Rgba
	warn(message &string)
	log_error(message &string)
}

struct FontSelection {
	font Font
	id   FontId
}

struct FamilySelection {
	key FontKey
	ids []FontId
}

struct AppleTextSystemState {
	macos bool
mut:
	backends                    []Backend
	memory_source               []native.Entity
	system_source               []native.Entity
	fonts                       []FontFace
	font_selections             []FontSelection
	font_ids_by_postscript_name map[string]FontId
	font_ids_by_font_key        []FamilySelection
	postscript_names_by_font_id map[int]string
}

pub struct AppleTextSystem implements Drop {
mut:
	state shared AppleTextSystemState @[required]
}

pub struct StringIndexConverter['a] implements Owned, IClone {
	text &'a string
pub mut:
	utf8_ix  int
	utf16_ix int
}
