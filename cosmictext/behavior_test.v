module cosmictext

import sync.arc

struct TestHost {
mut:
	font_faces []FaceInfo
	owners []arc.Arc[cosmictext.NativeFont]
	coverage map[string]u16
	face_reads int
	font_loads int
	matched []Attributes
	added [][]u8
	renders []RenderRequest
	image GlyphImage = GlyphImage{placement: ImagePlacement{left: 2, top: 3, width: 1, height: 1}, content: .color, data: [u8(1), 2, 3, 4]}
	texts []string
	attributes [][]AttributeSpan
	shape_override ?CosmicLayoutLine
	fontkit_calls int
	logs []string
}

fn fixture() TestHost {
	return TestHost{
		font_faces: [FaceInfo{database_id: 1, families: ['Primary'], postscript_name: 'PrimaryRegular', monospaced: true}, FaceInfo{database_id: 2, families: ['Primary'], postscript_name: 'PrimaryBold', weight: 700, monospaced: true}, FaceInfo{database_id: 3, families: ['Fallback'], postscript_name: 'FallbackRegular'}, FaceInfo{database_id: 4, families: ['Emoji'], postscript_name: 'NotoColorEmoji'}]
		owners: [arc.new(NativeFont{database_id: 1}), arc.new(NativeFont{database_id: 2}), arc.new(NativeFont{database_id: 3}), arc.new(NativeFont{database_id: 4})]
		coverage: {'1/109': 1, '2/109': 1, '3/109': 1, '1/97': 2, '2/97': 2, '3/937': 3, '3/946': 4}
	}
}
fn (mut _ TestHost) new_context(system bool, locale &string) !NativeContext { if !system { assert *locale == 'en-US' }; return NativeContext{subpixel_variants_x: 4, subpixel_variants_y: 4} }
fn (mut host TestHost) faces(_ &NativeContext) ![]FaceInfo { return host.font_faces.clone() }
fn (host &TestHost) lookup_face(id u64) OptionalFace { for face in host.font_faces { if face.database_id == id { return OptionalFace{value: face.clone()} } }; return OptionalFace{} }
fn (mut host TestHost) face(_ &NativeContext, id u64) !OptionalFace { host.face_reads++; return host.lookup_face(id) }
fn (mut host TestHost) load_font_source(_ &NativeContext, bytes []u8) ! { host.added << bytes }
fn (mut _ TestHost) font_name_with_fallbacks(name &string, fallback &string) !string { return if *name == '.SystemUIFont' { fallback.clone() } else { name.clone() } }
fn (host &TestHost) font_owner(id u64) !arc.Arc[cosmictext.NativeFont] { for index in 0 .. host.owners.len { if host.owners[index].get().database_id == id { return host.owners[index].clone() } }; return error('unknown native font') }
fn (mut host TestHost) get_font(_ &NativeContext, id u64, weight u16) !arc.Arc[cosmictext.NativeFont] { assert weight == 400; host.font_loads++; return host.font_owner(id) }
fn (mut host TestHost) get_font_matches(_ &NativeContext, attributes &Attributes) ! { host.matched << attributes.clone() }
fn (mut _ TestHost) metrics(_ &NativeFont) !SwashMetrics { return SwashMetrics{units_per_em: 1000, ascent: 800, descent: -200, leading: 100, underline_offset: -80, stroke_size: 30, cap_height: 700, x_height: 500, max_width: 900} }
fn (mut _ TestHost) glyph_advance(_ &NativeFont, glyph u16) !Size { return Size{width: f32(glyph), height: 10} }
fn (mut host TestHost) glyph_id(font &NativeFont, character rune) !u16 { return host.coverage['${font.database_id}/${u32(character)}'] or { u16(0) } }
fn (mut host TestHost) render(_ &NativeContext, _ &NativeFont, request RenderRequest) !GlyphImage { host.renders << request; return host.image.clone() }
fn (host &TestHost) overridden_line() ?CosmicLayoutLine { if line := host.shape_override { return line.clone() }; return none }
fn (mut host TestHost) shape_line(_ &NativeContext, text &string, spans &[]AttributeSpan, request ShapeRequest) ![]CosmicLayoutLine {
	assert request.advanced && request.tab_width == 4 && !request.wrap && !request.ellipsize && !request.hinting
	host.texts << text.clone(); host.attributes << spans.clone()
	if line := host.overridden_line() { return [line] }
	mut glyphs := []CosmicGlyph{}
	mut offset := 0
	mut x := f32(0)
	for character in text.runes() {
		mut metadata := 0; mut database_id := u64(1)
		for span in spans { if span.range.start <= offset && offset < span.range.end { metadata = span.attributes.metadata.value; for face in host.font_faces { if face.families.contains(span.attributes.family) { database_id = face.database_id; break } }; break } }
		glyphs << CosmicGlyph{metadata: metadata, font_id: database_id, glyph_id: 7, x: x, x_offset: 0.1, y_offset: 0.2, start: offset}
		offset += character.str().len; x += 10
	}
	return [CosmicLayoutLine{width: x, max_ascent: 8, max_descent: 2, glyphs: glyphs}]
}
fn (mut _ TestHost) grapheme_ranges(text &string) ![]ByteRange {
	// The fixture groups combining accents and ZWJ sequences; native adapters use
	// unicode-segmentation's complete extended-grapheme algorithm.
	mut result := []ByteRange{}
	mut offset := 0; mut previous := rune(0)
	for ch in text.runes() {
		end := offset + ch.str().len
		if result.len > 0 && ((u32(ch) >= 0x300 && u32(ch) <= 0x36f) || u32(ch) == 0x200d || u32(previous) == 0x200d) { last := result.last(); result[result.len - 1] = ByteRange{start: last.start, end: end} }
		else { result << ByteRange{start: offset, end: end} }
		offset = end; previous = ch
	}
	return result
}
fn (mut _ TestHost) bidi_paragraph_separator(ch rune) !bool { return u32(ch) in [u32(10), 13, 28, 29, 30, 0x85, 0x2029] }
fn (mut host TestHost) fontkit_find_best_match(candidates &[]FontProperties, _ &FontProperties) !int { host.fontkit_calls++; if candidates.len == 0 { return error('empty') }; return candidates.len - 1 }
fn (mut host TestHost) log_event(_ LogLevel, text string) { host.logs << text }

fn test_font_family_selection_features_and_nested_owners() {
	mut host := fixture()
	assert host.owners[0].strong_count() == 1
	system := new_without_system_fonts('Primary', mut host) or { panic(err) }
	font := Font{family: 'Primary', weight: 680}
	id := system.font_id(&font, mut host) or { panic(err) }
	assert id.value == 1
	assert host.owners[0].strong_count() == 2
	assert host.owners[1].strong_count() == 2
	assert (system.font_weight_and_style(id, mut host) or { panic(err) }).weight == 700
	assert system.all_font_names(mut host) or { panic(err) } == ['Emoji', 'Fallback', 'Primary']
	metrics := system.font_metrics(id, mut host) or { panic(err) }
	assert metrics.descent == 200 && metrics.bounding_box.size.height == 600
	_ := system.font_id(&font, mut host) or { panic(err) }
	assert host.font_loads == 2
	second := system.clone()
	drop_owned(system)
	assert host.owners[0].strong_count() == 2
	drop_owned(second)
	assert host.owners[0].strong_count() == 1
	assert host.owners[1].strong_count() == 1
	features := [Feature{tag: 'liga', value: 1}, Feature{tag: 'liga', value: 0}]
	assert cosmic_font_features(&features) or { panic(err) } == [Feature{tag: 'liga', value: 0}]
	bad := [Feature{tag: 'bad', value: 1}]
	_ := cosmic_font_features(&bad) or { assert err.msg() == 'Incorrect feature flag format'; return }
	assert false
}

fn test_fallback_spans_keep_graphemes_and_return_to_primary_for_ascii() {
	mut host := fixture()
	system := new('Primary', mut host) or { panic(err) }
	font := Font{family: 'Primary', fallbacks: FontFallbacks{families: ['typo', 'Fallback']}}
	id := system.font_id(&font, mut host) or { panic(err) }
	assert id.value == 1
	ids := [id]
	system.prewarm_fonts(&ids, mut host) or { panic(err) }
	assert host.matched.len == 2
	assert host.matched[0].family == 'Primary'
	assert host.matched[1].family == 'Fallback'
	text := 'aΩ\u0301βa'
	runs := [FontRun{len: text.len, font_id: id}]
	_ := system.layout_line(&text, 10, &runs, mut host) or { panic(err) }
	assert host.attributes[0].len == 3
	assert host.attributes[0][0].range == ByteRange{start: 0, end: 1}
	assert host.attributes[0][1].range == ByteRange{start: 1, end: text.len - 1}
	assert host.attributes[0][1].attributes.family == 'Fallback'
	assert host.attributes[0][2].attributes.family == 'Primary'
	assert host.font_loads == 3
}

fn test_separator_segments_preserve_offsets_positions_and_merge_runs() {
	mut host := fixture()
	system := new('Primary', mut host) or { panic(err) }
	font := Font{family: 'Primary'}
	id := system.font_id(&font, mut host) or { panic(err) }
	text := 'a\nβ\u2029a'
	runs := [FontRun{len: text.len, font_id: id}]
	layout := system.layout_line(&text, 10, &runs, mut host) or { panic(err) }
	assert host.texts == ['a', '\n', 'β', '\u2029', 'a']
	assert layout.len == text.len && layout.width == 50 && layout.runs.len == 1
	assert layout.runs[0].glyphs.map(it.index) == [0, 1, 2, 4, 7]
	assert layout.runs[0].glyphs[4].position.x == 41
	assert layout.runs[0].glyphs[0].position.y == -2
	clipped := clip_font_runs(&runs, ByteRange{start: 2, end: 4})
	assert clipped == [FontRun{len: 2, font_id: id}]
}

fn test_missing_reports_deduplicate_graphemes_and_classify_runs() {
	mut host := fixture()
	system := new('Primary', mut host) or { panic(err) }
	primary := Font{family: 'Primary'}; fallback := Font{family: 'Fallback'}
	id := system.font_id(&primary, mut host) or { panic(err) }
	fallback_id := system.font_id(&fallback, mut host) or { panic(err) }
	text := 'Ω\u0301β'
	runs := [FontRun{len: 4, font_id: id}, FontRun{len: 2, font_id: fallback_id}]
	missing := system.missing_glyphs(&text, &runs, [4, 2, 0, 4, 99], mut host) or { panic(err) }
	assert missing.len == 2
	assert missing[0].grapheme == 'Ω\u0301' && missing[0].font_class == .monospace
	assert missing[1].grapheme == 'β' && missing[1].font_class == .proportional
}

fn test_raster_cache_sources_offsets_swizzle_and_mask_expansion() {
	mut host := fixture()
	system := new('Primary', mut host) or { panic(err) }
	font := Font{family: 'Primary'}
	id := system.font_id(&font, mut host) or { panic(err) }
	params := RenderGlyphParams{font_id: id, glyph_id: GlyphId{value: 7}, font_size: 12, scale_factor: 2, subpixel_x: 2, subpixel_y: 1, subpixel_rendering: true}
	bounds := system.glyph_raster_bounds(&params, mut host) or { panic(err) }
	assert bounds == DeviceBounds{origin: DevicePoint{x: 2, y: -3}, size: DeviceSize{width: 1, height: 1}}
	bitmap := system.rasterize_glyph(&params, bounds, mut host) or { panic(err) }
	assert host.renders.len == 1 && bitmap.data == [u8(3), 2, 1, 4]
	assert host.renders[0].pixel_size == 24 && host.renders[0].offset == Point{x: 0.25, y: 0.125}
	assert host.renders[0].sources == [RenderSource.bitmap_exact_size, .outline]
	host.image = GlyphImage{content: .mask, data: [u8(6)]}
	expanded := system.rasterize_glyph(&params, bounds, mut host) or { panic(err) }
	assert host.renders.len == 2 && expanded.data == [u8(6), 6, 6, 6]
	_ := system.rasterize_glyph(&params, DeviceBounds{}, mut host) or { assert err.msg() == 'glyph bounds are empty'; return }
	assert false
}

fn test_native_fallback_resolution_emoji_skip_and_fontkit_branch() {
	mut host := fixture()
	system := new('Primary', mut host) or { panic(err) }
	font := Font{family: 'Primary'}
	id := system.font_id(&font, mut host) or { panic(err) }
	host.shape_override = CosmicLayoutLine{width: 20, max_ascent: 9, max_descent: 3, glyphs: [CosmicGlyph{metadata: id.value, font_id: 4, glyph_id: 3, start: 0}, CosmicGlyph{metadata: id.value, font_id: 4, glyph_id: 8, start: 1}, CosmicGlyph{metadata: id.value, font_id: 999, glyph_id: 8, start: 2}]}
	text := 'abc'; runs := [FontRun{len: 3, font_id: id}]
	layout := system.layout_line(&text, 10, &runs, mut host) or { panic(err) }
	assert layout.runs.len == 1 && layout.runs[0].glyphs.len == 1
	assert layout.runs[0].glyphs[0].is_emoji && layout.runs[0].glyphs[0].index == 1
	assert host.logs.len == 1
	{
		mut guard := system.state.get().borrow_mut()
		guard.data.fontkit = true
		drop_owned(guard)
	}
	assert (system.font_id(&font, mut host) or { panic(err) }).value == 1
	assert host.fontkit_calls == 1
	system.add_fonts([[u8(1), 2]], mut host) or { panic(err) }
	assert host.added == [[u8(1), 2]]
}

struct ReportCounter { mut: calls int }
fn keep_report_counter(_ u64) {}
fn record_missing(resource &NativeResource, reports []MissingGlyph) {
	mut counter := unsafe { &ReportCounter(voidptr(resource.id)) }
	counter.calls++
	assert reports == [MissingGlyph{grapheme: 'Ω', font_class: .monospace}]
}
fn test_missing_sink_is_called_and_its_arc_releases_with_the_state() {
	mut host := fixture()
	mut counter := ReportCounter{}
	sink := arc.new(MissingGlyphSink{native: NativeResource{id: unsafe { u64(voidptr(&counter)) }, release: keep_report_counter}, report: record_missing})
	system := new('Primary', mut host) or { panic(err) }
	system.set_missing_glyph_sink(sink.clone())
	assert sink.strong_count() == 2
	system.set_missing_glyph_sink(none)
	assert sink.strong_count() == 1
	system.set_missing_glyph_sink(sink.clone())
	font := Font{family: 'Primary'}
	id := system.font_id(&font, mut host) or { panic(err) }
	host.shape_override = CosmicLayoutLine{glyphs: [CosmicGlyph{metadata: id.value, font_id: 1, glyph_id: 0, start: 0}]}
	text := 'Ω'; runs := [FontRun{len: text.len, font_id: id}]
	_ := system.layout_line(&text, 10, &runs, mut host) or { panic(err) }
	assert counter.calls == 1
	drop_owned(system)
	assert sink.strong_count() == 1
}
