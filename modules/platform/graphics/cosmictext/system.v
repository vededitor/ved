module cosmictext

import sync.arc

pub struct CosmicTextSystem implements IClone { state arc.Arc[cosmictext.StateCell] }
pub fn (system &CosmicTextSystem) clone() CosmicTextSystem { return CosmicTextSystem{state: system.state.clone()} }
pub fn new(system_font_fallback string, mut host Host) !CosmicTextSystem { return create_system(system_font_fallback, true, mut host) }
pub fn new_without_system_fonts(system_font_fallback string, mut host Host) !CosmicTextSystem { return create_system(system_font_fallback, false, mut host) }
fn create_system(fallback string, system_fonts bool, mut host Host) !CosmicTextSystem {
	locale := if system_fonts { '' } else { 'en-US' }
	context := host.new_context(system_fonts, &locale)!
	mut fontkit := false
	$if font_kit ? { fontkit = true }
	return CosmicTextSystem{state: new_state_cell(State{context: context, system_font_fallback: fallback, fontkit: fontkit})}
}

fn (state &State) font_weight_and_style(id FontId, mut host Host) !SelectedFace {
	if id.value < 0 || id.value >= state.loaded_fonts.len { return error('invalid font ID') }
	result := host.face(&state.context, state.loaded_font(id).font.get().database_id)!
	face := result.value or { return error('font face not found') }
	return SelectedFace{weight: f32(face.weight), style: face.style}
}
fn (state &State) all_font_names(mut host Host) ![]string {
	faces := host.faces(&state.context)!
	mut names := []string{}
	for face in faces { if face.families.len > 0 { names << face.families[0].clone() } }
	names.sort()
	mut unique := []string{}
	for name in names { if unique.len == 0 || unique.last() != name { unique << name.clone() } }
	return unique
}
fn (mut state State) font_id(font &Font, mut host Host) !FontId {
	key := new_font_key(font.family.clone(), font.features.clone(), clone_fallbacks_field(font)).identity()
	mut candidates := []FontId{}
	if cached := state.cached_family(&key) { candidates = cached.clone() }
	else {
		fallbacks := clone_fallbacks_field(font)
		candidates = state.load_family(&font.family, &font.features, &fallbacks, mut host)!
		state.font_ids_by_family_cache[key] = candidates.clone()
	}
	index := find_best_match(font, &candidates, state, mut host)!
	return candidates[index]
}
fn clone_fallbacks_field(font &Font) ?FontFallbacks { if fallbacks := font.fallbacks { return fallbacks.clone() }; return none }
fn (state &State) font_metrics(id FontId, mut host Host) !FontMetrics {
	metrics := host.metrics(state.loaded_font(id).font.get())!
	return FontMetrics{units_per_em: u32(metrics.units_per_em), ascent: metrics.ascent, descent: -metrics.descent, line_gap: metrics.leading, underline_position: metrics.underline_offset, underline_thickness: metrics.stroke_size, cap_height: metrics.cap_height, x_height: metrics.x_height, bounding_box: Bounds{origin: Point{}, size: Size{width: metrics.max_width, height: metrics.ascent + metrics.descent}}}
}
fn (state &State) typographic_bounds(font FontId, glyph GlyphId, mut host Host) !Bounds { return Bounds{origin: Point{}, size: state.advance(font, glyph, mut host)!} }

pub fn (system &CosmicTextSystem) set_missing_glyph_sink(sink ?arc.Arc[cosmictext.MissingGlyphSink]) {
	mut guard := system.state.get().borrow_mut()
	guard.data.missing_glyph_sink = sink
	drop_owned(guard)
}
pub fn (_ &CosmicTextSystem) recommended_rendering_mode(_ FontId, _ f32) TextRenderingMode { return .subpixel }

pub fn (system &CosmicTextSystem) font_weight_and_style(id FontId, mut host Host) !SelectedFace {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.font_weight_and_style(id, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) missing_glyphs(text &string, runs &[]FontRun, indices []int, mut host Host) ![]MissingGlyph {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.missing_glyphs(text, runs, indices, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) add_fonts(fonts [][]u8, mut host Host) ! {
	mut guard := system.state.get().borrow_mut()
	guard.data.add_fonts(fonts, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
}

pub fn (system &CosmicTextSystem) all_font_names(mut host Host) ![]string {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.all_font_names(mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) font_id(font &Font, mut host Host) !FontId {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.font_id(font, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) prewarm_fonts(ids &[]FontId, mut host Host) ! {
	mut guard := system.state.get().borrow_mut()
	guard.data.prewarm_fonts(ids, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
}

pub fn (system &CosmicTextSystem) font_metrics(id FontId, mut host Host) !FontMetrics {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.font_metrics(id, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) typographic_bounds(font FontId, glyph GlyphId, mut host Host) !Bounds {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.typographic_bounds(font, glyph, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) advance(font FontId, glyph GlyphId, mut host Host) !Size {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.advance(font, glyph, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) glyph_for_char(font FontId, character rune, mut host Host) !OptionalGlyph {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.glyph_for_char(font, character, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) glyph_raster_bounds(params &RenderGlyphParams, mut host Host) !DeviceBounds {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.raster_bounds(params, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) rasterize_glyph(params &RenderGlyphParams, bounds DeviceBounds, mut host Host) !RasterizedGlyph {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.rasterize_glyph(params, bounds, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

pub fn (system &CosmicTextSystem) layout_line(text &string, font_size f32, runs &[]FontRun, mut host Host) !LineLayout {
	mut guard := system.state.get().borrow_mut()
	result := guard.data.layout_line(text, font_size, runs, mut host) or { drop_owned(guard); return err }
	drop_owned(guard)
	return result
}

