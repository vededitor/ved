module gpuitextsystem

// Placeholder contract for the native platform text backends. Implementors supply
// actual font discovery, shaping and rasterization; this port never invents glyphs.
pub interface PlatformTextSystem {
	all_font_names() []string
	add_fonts(fonts [][]u8) !
	font_id(font &Font) !FontId
	font_metrics(id FontId) FontMetrics
	glyph_for_char(id FontId, ch rune) ?GlyphId
	typographic_bounds(id FontId, glyph GlyphId) !Bounds
	advance(id FontId, glyph GlyphId) !Size
	layout_line(text &string, size f32, runs &[]FontRun) LineLayout
	prewarm_fonts(ids &[]FontId)
	glyph_raster_bounds(params &RenderGlyphParams) !Bounds
	rasterize_glyph(params &RenderGlyphParams, bounds Bounds) !RasterizedGlyph
	glyph_dilation_for_color(color Hsla) u8
	recommended_rendering_mode(id FontId, size f32) TextRenderingMode
	set_missing_glyph_sink(sink ?MissingGlyphReporter)
}

// Placeholder contract for the sibling LineLayoutCache module. Caching, wrapping,
// frame reuse and its indices remain owned by that module's implementation.
pub interface LayoutBackend {
	layout_line(text &string, size f32, runs &[]FontRun, force_width ?f32) LineLayout
	layout_wrapped_line(text &string, size f32, runs &[]FontRun, wrap_width ?f32, max_lines ?int) WrappedLayout
	layout_index() int
	reuse_layouts(start int, end int)
	truncate_layouts(index int)
	finish_frame()
}
