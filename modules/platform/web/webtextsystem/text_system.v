module webtextsystem

import math
import sync.arc
import modules.platform.web.webcanvasfallback
import modules.platform.web.webrunreplacements as wr

pub const canvas_font_bit = u64(1) << (int(sizeof(uint)) * 8 - 1)
pub const max_measurements = 4096
pub enum FontStyle { normal italic oblique }
pub enum TextRenderingMode { grayscale subpixel }
pub struct Font implements IClone {
pub:
 family string
 fallbacks []string
 weight f32 = 400
 style FontStyle
}
pub struct FontMetrics {
pub:
 units_per_em u32 = 1000
 ascent f32
 descent f32
 line_gap f32
}
pub struct Size {
pub:
 width f32
 height f32
}
pub struct Bounds {
pub:
 x f32
 y f32
 width f32
 height f32
}
pub struct DeviceSize {
pub:
 width int
 height int
}
pub struct DeviceBounds {
pub:
 x int
 y int
 width int
 height int
}
pub struct Offset {
pub:
 x f32
 y f32
}
pub struct Hsla {
pub:
 h f32
 s f32
 l f32
 a f32
}
pub struct RenderGlyphParams {
pub:
 font_id u64
 glyph_id u32
 font_size f32
 scale_factor f32 = 1
 subpixel_x u8
 subpixel_y u8
 subpixel_variants_x u32
 subpixel_variants_y u32
 subpixel_rendering bool
}
pub struct CanvasTextMetrics {
pub:
 advance f32
 left f32
 right f32
 ascent f32
 descent f32
}
pub struct CanvasGlyph implements IClone {
pub:
 font_id u64
 text string
 color bool
}
pub struct CanvasFont {
pub:
 native_id u64
 descriptor Font
 monospace bool
}
pub struct FallbackGlyph {
pub:
 font_id u64
 glyph_id u32
 metrics CanvasTextMetrics
}
pub struct MissingGlyph implements IClone {
pub:
 index int
 text string
}
pub interface MissingGlyphSink {
 report([]MissingGlyph)
}
pub struct NativeBridge {
pub mut:
 font_id_bits int = int(sizeof(uint)) * 8
 fallback string
 system_fonts_enabled bool
 add_fonts fn ([][]u8) ! = missing_add_fonts
 all_font_names fn () []string = missing_font_names
 font_id fn (&Font) !u64 = missing_font_id
 font_weight_and_style fn (u64) !(f32, FontStyle) = missing_font_style
 prewarm_fonts fn (&[]u64) = missing_prewarm
 font_metrics fn (u64) FontMetrics = missing_font_metrics
 typographic_bounds fn (u64, u32) !Bounds = missing_bounds
 advance fn (u64, u32) !Size = missing_advance
 glyph_for_char fn (u64, rune) ?u32 = missing_glyph
 glyph_raster_bounds fn (&RenderGlyphParams) !DeviceBounds = missing_raster_bounds
 rasterize_glyph fn (&RenderGlyphParams, DeviceBounds) !(DeviceSize, []u8) = missing_raster
 layout_line fn (&string, f32, &[]wr.FontRun) wr.LineLayout = missing_layout
 missing_glyphs fn (&string, &[]wr.FontRun, []int) []MissingGlyph = missing_glyphs
 recommended_rendering_mode fn (u64, f32) TextRenderingMode = missing_mode
 glyph_dilation_for_color fn (Hsla) u8 = missing_dilation
}
pub struct CanvasBridge {
pub mut:
 measure fn (&string, &string) !CanvasTextMetrics = missing_measure
 rasterize fn (&string, &string, DeviceBounds, Offset, bool) ![]u8 = missing_canvas_raster
}
pub struct State {
pub mut:
 missing_glyph_sink ?arc.Arc[MissingGlyphSink]
 descriptors map[u64]Font
 canvas_fonts []arc.Arc[CanvasFont]
 canvas_font_ids map[u64]u64
 glyph_ids map[string]u32
 glyphs []CanvasGlyph
 measurements map[string]CanvasTextMetrics
}
pub struct WebTextSystem {
pub mut:
 canvas_font_bit u64 = canvas_font_bit
 native NativeBridge
 canvas CanvasBridge
 state State
 canvas_font_fallback webcanvasfallback.CanvasFontFallback
 warnings []string
}
fn glyph_key(font_id u64, text &string, color bool) string { return '${font_id}/${color}/${*text}' }
fn measurement_key(font_id u64, glyph_id u32, font_size f32) string { return '${font_id}/${glyph_id}/${math.f32_bits(font_size)}' }
pub fn (state &State) cached_fallback(native_id u64, text &string, color bool, font_size f32) ?FallbackGlyph {
 font_id := state.canvas_font_ids[native_id] or { return none }
 key := glyph_key(font_id, text, color)
 glyph_id := state.glyph_ids[key] or { return none }
 measure_key := measurement_key(font_id, glyph_id, font_size)
 metrics := state.measurements[measure_key] or { return none }
 return FallbackGlyph{font_id, glyph_id, metrics}
}
pub fn new_system(system_font_fallback &string, policy webcanvasfallback.CanvasFontFallback, native NativeBridge, canvas CanvasBridge) WebTextSystem {
 mut bridge := native
 bridge.fallback = system_font_fallback.clone()
 bridge.system_fonts_enabled = false
 font_bit := font_namespace_bit(bridge.font_id_bits)
 return WebTextSystem{native: bridge, canvas: canvas, canvas_font_fallback: policy, canvas_font_bit: font_bit}
}
pub fn (system &WebTextSystem) canvas_font(font_id u64) ?arc.Arc[CanvasFont] {
 if font_id & system.canvas_font_bit == 0 { return none }
 index := font_id & ~system.canvas_font_bit
 if index >= u64(system.state.canvas_fonts.len) { return none }
 return system.state.canvas_fonts[int(index)].clone()
}
pub fn (system &WebTextSystem) native_font_id(font_id u64) u64 {
 font := system.canvas_font(font_id) or { return font_id }
 return font.get().native_id
}
pub fn (mut system WebTextSystem) canvas_font_id(native_id u64) !u64 {
 if id := system.state.canvas_font_ids[native_id] { return id }
 if native_id !in system.state.descriptors { return error('missing source font descriptor for Canvas fallback') }
 descriptor := system.state.descriptors[native_id].clone()
 mut monospace := false
 if narrow := system.native.glyph_for_char(native_id, `i`) {
  if wide := system.native.glyph_for_char(native_id, `m`) { monospace = system.native.advance(native_id, narrow)!.width == system.native.advance(native_id, wide)!.width }
 }
 if id := system.state.canvas_font_ids[native_id] { return id }
 if u64(system.state.canvas_fonts.len) >= system.canvas_font_bit { return error('Canvas font ID space exhausted') }
 id := system.canvas_font_bit | u64(system.state.canvas_fonts.len)
 system.state.canvas_fonts << arc.new(CanvasFont{native_id, descriptor, monospace})
 system.state.canvas_font_ids[native_id] = id
 return id
}
pub fn (mut system WebTextSystem) register_glyph(font_id u64, text &string, color bool) !u32 {
 key := glyph_key(font_id, text, color)
 if id := system.state.glyph_ids[key] { return id }
 // Registration repeats the lookup at the serialized write boundary.
 if id := system.state.glyph_ids[key] { return id }
 if u64(system.state.glyphs.len) > u64(0xffffffff) { return error('Canvas glyph ID space exhausted') }
 id := u32(system.state.glyphs.len)
 system.state.glyphs << CanvasGlyph{font_id, text.clone(), color}
 system.state.glyph_ids[key] = id
 return id
}
pub fn (system &WebTextSystem) canvas_glyph(font_id u64, glyph_id u32) !CanvasGlyph {
 if u64(glyph_id) >= u64(system.state.glyphs.len) || system.state.glyphs[int(glyph_id)].font_id != font_id { return error('invalid Canvas glyph ID') }
 return system.state.glyphs[int(glyph_id)].clone()
}
pub fn (mut system WebTextSystem) measure(font_id u64, glyph_id u32, font_size f32) !CanvasTextMetrics {
 key := measurement_key(font_id, glyph_id, font_size)
 if metrics := system.state.measurements[key] { return metrics }
 font := system.canvas_font(font_id) or { return error('invalid Canvas font ID') }
 glyph := system.canvas_glyph(font_id, glyph_id)!
 css := font.get().css_font(font_size, glyph.color)!
 metrics := system.canvas.measure(&glyph.text, &css)!
 if metrics.advance < 0 || math.is_nan(f64(metrics.advance)) { return error('Canvas returned a negative advance') }
 if system.state.measurements.len >= max_measurements { system.state.measurements.clear() }
 system.state.measurements[key] = metrics
 return metrics
}
pub fn (mut system WebTextSystem) fallback_glyph(native_id u64, text &string, color bool, font_size f32) !FallbackGlyph {
 if cached := system.state.cached_fallback(native_id, text, color, font_size) { return cached }
 font_id := system.canvas_font_id(native_id)!
 glyph_id := system.register_glyph(font_id, text, color)!
 metrics := system.measure(font_id, glyph_id, font_size)!
 return FallbackGlyph{font_id, glyph_id, metrics}
}
fn is_ascii(text &string) bool { for byte in *text { if byte >= 128 { return false } }; return true }
fn finite(value f32) bool { return !math.is_nan(f64(value)) && !math.is_inf(f64(value), 0) }
fn (mut system WebTextSystem) replacement(text &string, candidate &wr.Candidate, span wr.GlyphSpan, font_size f32) !wr.Replacement {
 if candidate.source.start < 0 || candidate.source.end > text.len || candidate.source.start > candidate.source.end { return error('invalid Canvas fallback source range') }
 if (candidate.source.start < text.len && (*text)[candidate.source.start] & 0xc0 == 0x80) || (candidate.source.end < text.len && (*text)[candidate.source.end] & 0xc0 == 0x80) { return error('invalid Canvas fallback source range') }
 fragment := (*text)[candidate.source.start..candidate.source.end]
 fallback := system.fallback_glyph(candidate.font_id, &fragment, candidate.color, font_size)!
 return wr.Replacement{glyph_range: span.range, font_id: fallback.font_id, glyph: wr.ShapedGlyph{id: fallback.glyph_id, position: span.position, index: candidate.source.start, is_emoji: candidate.color}, width_delta: fallback.metrics.advance - (span.end_x - span.position.x)}
}
pub fn (mut system WebTextSystem) apply_fallback(text &string, font_runs &[]wr.FontRun, mut layout wr.LineLayout) {
 if system.canvas_font_fallback == .disabled || is_ascii(text) || !finite(layout.font_size) || layout.font_size <= 0 { return }
 candidates := wr.collect_candidates(text, font_runs, &layout)
 mut replacements := []wr.Replacement{}
 for candidate in candidates {
  if !system.canvas_font_fallback.allows(candidate.is_emoji) { continue }
  span := candidate.glyphs or { continue }
  if !span.contiguous || !(span.missing || (candidate.color && !span.native_color)) { continue }
  if span.end_x - span.position.x < 0 { continue }
  replacement := system.replacement(text, &candidate, span, layout.font_size) or { system.warnings << 'Canvas font fallback failed: ${err.msg()}'; continue }
  replacements << replacement
 }
 if replacements.len == 0 { return }
 replacements.sort(a.glyph_range.start < b.glyph_range.start)
 wr.apply_replacements(mut layout, replacements)
}
pub fn (mut system WebTextSystem) set_missing_glyph_sink(sink ?arc.Arc[MissingGlyphSink]) { system.state.missing_glyph_sink = sink }
pub fn (mut system WebTextSystem) add_fonts(fonts [][]u8) ! { system.native.add_fonts(fonts)!; system.state.measurements.clear() }
pub fn (system &WebTextSystem) all_font_names() []string { return system.native.all_font_names() }
pub fn (mut system WebTextSystem) font_id(font &Font) !u64 {
 id := system.native.font_id(font)!
 if id >= system.canvas_font_bit { return error('native font ID space exhausted') }
 weight, style := system.native.font_weight_and_style(id)!
 descriptor := Font{...font, family: font.family.clone(), fallbacks: font.fallbacks.clone(), weight: weight, style: style}
 if id !in system.state.descriptors { system.state.descriptors[id] = descriptor }
 return id
}
pub fn (system &WebTextSystem) prewarm_fonts(font_ids &[]u64) {
 mut has_canvas := false
 for id in *font_ids { if id & system.canvas_font_bit != 0 { has_canvas = true } }
 if !has_canvas { system.native.prewarm_fonts(font_ids); return }
 mut ids := []u64{cap: font_ids.len}
 for id in *font_ids { ids << system.native_font_id(id) }
 system.native.prewarm_fonts(&ids)
}
pub fn (system &WebTextSystem) font_metrics(font_id u64) FontMetrics { return system.native.font_metrics(system.native_font_id(font_id)) }
pub fn (mut system WebTextSystem) typographic_bounds(font_id u64, glyph_id u32) !Bounds {
 font := system.canvas_font(font_id) or { return system.native.typographic_bounds(font_id, glyph_id) }
 font_size := f32(system.native.font_metrics(font.get().native_id).units_per_em)
 metrics := system.measure(font_id, glyph_id, font_size)!
 return Bounds{metrics.left, -metrics.ascent, metrics.right - metrics.left, metrics.ascent + metrics.descent}
}
pub fn (mut system WebTextSystem) advance(font_id u64, glyph_id u32) !Size {
 font := system.canvas_font(font_id) or { return system.native.advance(font_id, glyph_id) }
 font_size := f32(system.native.font_metrics(font.get().native_id).units_per_em)
 return Size{system.measure(font_id, glyph_id, font_size)!.advance, 0}
}
pub fn (mut system WebTextSystem) glyph_for_char(font_id u64, character rune) ?u32 {
 if system.canvas_font(font_id) == none { return system.native.glyph_for_char(font_id, character) }
 text := character.str()
 color := if fallback := webcanvasfallback.classify_canvas_fallback(&text) { fallback.emoji_presentation } else { false }
 return system.register_glyph(font_id, &text, color) or { system.warnings << 'registering Canvas glyph failed: ${err.msg()}'; return none }
}
pub fn (mut system WebTextSystem) glyph_raster_bounds(params &RenderGlyphParams) !DeviceBounds {
 if system.canvas_font(params.font_id) == none { return system.native.glyph_raster_bounds(params) }
 metrics := system.measure(params.font_id, params.glyph_id, params.font_size * params.scale_factor)!
 if metrics.right <= metrics.left || metrics.ascent + metrics.descent <= 0 { return DeviceBounds{} }
 offset := subpixel_offset(params)
 left := math.floor(f64(metrics.left) + f64(offset.x)) - 1
 top := math.floor(-f64(metrics.ascent) + f64(offset.y)) - 1
 right := math.ceil(f64(metrics.right) + f64(offset.x)) + 1
 bottom := math.ceil(f64(metrics.descent) + f64(offset.y)) + 1
 for value in [left, top, right, bottom] { if !(value >= -2147483648.0 && value <= 2147483647.0) { return error('Canvas text bounds exceed device coordinates') } }
 width := i64(right) - i64(left)
 height := i64(bottom) - i64(top)
 if width > 2147483647 || width < -2147483648 { return error('Canvas text width overflow') }
 if height > 2147483647 || height < -2147483648 { return error('Canvas text height overflow') }
 return DeviceBounds{int(left), int(top), int(width), int(height)}
}
pub fn (mut system WebTextSystem) rasterize_glyph(params &RenderGlyphParams, bounds DeviceBounds) !(DeviceSize, []u8) {
 font := system.canvas_font(params.font_id) or { return system.native.rasterize_glyph(params, bounds) }
 glyph := system.canvas_glyph(params.font_id, params.glyph_id)!
 css := font.get().css_font(params.font_size * params.scale_factor, glyph.color)!
 pixels := system.canvas.rasterize(&glyph.text, &css, bounds, subpixel_offset(params), glyph.color)!
 if params.subpixel_rendering && !glyph.color {
  mut rgba := []u8{cap: pixels.len * 4}
  for alpha in pixels { rgba << [alpha, alpha, alpha, alpha] }
  return DeviceSize{bounds.width, bounds.height}, rgba
 }
 return DeviceSize{bounds.width, bounds.height}, pixels
}
pub fn (mut system WebTextSystem) layout_line(text &string, font_size f32, runs &[]wr.FontRun) wr.LineLayout {
 mut has_canvas := false
 for run in *runs { if run.font_id & system.canvas_font_bit != 0 { has_canvas = true } }
 if has_canvas {
  mut native_runs := []wr.FontRun{cap: runs.len}
  for run in *runs { native_runs << wr.FontRun{len: run.len, font_id: system.native_font_id(run.font_id)} }
  return system.layout_native_runs(text, font_size, &native_runs)
 }
 return system.layout_native_runs(text, font_size, runs)
}
fn (mut system WebTextSystem) layout_native_runs(text &string, font_size f32, runs &[]wr.FontRun) wr.LineLayout {
 mut layout := system.native.layout_line(text, font_size, runs)
 system.apply_fallback(text, runs, mut layout)
 if system.state.missing_glyph_sink != none {
  sink := system.state.missing_glyph_sink.clone()
  mut indices := []int{}
  for run in layout.runs {
   if run.font_id & system.canvas_font_bit != 0 { continue }
   for i in 0 .. run.glyph_count() { glyph := run.glyph(i); if glyph.id == 0 { indices << glyph.index } }
  }
  sink.get().report(system.native.missing_glyphs(text, runs, indices))
 }
 return layout
}
pub fn (system &WebTextSystem) recommended_rendering_mode(font_id u64, font_size f32) TextRenderingMode {
 if system.canvas_font(font_id) != none { return .grayscale }
 return system.native.recommended_rendering_mode(font_id, font_size)
}
pub fn (system &WebTextSystem) glyph_dilation_for_color(color Hsla) u8 { return system.native.glyph_dilation_for_color(color) }
pub fn (font &CanvasFont) css_font(font_size f32, color bool) !string {
 if !finite(font_size) || font_size <= 0 { return error('invalid Canvas font size') }
 style := match font.descriptor.style { .normal { 'normal' } .italic { 'italic' } .oblique { 'oblique' } }
 mut families := []string{}
 if !color && !font.descriptor.family.starts_with('.') { families << quote_family(&font.descriptor.family) }
 for family in font.descriptor.fallbacks { families << quote_family(&family) }
 families << (if color { 'emoji' } else if font.monospace { 'monospace' } else { 'sans-serif' }).to_owned()
 return '${style} ${css_number(font.descriptor.weight)} ${css_number(font_size)}px ${families.join(', ')}'
}
pub fn quote_family(family &string) string {
 mut quoted := '"'.to_owned()
 for character in family.runes() {
  if character == `\\` || character == `"` { quoted += '\\' + character.str() }
  else if character <= 0x1f || (character >= 0x7f && character <= 0x9f) { quoted += ' ' }
  else { quoted += character.str() }
 }
 return quoted + '"'
}
pub fn subpixel_offset(params &RenderGlyphParams) Offset {
 assert params.subpixel_variants_x > 0 && params.subpixel_variants_y > 0
 return Offset{f32(params.subpixel_x) / f32(params.subpixel_variants_x), f32(params.subpixel_y) / f32(params.subpixel_variants_y)}
}
fn missing_add_fonts(_ [][]u8) ! { return error('native add_fonts adapter unavailable') }
fn missing_font_names() []string { panic('native font-name adapter unavailable') }
fn missing_font_id(_ &Font) !u64 { return error('native font selection adapter unavailable') }
fn missing_font_style(_ u64) !(f32, FontStyle) { return error('native font properties adapter unavailable') }
fn missing_prewarm(_ &[]u64) { panic('native prewarm adapter unavailable') }
fn missing_font_metrics(_ u64) FontMetrics { panic('native font metrics adapter unavailable') }
fn missing_bounds(_ u64, _ u32) !Bounds { return error('native typographic bounds adapter unavailable') }
fn missing_advance(_ u64, _ u32) !Size { return error('native glyph advance adapter unavailable') }
fn missing_glyph(_ u64, _ rune) ?u32 { panic('native glyph selection adapter unavailable') }
fn missing_raster_bounds(_ &RenderGlyphParams) !DeviceBounds { return error('native raster bounds adapter unavailable') }
fn missing_raster(_ &RenderGlyphParams, _ DeviceBounds) !(DeviceSize, []u8) { return error('native rasterizer adapter unavailable') }
fn missing_layout(_ &string, _ f32, _ &[]wr.FontRun) wr.LineLayout { panic('native line shaping adapter unavailable') }
fn missing_glyphs(_ &string, _ &[]wr.FontRun, _ []int) []MissingGlyph { panic('native missing-glyph adapter unavailable') }
fn missing_mode(_ u64, _ f32) TextRenderingMode { panic('native text rendering mode adapter unavailable') }
fn missing_dilation(_ Hsla) u8 { panic('native glyph dilation adapter unavailable') }
fn missing_measure(_ &string, _ &string) !CanvasTextMetrics { return error('browser Canvas measure adapter unavailable') }
fn missing_canvas_raster(_ &string, _ &string, _ DeviceBounds, _ Offset, _ bool) ![]u8 { return error('browser Canvas rasterizer adapter unavailable') }

fn missing_sink_report(_ []MissingGlyph) { panic('missing-glyph sink adapter unavailable') }

fn css_number(value f32) string {
 text := '${value:g}'
 if text.ends_with('.0') { return text[..text.len - 2] }
 return text
}

pub fn font_namespace_bit(bits int) u64 {
 assert bits == 32 || bits == 64
 return u64(1) << (bits - 1)
}
