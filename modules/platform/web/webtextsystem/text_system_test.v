module webtextsystem
import sync.arc
import modules.platform.web.webrunreplacements as wr

fn fixture_id(_ &Font) !u64 { return 3 }
fn fixture_style(_ u64) !(f32, FontStyle) { return f32(500), FontStyle.italic }
fn fixture_glyph(_ u64, character rune) ?u32 { return u32(character) }
fn fixture_advance(_ u64, _ u32) !Size { return Size{600, 0} }
fn fixture_metrics(_ u64) FontMetrics { return FontMetrics{units_per_em: 1000} }
fn fixture_add(_ [][]u8) ! {}
fn fixture_measure(_ &string, css &string) !CanvasTextMetrics {
 assert css.contains('500')
 return CanvasTextMetrics{advance: 12, left: -1, right: 11, ascent: 8, descent: 2}
}
fn fixture_raster(_ &string, _ &string, _ DeviceBounds, _ Offset, _ bool) ![]u8 { return [u8(17), 33] }
fn fixture_layout(_ &string, size f32, runs &[]wr.FontRun) wr.LineLayout {
 assert runs.len == 1 && runs[0].font_id == 3
 return wr.LineLayout{font_size: size, width: 14, ascent: 10, descent: 3, len: 4, runs: [wr.shaped_run(3, [wr.ShapedGlyph{id: 0, index: 0}, wr.ShapedGlyph{id: 7, index: 3, position: wr.Point{x: 8}}])]}
}
fn fixture_missing(_ &string, _ &[]wr.FontRun, indices []int) []MissingGlyph {
 mut result := []MissingGlyph{}
 for index in indices { result << MissingGlyph{index, 'missing'.to_owned()} }
 return result
}
fn fixture_system() WebTextSystem { return fixture_system_bits(int(sizeof(uint)) * 8) }
fn fixture_system_bits(bits int) WebTextSystem {
 fallback := 'sans-serif'
 return new_system(&fallback, .emoji_and_cjk, NativeBridge{font_id_bits: bits, font_id: fixture_id, font_weight_and_style: fixture_style, glyph_for_char: fixture_glyph, advance: fixture_advance, font_metrics: fixture_metrics, add_fonts: fixture_add, layout_line: fixture_layout, missing_glyphs: fixture_missing}, CanvasBridge{measure: fixture_measure, rasterize: fixture_raster})
}
fn test_fallback_layout_cache_and_sink_order() {
 mut system := fixture_system()
 descriptor := Font{family: 'Test'.to_owned()}
 assert system.font_id(&descriptor)! == 3
 count := arc.new(Counter{calls: arc.new_atomic(0)})
 sink := arc.new[MissingGlyphSink](CountSink{counter: count.clone()})
 system.set_missing_glyph_sink(sink)
 text := '中a'
 runs := [wr.FontRun{len: text.len, font_id: 3}]
 layout := system.layout_line(&text, 14, &runs)
 assert layout.width == 18 && layout.ascent == 10 && layout.descent == 3
 assert layout.runs.len == 2
 assert layout.runs[0].font_id & canvas_font_bit != 0
 assert layout.runs[1].glyph(0).position.x == 12
 assert count.get().calls.load() == 1
 assert system.state.measurements.len == 1
 canvas := layout.runs[0].font_id
 native_runs := [wr.FontRun{len: text.len, font_id: canvas}]
 _ := system.layout_line(&text, 14, &native_runs)
 assert count.get().calls.load() == 2
 assert system.state.canvas_fonts.len == 1
 assert system.state.glyphs.len == 1
 system.add_fonts([])!
 assert system.state.measurements.len == 0
}
fn test_css_bounds_alpha_expansion_and_cache_limit() {
 mut system := fixture_system()
 descriptor := Font{family: '.System'.to_owned(), fallbacks: ['A"B'.to_owned()]}
 _ := system.font_id(&descriptor)!
 text := '中'
 fallback := system.fallback_glyph(3, &text, false, 16)!
 font := system.canvas_font(fallback.font_id) or { panic('missing font') }
 css := font.get().css_font(16, false)!
 assert css == 'italic 500 16px "A\\"B", monospace'
 params := RenderGlyphParams{font_id: fallback.font_id, glyph_id: fallback.glyph_id, font_size: 16, subpixel_variants_x: 4, subpixel_variants_y: 4, subpixel_rendering: true}
 bounds := system.glyph_raster_bounds(&params)!
 assert bounds == DeviceBounds{-2, -9, 14, 12}
 size, rgba := system.rasterize_glyph(&params, DeviceBounds{0, 0, 2, 1})!
 assert size.width == 2 && rgba == [u8(17),17,17,17,33,33,33,33]
 for i in 0 .. max_measurements { system.state.measurements['old${i}'] = CanvasTextMetrics{} }
 _ := system.measure(fallback.font_id, fallback.glyph_id, 17)!
 assert system.state.measurements.len == 1
 assert system.recommended_rendering_mode(fallback.font_id, 17) == .grayscale
 family := 'x\n"\\é'
 assert quote_family(&family) == '"x \\"\\\\é"'
}
fn test_invalid_canvas_inputs() {
 mut system := fixture_system()
 if _ := system.canvas_font_id(999) { assert false } else { assert err.msg().contains('missing source font') }
 font := CanvasFont{descriptor: Font{family: 'Test'.to_owned()}}
 if _ := font.css_font(0, false) { assert false } else { assert err.msg() == 'invalid Canvas font size' }
}

struct Counter {
 calls arc.Atomic[int]
}
struct CountSink {
 counter arc.Arc[Counter]
}
fn (sink &CountSink) report(missing []MissingGlyph) { assert missing.len == 0; sink.counter.get().calls.add(1) }
fn release_sink(counter &arc.Arc[Counter]) {
 mut system := fixture_system()
 system.set_missing_glyph_sink(arc.new[MissingGlyphSink](CountSink{counter: counter.clone()}))
}
fn test_wasm32_namespace_and_sink_ownership() {
 mut system := fixture_system_bits(32)
 descriptor := Font{family: 'Test'.to_owned()}
 _ := system.font_id(&descriptor)!
 browser_id := system.canvas_font_id(3)!
 assert browser_id == u64(1) << 31
 assert system.native_font_id(browser_id) == 3
 assert font_namespace_bit(64) == u64(1) << 63
 count := arc.new(Counter{calls: arc.new_atomic(0)})
 release_sink(&count)
 assert count.strong_count() == 1
}
