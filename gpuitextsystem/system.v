module gpuitextsystem

import sync.arc

pub enum CachedFontKind {
	direct
	fallback
	missing
}

struct CachedFont implements IClone {
	kind    CachedFontKind
	id      FontId
	font    Font
	message string
}

pub struct CharWidthCache implements IClone {
pub:
	values map[rune]f32
}

struct SystemCache {
mut:
	fonts              map[string]CachedFont
	metrics            map[FontId]FontMetrics
	raster             map[string]Bounds
	wrapper_pool       map[string][]CharWidthCache
	receiver_available bool = true
}

pub struct TextSystem {
	platform            arc.Arc[PlatformTextSystem]
	fallback_font_stack []Font
	generation          arc.Atomic[u64]
	reporter            MissingGlyphReporter
mut:
	cache shared SystemCache
}

pub fn new_text_system(platform PlatformTextSystem) TextSystem {
	mut fallbacks := []Font{}
	for name in ['.ZedMono', '.ZedSans', 'Helvetica', 'Segoe UI', 'Ubuntu', 'Adwaita Sans', 'Cantarell',
		'Noto Sans', 'DejaVu Sans', 'Arial'] {
		fallbacks << font(name.clone())
	}
	return TextSystem{ platform: arc.new(platform), fallback_font_stack: fallbacks, generation: arc.new_atomic(u64(0)), reporter: new_reporter() }
}

pub fn (system &TextSystem) all_font_names() []string {
	mut names := system.platform.get().all_font_names()
	names.sort()
	mut result := []string{}
	for name in names {
		if result.len == 0 || result[result.len - 1] != name { result << name.clone() }
	}
	return result
}

pub fn (system &TextSystem) add_fonts(fonts [][]u8) ! {
	system.platform.get().add_fonts(fonts)!
	lock system.cache {
		system.cache.fonts.clear()
	}
	system.reporter.reset()
	system.generation.add(1)
}

pub fn (system &TextSystem) take_missing_glyph_receiver() ?MissingGlyphReceiver {
	lock system.cache {
		if !system.cache.receiver_available { return none }
		system.cache.receiver_available = false
	}
	return new_receiver(&system.reporter)
}

pub fn (system &TextSystem) enable_missing_glyph_reporting() {
	system.platform.get().set_missing_glyph_sink(system.reporter.clone())
}

pub fn (system &TextSystem) disable_missing_glyph_reporting() {
	system.platform.get().set_missing_glyph_sink(none)
	system.reporter.reset()
}

pub fn (system &TextSystem) get_font_for_id(id FontId) ?Font {
	rlock system.cache {
		for _, entry in system.cache.fonts {
			if entry.kind == .direct && entry.id == id { return entry.font.clone() }
		}
	}
	return none
}

pub fn (system &TextSystem) resolve_font(font &Font) FontId {
	key := font.key()
	rlock system.cache {
		if entry := system.cache.fonts[key] {
			if entry.kind != .missing { return entry.id }
		}
	}
	return system.resolve_font_uncached(font)
}

fn lookup_font(platform &PlatformTextSystem, candidate &Font, mut cache SystemCache) ?FontId {
	key := candidate.key()
	if entry := cache.fonts[key] {
		return if entry.kind == .direct { ?FontId(entry.id) } else { none }
	}
	id := platform.font_id(candidate) or {
		cache.fonts[key] = CachedFont{ kind: .missing, font: candidate.clone(), message: err.msg() }
		return none
	}
	cache.fonts[key] = CachedFont{ kind: .direct, id: id, font: candidate.clone() }
	return id
}

pub fn (system &TextSystem) resolve_font_uncached(font &Font) FontId {
	key := font.key()
	mut warning := ''.to_owned()
	mut resolved := ?FontId(none)
	lock system.cache {
		if entry := system.cache.fonts[key] {
			if entry.kind != .missing { return entry.id }
		}
		if id := lookup_font(system.platform.get(), font, mut system.cache) {
			resolved = id
		} else {
			if entry := system.cache.fonts[key] { warning = entry.message.clone() }
			for fallback in system.fallback_font_stack {
				if id := lookup_font(system.platform.get(), &fallback, mut system.cache) {
					resolved = id
					system.cache.fonts[key] = CachedFont{ kind: .fallback, id: id, font: font.clone() }
					break
				}
			}
		}
	}
	if warning.len > 0 { eprintln('failed to load font ${font.family}: ${warning}') }
	return resolved or {
		mut names := []string{}
		for fallback in system.fallback_font_stack { names << fallback.family.clone() }
		panic("failed to resolve font '${font.family}' or any of the fallbacks: ${names.join(', ')}")
	}
}

pub fn (system &TextSystem) prewarm_fonts(fonts &[]Font) {
	mut ids := []FontId{}
	for font in fonts {
		id := system.resolve_font(font)
		if id !in ids { ids << id }
	}
	system.platform.get().prewarm_fonts(&ids)
}

pub fn (system &TextSystem) read_metrics(id FontId) FontMetrics {
	rlock system.cache {
		if metrics := system.cache.metrics[id] { return metrics }
	}
	lock system.cache {
		if metrics := system.cache.metrics[id] { return metrics }
		metrics := system.platform.get().font_metrics(id)
		system.cache.metrics[id] = metrics
		return metrics
	}
}

pub fn (system &TextSystem) bounding_box(id FontId, size f32) Bounds {
	return system.read_metrics(id).bounding_box(size)
}

pub fn (system &TextSystem) typographic_bounds(id FontId, size f32, ch rune) !Bounds {
	glyph := system.platform.get().glyph_for_char(id, ch) or { return error("glyph not found for character '${ch}'") }
	bounds := system.platform.get().typographic_bounds(id, glyph)!
	return bounds.scale(size / f32(system.units_per_em(id)))
}

pub fn (system &TextSystem) advance(id FontId, size f32, ch rune) !Size {
	glyph := system.platform.get().glyph_for_char(id, ch) or { return error("glyph not found for character '${ch}'") }
	advance := system.platform.get().advance(id, glyph)!
	factor := size / f32(system.units_per_em(id))
	return Size{advance.width * factor, advance.height * factor}
}

pub fn (system &TextSystem) layout_width(id FontId, size f32, ch rune) f32 {
	text := ch.str()
	runs := [FontRun{ len: text.len, font_id: id }]
	return system.platform.get().layout_line(&text, size, &runs).width
}

pub fn (system &TextSystem) em_width(id FontId, size f32) !f32 {
	return system.typographic_bounds(id, size, `m`)!.size.width
}

pub fn (system &TextSystem) em_advance(id FontId, size f32) !f32 {
	return system.advance(id, size, `m`)!.width
}

pub fn (system &TextSystem) ch_width(id FontId, size f32) !f32 {
	return system.typographic_bounds(id, size, `0`)!.size.width
}

pub fn (system &TextSystem) ch_advance(id FontId, size f32) !f32 {
	return system.advance(id, size, `0`)!.width
}

pub fn (system &TextSystem) units_per_em(id FontId) u32 {
	return system.read_metrics(id).units_per_em
}

pub fn (system &TextSystem) cap_height(id FontId, size f32) f32 {
	return system.read_metrics(id).cap_height(size)
}

pub fn (system &TextSystem) x_height(id FontId, size f32) f32 {
	return system.read_metrics(id).x_height(size)
}

pub fn (system &TextSystem) ascent(id FontId, size f32) f32 {
	return system.read_metrics(id).ascent(size)
}

pub fn (system &TextSystem) descent(id FontId, size f32) f32 {
	return system.read_metrics(id).descent(size)
}

pub fn (system &TextSystem) baseline_offset(id FontId, size f32, line_height f32) f32 {
	ascent := system.ascent(id, size)
	return (line_height - ascent - system.descent(id, size)) / 2 + ascent
}

pub fn (system &TextSystem) raster_bounds(params &RenderGlyphParams) !Bounds {
	key := params.hash()
	rlock system.cache {
		if bounds := system.cache.raster[key] { return bounds }
	}
	lock system.cache {
		if bounds := system.cache.raster[key] { return bounds }
		bounds := system.platform.get().glyph_raster_bounds(params)!
		system.cache.raster[key] = bounds
		return bounds
	}
}

pub fn (system &TextSystem) rasterize_glyph(params &RenderGlyphParams) !RasterizedGlyph {
	return system.platform.get().rasterize_glyph(params, system.raster_bounds(params)!)
}

pub fn (system &TextSystem) glyph_dilation_for_color(color Hsla) u8 {
	return system.platform.get().glyph_dilation_for_color(color)
}

pub fn (system &TextSystem) recommended_rendering_mode(id FontId, size f32) TextRenderingMode {
	return system.platform.get().recommended_rendering_mode(id, size)
}
