// Zed crates/gpui_web/src/glyph_cache.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module webglyphcache

import modules.gpui.gpuisharedstring

pub struct CanvasGlyph {
pub:
	font_id u64
	text gpuisharedstring.SharedString
	color bool
}

pub fn (glyph &CanvasGlyph) clone() CanvasGlyph {
	return CanvasGlyph{font_id: glyph.font_id, text: glyph.text.clone(), color: glyph.color}
}

struct FontBucket {
	font_id u64
	color bool
mut:
	ids map[string]u32
}

pub struct GlyphCache {
mut:
	glyphs []CanvasGlyph
	buckets []FontBucket
}

pub fn (cache &GlyphCache) id_for(font_id u64, text &string, color bool) ?u32 {
	for bucket in cache.buckets {
		if bucket.font_id == font_id && bucket.color == color {
			return bucket.ids[*text] or { none }
		}
	}
	return none
}

pub fn (mut cache GlyphCache) get_or_insert(font_id u64, text &string, color bool) !u32 {
	if id := cache.id_for(font_id, text, color) { return id }
	if u64(cache.glyphs.len) > u64(0xffffffff) { return error('glyph id overflow') }
	glyph_id := u32(cache.glyphs.len)
	shared := gpuisharedstring.new(text)
	cache.glyphs << CanvasGlyph{font_id: font_id, text: shared, color: color}
	// V's map stores string keys rather than Arc keys. Only a cold insertion
	// copies the key; the warm borrowed lookup leaves glyph storage unchanged.
	for i in 0 .. cache.buckets.len {
		if cache.buckets[i].font_id == font_id && cache.buckets[i].color == color {
			cache.buckets[i].ids[text.clone()] = glyph_id
			return glyph_id
		}
	}
	mut ids := map[string]u32{}
	ids[text.clone()] = glyph_id
	cache.buckets << FontBucket{font_id: font_id, color: color, ids: ids}
	return glyph_id
}

pub fn (cache &'a GlyphCache) glyph['a](font_id u64, glyph_id u32) ?&'a CanvasGlyph {
	if u64(glyph_id) >= u64(cache.glyphs.len) { return none }
	if cache.glyphs[int(glyph_id)].font_id != font_id { return none }
	return &cache.glyphs[int(glyph_id)]
}
