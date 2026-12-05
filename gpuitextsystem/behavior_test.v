module gpuitextsystem

import sync.arc

struct TestCalls {
mut:
	lookups int
	metrics int
	raster  int
}

struct MockPlatform {
mut:
	calls shared TestCalls
}

fn (p &MockPlatform) all_font_names() []string { return ['Zeta', 'Alpha', 'Alpha'] }

fn (p &MockPlatform) add_fonts(_ [][]u8) ! {}

fn (p &MockPlatform) font_id(font &Font) !FontId {
	lock p.calls {
		p.calls.lookups++
	}
	if font.family in ['.ZedMono', '.SystemUIFont', 'Direct'] { return FontId(1) }
	return error('missing test font')
}

fn (p &MockPlatform) font_metrics(_ FontId) FontMetrics {
	lock p.calls {
		p.calls.metrics++
	}
	return FontMetrics{ units_per_em: 1000, ascent_units: 800, descent_units: 200, line_gap_units: 100, cap_height_units: 700, x_height_units: 500, bounding_box_units: Bounds{ size: Size{1000, 1000} } }
}

fn (p &MockPlatform) glyph_for_char(_ FontId, ch rune) ?GlyphId {
	return if ch == `?` { none } else { ?GlyphId(GlyphId(ch)) }
}

fn (p &MockPlatform) typographic_bounds(_ FontId, _ GlyphId) !Bounds {
	return Bounds{ size: Size{500, 1000} }
}

fn (p &MockPlatform) advance(_ FontId, _ GlyphId) !Size { return Size{600, 0} }

fn (p &MockPlatform) layout_line(text &string, size f32, _ &[]FontRun) LineLayout {
	return LineLayout{ width: f32(text.len) * size, font_size: size, len: text.len }
}

fn (p &MockPlatform) prewarm_fonts(_ &[]FontId) {}

fn (p &MockPlatform) glyph_raster_bounds(_ &RenderGlyphParams) !Bounds {
	lock p.calls {
		p.calls.raster++
	}
	return Bounds{ size: Size{8, 16} }
}

fn (p &MockPlatform) rasterize_glyph(_ &RenderGlyphParams, bounds Bounds) !RasterizedGlyph {
	return RasterizedGlyph{bounds.size, [u8(1), 2]}
}

fn (p &MockPlatform) glyph_dilation_for_color(_ Hsla) u8 { return 1 }

fn (p &MockPlatform) recommended_rendering_mode(_ FontId, _ f32) TextRenderingMode {
	return .grayscale
}

fn (p &MockPlatform) set_missing_glyph_sink(_ ?MissingGlyphReporter) {}

struct MockLayout {}

fn (p &MockLayout) layout_line(text &string, size f32, _ &[]FontRun, forced ?f32) LineLayout {
	return LineLayout{ width: forced or { f32(text.len) * size }, font_size: size, len: text.len }
}

fn (p &MockLayout) layout_wrapped_line(text &string, size f32, _ &[]FontRun, _ ?f32, _ ?int) WrappedLayout {
	return WrappedLayout{ line: LineLayout{ width: f32(text.len) * size, font_size: size, len: text.len } }
}

fn (p &MockLayout) layout_index() int { return 0 }

fn (p &MockLayout) reuse_layouts(_ int, _ int) {}

fn (p &MockLayout) truncate_layouts(_ int) {}

fn (p &MockLayout) finish_frame() {}

fn test_font_resolution_metrics_and_invalidation() {
	system := new_text_system(MockPlatform{})
	assert system.all_font_names() == ['Alpha', 'Zeta']
	missing := font('Missing'.to_owned())
	assert system.resolve_font(&missing) == 1
	assert system.resolve_font(&missing) == 1
	assert system.get_font_for_id(1) or { panic('font') }.family == '.ZedMono'
	assert system.ascent(1, 10) == 8
	assert system.descent(1, 10) == 2
	assert system.em_width(1, 10) or { panic(err) } == 5
	assert system.ch_advance(1, 10) or { panic(err) } == 6
	assert system.baseline_offset(1, 10, 12) == 9
	assert underline_y_offset(12, 8, 2) > 10
	params := RenderGlyphParams{ font_id: 1, glyph_id: 1, font_size: 10 }
	assert (system.raster_bounds(&params) or { panic(err) }).size.width == 8
	assert (system.rasterize_glyph(&params) or { panic(err) }).bytes == [u8(1), 2]
	system.add_fonts([[u8(0)]]) or { panic(err) }
	assert system.generation.load() == 1
}

fn test_missing_glyph_dedup_generation_and_close() {
	reporter := new_reporter()
	mut receiver := new_receiver(&reporter)
	reporter.report([new_missing_glyph('x'.to_owned(), .monospace),
		new_missing_glyph('x'.to_owned(), .monospace),
		new_missing_glyph('x'.to_owned(), .proportional)])
	first := receiver.recv() or { panic(err) }
	assert first.len == 2
	reporter.report([new_missing_glyph('x'.to_owned(), .monospace)])
	assert (receiver.poll_recv() or { panic(err) }).len == 0
	reporter.reset()
	reporter.report([new_missing_glyph('x'.to_owned(), .monospace)])
	assert (receiver.recv() or { panic(err) }).len == 1
	receiver.drop()
	reporter.report([new_missing_glyph('y'.to_owned(), .monospace)])
	if _ := receiver.poll_recv() {
		assert false
	} else {
		assert err.msg() == 'reporting channel is closed'
	}
}

fn test_missing_glyph_bounded_retention() {
	reporter := new_reporter()
	mut receiver := new_receiver(&reporter)
	mut glyphs := []MissingGlyph{}
	for i in 0 .. 1100 { glyphs << new_missing_glyph('${i}', .monospace) }
	reporter.report(glyphs)
	assert (receiver.recv() or { panic(err) }).len == 1024
	reporter.report([new_missing_glyph('next'.to_owned(), .monospace)])
	assert (receiver.recv() or { panic(err) }).len == 1
	reporter.report([new_missing_glyph('0'.to_owned(), .monospace)])
	assert (receiver.recv() or { panic(err) }).len == 1
}

fn with_wrapper(system &arc.Arc[TextSystem]) {
	handle := line_wrapper(system, font('Direct'.to_owned()), 12)
	assert handle.deref().font_size == 12
	assert system.strong_count() == 3
}

fn test_wrapper_pool_does_not_retain_system() {
	system := arc.new(new_text_system(MockPlatform{}))
	with_wrapper(&system)
	assert system.strong_count() == 1
	with_wrapper(&system)
	assert system.strong_count() == 1
}

fn test_decoration_coalescing_and_multiline_runs() {
	system := arc.new(new_text_system(MockPlatform{}))
	mut window := new_window_text_system(system.clone(), MockLayout{})
	runs := [TextRun{ len: 2, font: font('Direct'.to_owned()) },
		TextRun{ len: 4, font: font('Direct'.to_owned()), background_color: Hsla{ h: 1 } }]
	font_runs := window.font_runs(&runs)
	assert font_runs.len == 1
	assert font_runs[0].len == 6
	shaped := window.shape_line('abcdef'.to_owned(), 12, &runs, 99)
	assert shaped.layout.width == 99
	assert shaped.decoration_runs.len == 2
	multiline := window.shape_text('a\nbc\nd'.to_owned(), 10, &runs, none, none) or { panic(err) }
	assert multiline.len == 3
	assert multiline[0].text == 'a'
	assert multiline[1].text == 'bc'
	assert multiline[2].text == 'd'
}

fn test_metrics_aliases_and_font_builders() {
	name := '.SystemUIFont'.to_owned()
	system_name := 'Example UI'.to_owned()
	assert *font_name_with_fallbacks(&name, &system_name) == 'Example UI'
	alias := '.ZedMono'.to_owned()
	assert *font_name_with_fallbacks_shared(&alias, &system_name) == 'Lilex'
	base := font('Demo'.to_owned())
	styled := base.bold().italic()
	assert styled.weight == bold
	assert styled.style == .italic
	assert new_font_weight(400).hash() == default_font_weight().hash()
	assert font_weight_json_schema().contains('900')
}

fn drop_receiver_in_scope(reporter &MissingGlyphReporter) {
	receiver := new_receiver(reporter)
	assert receiver.generation.load() == 0
}

fn test_automatic_receiver_drop_closes_and_drains_reports() {
	reporter := new_reporter()
	reporter.report([new_missing_glyph('pending'.to_owned(), .monospace)])
	drop_receiver_in_scope(&reporter)
	channel := reporter.channel.get()
	rlock channel.mailbox {
		assert channel.mailbox.closed
		assert channel.mailbox.queue.len == 0
	}
	reporter.report([new_missing_glyph('ignored'.to_owned(), .monospace)])
	rlock channel.mailbox {
		assert channel.mailbox.queue.len == 0
	}
}

fn test_last_reporter_closes_receiver_after_draining() {
	mut reporter := new_reporter()
	mut other := reporter.clone()
	mut receiver := new_receiver(&reporter)
	reporter.drop()
	other.report([new_missing_glyph('last'.to_owned(), .monospace)])
	other.drop()
	batch := receiver.recv() or { panic(err) }
	assert batch.len == 1
	assert *batch[0].grapheme() == 'last'
	if _ := receiver.recv() {
		assert false
	} else {
		assert err.msg() == 'reporting channel is closed'
	}
}
