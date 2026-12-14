module cosmictext

import sync.arc
import math

pub struct FontId { pub: value int }
pub struct GlyphId { pub: value u32 }
pub struct Point { pub mut: x f32 y f32 }
pub struct Size { pub: width f32 height f32 }
pub struct Bounds { pub: origin Point size Size }
pub struct DevicePoint { pub: x int y int }
pub struct DeviceSize { pub: width int height int }
pub struct DeviceBounds { pub: origin DevicePoint size DeviceSize }
pub struct ByteRange { pub: start int end int }
pub enum FontStyle { normal italic oblique }
pub enum Stretch { ultra_condensed extra_condensed condensed semi_condensed normal semi_expanded expanded extra_expanded ultra_expanded }
pub enum FallbackFontClass { proportional monospace }
pub enum TextRenderingMode { subpixel }
pub struct Feature implements IClone { pub: tag string value u32 }
pub struct FontFallbacks implements IClone { pub: families []string }
pub struct Font implements IClone { pub: family string features []Feature fallbacks ?FontFallbacks weight f32 = 400 style FontStyle }
pub struct FontKey implements IClone { pub: family string features []Feature fallbacks ?FontFallbacks }
pub fn new_font_key(family string, features []Feature, fallbacks ?FontFallbacks) FontKey { return FontKey{family: family, features: features, fallbacks: fallbacks} }
fn (key &FontKey) identity() string {
	mut result := '${key.family.len}:${key.family}|${key.features.len}:'
	for feature in key.features { result += '${feature.tag.len}:${feature.tag}=${feature.value};' }
	if fallback := key.fallbacks { result += 'some:${fallback.families.len}:'; for name in fallback.families { result += '${name.len}:${name};' } }
	else { result += 'none' }
	return result
}
pub struct FontRun { pub: len int font_id FontId }
pub struct ShapedGlyph { pub: id GlyphId is_emoji bool pub mut: position Point index int }
pub struct ShapedRun implements IClone { pub: font_id FontId pub mut: glyphs []ShapedGlyph }
pub struct LineLayout implements IClone { pub: font_size f32 len int pub mut: width f32 ascent f32 descent f32 runs []ShapedRun }
pub struct FontMetrics { pub: units_per_em u32 ascent f32 descent f32 line_gap f32 underline_position f32 underline_thickness f32 cap_height f32 x_height f32 bounding_box Bounds }
pub struct SelectedFace { pub: weight f32 style FontStyle }
pub struct MissingGlyph implements IClone { pub: grapheme string font_class FallbackFontClass }

pub struct NativeResource implements Drop {
pub:
	id u64
	release fn (u64) = missing_release
mut:
	released bool
}
fn missing_release(id u64) { if id != 0 { panic('missing cosmictext native resource release dependency') } }
@[markused]
fn (mut resource NativeResource) drop() { if resource.released { return }; resource.released = true; resource.release(resource.id) }
pub struct NativeContext { pub: font_system NativeResource shape_buffer NativeResource scale_context NativeResource subpixel_variants_x u32 subpixel_variants_y u32 }
pub struct NativeFont { pub: native NativeResource database_id u64 }
pub struct MissingGlyphSink { pub: native NativeResource report fn (&NativeResource, []MissingGlyph) = missing_report }
fn missing_report(_ &NativeResource, _ []MissingGlyph) { panic('missing cosmictext MissingGlyphSink.report dependency') }
pub struct FallbackEntry implements IClone { pub: font_id FontId family string }
pub struct FallbackChain { pub: entries []FallbackEntry }
pub struct LoadedFont {
pub:
	font arc.Arc[cosmictext.NativeFont]
	features []Feature
	is_known_emoji_font bool
pub mut:
	user_fallback_chain arc.Arc[cosmictext.FallbackChain]
}
pub struct FaceInfo implements IClone { pub: database_id u64 families []string postscript_name string stretch Stretch = .normal style FontStyle weight u16 = 400 monospaced bool }
pub struct OptionalFace { pub: value ?FaceInfo }
pub struct FontMatchProperties {
pub:
	primary_family_name string
	stretch Stretch = .normal
	style FontStyle
	weight u16 = 400
	features []Feature
	fallback_chain arc.Arc[cosmictext.FallbackChain]
}
pub struct Attributes implements IClone { pub: metadata FontId family string stretch Stretch style FontStyle weight u16 features []Feature }
pub fn (properties &FontMatchProperties) attributes(font_id FontId, family_name &string) Attributes { return Attributes{metadata: font_id, family: family_name.clone(), stretch: properties.stretch, style: properties.style, weight: properties.weight, features: properties.features.clone()} }
pub struct AttributeSpan implements IClone { pub: range ByteRange attributes Attributes }
pub struct FontProperties { pub: style FontStyle weight f32 stretch f32 = 1 }
pub struct SwashMetrics { pub: units_per_em u16 ascent f32 descent f32 leading f32 underline_offset f32 stroke_size f32 cap_height f32 x_height f32 max_width f32 }

pub struct RenderGlyphParams {
pub:
	font_id FontId
	glyph_id GlyphId
	font_size f32
	scale_factor f32 = 1
	subpixel_x u8
	subpixel_y u8
	is_emoji bool
	subpixel_rendering bool
	dilation u8
}
fn (params &RenderGlyphParams) identity() string {
	return '${params.font_id.value}/${params.glyph_id.value}/${math.f32_bits(params.font_size)}/${math.f32_bits(params.scale_factor)}/${params.subpixel_x}/${params.subpixel_y}/${params.is_emoji}/${params.subpixel_rendering}/${params.dilation}'
}
pub enum ImageContent { color subpixel_mask mask }
pub struct ImagePlacement { pub: left int top int width u32 height u32 }
pub struct GlyphImage implements IClone { pub: placement ImagePlacement content ImageContent pub mut: data []u8 }
pub struct RasterizedGlyph { pub: size DeviceSize data []u8 }
pub enum RenderSource { color_outline_zero color_bitmap_best_fit outline bitmap_exact_size }
pub enum RenderFormat { subpixel_bgra alpha }
pub struct RenderRequest { pub: pixel_size f32 hint bool offset Point sources []RenderSource format RenderFormat glyph_id u16 }
pub struct ShapeRequest { pub: font_size f32 advanced bool = true tab_width u16 = 4 wrap bool ellipsize bool hinting bool }
pub struct CosmicGlyph { pub: metadata int font_id u64 glyph_id u16 x f32 y f32 x_offset f32 y_offset f32 start int }
pub struct CosmicLayoutLine implements IClone { pub: width f32 max_ascent f32 max_descent f32 glyphs []CosmicGlyph }
pub struct RunSpan { pub: start int end int slot ?int font_id FontId }
pub enum LogLevel { warn }

// Only imported library operations cross this adapter. Selection, fallback,
// cache mutation, span splitting, reporting and bitmap conversion execute in V.
pub interface Host {
mut:
	new_context(system_fonts bool, locale &string) !NativeContext
	faces(context &NativeContext) ![]FaceInfo
	face(context &NativeContext, id u64) !OptionalFace
	load_font_source(context &NativeContext, bytes []u8) !
	font_name_with_fallbacks(name &string, system_fallback &string) !string
	get_font(context &NativeContext, id u64, weight u16) !arc.Arc[cosmictext.NativeFont]
	get_font_matches(context &NativeContext, attributes &Attributes) !
	metrics(font &NativeFont) !SwashMetrics
	glyph_advance(font &NativeFont, glyph u16) !Size
	glyph_id(font &NativeFont, character rune) !u16
	render(context &NativeContext, font &NativeFont, request RenderRequest) !GlyphImage
	shape_line(context &NativeContext, text &string, attributes &[]AttributeSpan, request ShapeRequest) ![]CosmicLayoutLine
	grapheme_ranges(text &string) ![]ByteRange
	bidi_paragraph_separator(character rune) !bool
	fontkit_find_best_match(candidates &[]FontProperties, desired &FontProperties) !int
	log_event(level LogLevel, message string)
}
pub struct MissingHost {}
