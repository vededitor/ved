module directwrite

import math
import sync.arc

pub struct Point {
pub mut:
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

pub struct DevicePoint {
pub:
	x int
	y int
}

pub struct DeviceSize {
pub:
	width  int
	height int
}

pub struct DeviceBounds {
pub:
	origin DevicePoint
	size   DeviceSize
}

pub struct Color {
pub:
	r f32
	g f32
	b f32
	a f32
}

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

pub enum NativeFontStyle {
	normal
	italic
	oblique
}

pub enum TextRenderingMode {
	grayscale
	subpixel
}

pub struct Feature implements IClone {
pub:
	tag   string
	value u32
}

pub struct FontFallbacks implements IClone {
pub:
	families []string
}

pub struct Font implements IClone {
pub:
	family    string
	features  []Feature
	fallbacks ?FontFallbacks
	weight    f32 = 400
	style     FontStyle
}

fn (font &Font) identity() string {
	mut key := '${font.family.len}:${font.family}/${math.f32_bits(font.weight)}/${int(font.style)}/${font.features.len}:'
	for i in 0 .. font.features.len {
		feature := &font.features[i]
		key += '${feature.tag.len}:${feature.tag}=${feature.value};'
	}
	if fallback := font.fallbacks {
		key += 'some:${fallback.families.len}:'
		for i in 0 .. fallback.families.len {
			key += '${fallback.families[i].len}:${fallback.families[i]};'
		}
	} else {
		key += 'none'
	}
	return key
}

pub struct FontRun {
pub:
	len     int
	font_id FontId
}

pub struct ShapedGlyph {
pub:
	id       GlyphId
	is_emoji bool
pub mut:
	position Point
	index    int
}

pub struct ShapedRun implements IClone {
pub:
	font_id FontId
pub mut:
	glyphs []ShapedGlyph
}

pub struct LineLayout implements IClone {
pub:
	font_size f32
	len       int
pub mut:
	width   f32
	ascent  f32
	descent f32
	runs    []ShapedRun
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

pub struct NativeFontMetrics {
pub:
	units_per_em        u16
	ascent              u16
	descent             u16
	line_gap            i16
	underline_position  i16
	underline_thickness u16
	cap_height          u16
	x_height            u16
	glyph_left          i16
	glyph_right         i16
	glyph_top           i16
	glyph_bottom        i16
}

pub struct NativeGlyphMetrics {
pub:
	advance_width       u32
	advance_height      u32
	left_side_bearing   int
	right_side_bearing  int
	top_side_bearing    int
	bottom_side_bearing int
	vertical_origin_y   int
}

pub struct NativeLineMetrics {
pub:
	baseline f32
	height   f32
}

pub struct TextRange {
pub:
	start  u32
	length u32
}

pub struct UnicodeRange {
pub:
	first u32
	last  u32
}

pub struct NativeFeature {
pub:
	tag       u32
	parameter u32
}

pub struct GlyphOffset {
pub:
	advance  f32
	ascender f32
}

pub enum NativeRenderingMode {
	default_mode
	aliased
	gdi_classic
	gdi_natural
	natural
	natural_symmetric
	outline
	natural_symmetric_downsampled
}

pub enum NativeGridFit {
	default_mode
	disabled
	enabled
}

pub enum NativeAntialias {
	cleartype
	grayscale
}

pub enum NativeTexture {
	aliased_1x1
	cleartype_3x1
}

pub enum NativeImageFormat {
	truetype
	colr
	svg
	png
	jpeg
	premultiplied_bgra
	other
}

pub struct RenderingMode {
pub:
	rendering NativeRenderingMode
	grid_fit  NativeGridFit
}

pub struct FontCorrection {
pub:
	grayscale_enhanced_contrast f32
	gamma_ratios                [4]f32
}

pub struct RenderGlyphParams {
pub:
	font_id            FontId
	glyph_id           GlyphId
	font_size          f32
	scale_factor       f32 = 1
	subpixel_x         u8
	subpixel_y         u8
	is_emoji           bool
	subpixel_rendering bool
}

pub struct RasterizedGlyph {
pub:
	size DeviceSize
	data []u8
}

pub struct NativeResource implements Drop {
pub:
	id      u64
	release fn (u64) = missing_release
mut:
	released bool
}

fn missing_release(id u64) {
	if id != 0 { panic('missing directwrite native resource release dependency') }
}

@[markused]
fn (mut owner NativeResource) drop() {
	if owner.released { return }
	owner.released = true
	owner.release(owner.id)
}

pub struct NativeHandle {
pub:
	resource NativeResource
	identity u64
	raw      u64
}

pub fn (handle &NativeHandle) id() u64 {
	return if handle.raw != 0 { handle.raw } else { handle.resource.id }
}

pub struct NativeGlyphRun implements IClone {
pub:
	face          ?arc.Arc[directwrite.NativeHandle]
	em_size       f32
	glyph_count   int
	glyph_ids     []u16
	advances      []f32
	offsets       []GlyphOffset
	indices_null  bool
	advances_null bool
	offsets_null  bool
	text          []u16
	text_length   int
	text_null     bool
	cluster_map   []u16
	clusters_null bool
	text_position u32
	sideways      bool
	bidi_level    u32
}

fn (run &NativeGlyphRun) face_owner() ?arc.Arc[directwrite.NativeHandle] {
	if face := run.face { return face.clone() }
	return none
}

pub struct NativeColorRun implements IClone {
pub:
	run     NativeGlyphRun
	origin  Point
	color   Color
	formats []NativeImageFormat
}

pub struct GlyphRunRequest implements IClone {
pub:
	face       u64
	em_size    f32
	glyph_ids  []u16
	advances   []f32
	offsets    []GlyphOffset
	sideways   bool
	bidi_level u32
	origin     Point
}

pub struct NativeTextFormat implements IClone {
pub:
	family         string
	collection     u64
	weight         int
	style          int
	stretch_normal bool = true
	size           f32
	locale         string
}

pub enum NativeOp {
	create_factory
	create_loader
	register_loader
	unregister_loader
	create_font_set_builder
	default_locale
	font_smoothing
	icon_title_font
	system_font_collection
	create_font_set
	collection_from_set
	font_set
	matching_fonts
	font_count
	face_reference
	create_font_face
	create_fallback_builder
	unicode_range_count
	unicode_ranges
	add_fallback_mapping
	system_fallback
	add_fallback_mappings
	create_fallback
	create_typography
	add_font_feature
	memory_font_reference
	builder_add_font_file
	resolve_family
	font_weight
	font_style
	font_metrics
	glyph_metrics
	create_text_format
	set_font_fallback
	create_text_layout
	set_typography
	line_metrics
	set_font_collection
	set_font_family
	set_font_size
	set_font_style
	set_font_weight
	draw_layout
	recommended_rendering
	glyph_analysis
	translate_color_run
	color_move_next
	color_current
	alpha_texture_bounds
	alpha_texture
	glyph_indices
	is_color_font
	cast_face3
	family_names
	family_count
	family
	find_locale_name
	string_length
	get_string
	hit_test_text_position
	renderer_font_info
}

pub struct NativeCall implements IClone {
pub:
	op                  NativeOp
	target              u64
	other               u64
	factory             u64
	text                string
	other_text          string
	data                []u8
	wide                []u16
	index               u32
	count               u32
	integer             int
	boolean             bool
	update              bool
	number              f32
	weight              int
	style               NativeFontStyle
	ranges              []UnicodeRange
	feature             NativeFeature
	text_range          TextRange
	format              NativeTextFormat
	run                 GlyphRunRequest
	rendering           RenderingMode
	antialias           NativeAntialias
	texture             NativeTexture
	formats             []NativeImageFormat
	bounds              DeviceBounds
	max_width           f32
	max_height          f32
	dpi_x               f32  = 96
	dpi_y               f32  = 96
	measuring_natural   bool = true
	outline_antialiased bool = true
}

pub struct NativeReply {
pub:
	handles       []arc.Arc[directwrite.NativeHandle]
	boolean       bool
	integer       int
	count         u32
	number        f32
	text          string
	wide          []u16
	bytes         []u8
	ranges        []UnicodeRange
	metrics       NativeFontMetrics
	glyph_metrics NativeGlyphMetrics
	line_metrics  []NativeLineMetrics
	rendering     RenderingMode
	bounds        DeviceBounds
	glyph_runs    []NativeGlyphRun
	color_runs    []NativeColorRun
	correction    FontCorrection
}

fn (reply &NativeReply) handle() ?arc.Arc[directwrite.NativeHandle] {
	if reply.handles.len == 0 { return none }
	return reply.handles[0].clone()
}

pub enum LogLevel {
	error
	info
}

pub enum NativeErrorCode {
	generic
	no_color
	invalid_argument
	unsupported
	no_font
	not_implemented
}

pub struct Backend {
pub:
	resource            NativeResource
	call                fn (&NativeResource, &NativeCall) !NativeReply = missing_native_call
	log                 fn (&NativeResource, LogLevel, &string)        = missing_log
	subpixel_variants_x u32 = 4
	subpixel_variants_y u32 = 4
}

fn missing_native_call(_ &NativeResource, call &NativeCall) !NativeReply {
	return error('missing directwrite native dependency: ${call.op}')
}

fn missing_log(_ &NativeResource, _ LogLevel, message &string) { eprintln(*message) }

struct Registration implements Drop {
mut:
	backend    arc.Arc[directwrite.Backend]
	factory    arc.Arc[directwrite.NativeHandle]
	loader     arc.Arc[directwrite.NativeHandle]
	registered bool
}

struct Components {
	registration              Registration
	backend                   arc.Arc[directwrite.Backend]
	locale                    string
	factory                   arc.Arc[directwrite.NativeHandle]
	loader                    arc.Arc[directwrite.NativeHandle]
	builder                   arc.Arc[directwrite.NativeHandle]
	renderer                  TextRendererWrapper
	system_ui_font_name       string
	system_subpixel_rendering bool
}

struct FontInfo {
	family     string
	face       arc.Arc[directwrite.NativeHandle]
	features   arc.Arc[directwrite.NativeHandle]
	fallbacks  ?arc.Arc[directwrite.NativeHandle]
	collection arc.Arc[directwrite.NativeHandle]
}

fn (font &FontInfo) fallback_id() ?u64 {
	if fallback := font.fallbacks { return fallback.get().id() }
	return none
}

struct State {
mut:
	system_collection arc.Arc[directwrite.NativeHandle]
	custom_collection arc.Arc[directwrite.NativeHandle]
	fonts             []FontInfo
	font_ids          map[string]FontId
	face_ids          map[u64]FontId
	scratch           []u16
}

pub struct DirectWriteTextSystem {
	components Components
	state      arc.Arc[directwrite.StateCell]
}

struct ColorLayer {
	color    Color
	analysis arc.Arc[directwrite.NativeHandle]
}

pub struct TextRenderer {
pub:
	locale string
}

pub struct TextRendererWrapper {
pub:
	renderer TextRenderer
}

pub fn new_text_renderer(locale string) TextRenderer { return TextRenderer{ locale: locale } }

pub fn new_text_renderer_wrapper(locale string) TextRendererWrapper {
	return TextRendererWrapper{ renderer: new_text_renderer(locale) }
}
