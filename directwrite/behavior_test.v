module directwrite

import math
import sync.arc

struct ReleaseCounter {
mut:
	count int
}

fn native_release(id u64) {
	mut counter := unsafe { &ReleaseCounter(voidptr(id)) }
	counter.count++
}

struct FakeState {
mut:
	handles           []arc.Arc[directwrite.NativeHandle]
	calls             []NativeCall
	logs              []string
	unregistered      int
	backend_released  int
	matching_failures int
	fail_system       bool
	last_family       string
	current_text      string
	draw_runs         map[string][]NativeGlyphRun
	color_runs        []NativeColorRun
	color_index       int
	texture_bounds    map[u64]DeviceBounds
	texture_bytes     map[u64][]u8
	color_enabled     bool
	color_font        bool
	counters          []arc.Arc[directwrite.ReleaseCounter]
}

fn new_fake() arc.Arc[directwrite.FakeState] {
	mut handles := []arc.Arc[directwrite.NativeHandle]{}
	mut counters := []arc.Arc[directwrite.ReleaseCounter]{}
	for id in 1 .. 101 {
		counter := arc.new(ReleaseCounter{})
		handles << arc.new(NativeHandle{ raw: u64(id), identity: u64(id), resource: NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: native_release } })
		counters << counter
	}
	return arc.new(FakeState{ handles: handles, counters: counters })
}

fn fake_state(resource &NativeResource) &FakeState {
	return unsafe { &FakeState(voidptr(resource.id)) }
}

fn backend_release(id u64) {
	mut state := unsafe { &FakeState(voidptr(id)) }
	state.backend_released++
}

fn fake_log(resource &NativeResource, _ LogLevel, message &string) {
	mut state := unsafe { fake_state(resource) }
	state.logs << message.clone()
}

fn fake_backend(state &arc.Arc[directwrite.FakeState]) Backend {
	return Backend{ resource: NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: backend_release }, call: fake_call, log: fake_log }
}

fn (state &FakeState) handle(id u64) arc.Arc[directwrite.NativeHandle] {
	return state.handles[int(id) - 1].clone()
}

fn (state &FakeState) with_handle(id u64) NativeReply {
	return NativeReply{ handles: [state.handle(id)] }
}

fn (state &FakeState) draws() []NativeGlyphRun {
	if runs := state.draw_runs[state.current_text] { return runs.clone() }
	return []NativeGlyphRun{}
}

fn (state &FakeState) bytes(id u64, count u32, texture NativeTexture) []u8 {
	if bytes := state.texture_bytes[id] { return bytes.clone() }
	return if texture == .cleartype_3x1 {
		[u8(10), 20, 30, 40, 50, 60]
	} else {
		[]u8{len: int(count), init: u8((index + 1) * 10)}
	}
}

fn fake_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { fake_state(resource) }
	state.calls << call.clone()
	match call.op {
		.create_factory { return state.with_handle(1) }
		.create_loader { return state.with_handle(2) }
		.create_font_set_builder { return state.with_handle(3) }
		.register_loader {}
		.unregister_loader { state.unregistered++ }
		.default_locale { return NativeReply{ wide: [u16(101), 110, 45, 71, 66] } }
		.font_smoothing { return NativeReply{ boolean: true } }
		.icon_title_font {
			text := 'UI Face'
			return NativeReply{ wide: encode_utf16(&text) }
		}
		.system_font_collection {
			if state.fail_system { return error('system collection failed') }
			return state.with_handle(4)
		}
		.create_font_set { return state.with_handle(5) }
		.collection_from_set { return state.with_handle(6) }
		.font_set { return state.with_handle(7) }
		.matching_fonts {
			state.last_family = call.text.clone()
			if state.matching_failures > 0 {
				state.matching_failures--
				return error('font not yet installed')
			}
			if call.text == 'missing' { return error('missing fallback family') }
			return state.with_handle(8)
		}
		.font_count { return NativeReply{ count: 1 } }
		.face_reference { return state.with_handle(9) }
		.create_font_face { return state.with_handle(10) }
		.create_typography { return state.with_handle(11) }
		.create_fallback_builder { return state.with_handle(12) }
		.create_fallback { return state.with_handle(13) }
		.system_fallback { return state.with_handle(14) }
		.unicode_range_count {
			return NativeReply{ count: if state.last_family == 'empty' { u32(0) } else { u32(2) } }
		}
		.unicode_ranges {
			return NativeReply{ ranges: [UnicodeRange{ first: 0, last: 127 },
				UnicodeRange{ first: 0x2000, last: 0x2200 }] }
		}
		.memory_font_reference { return state.with_handle(15) }
		.create_text_format { return state.with_handle(16) }
		.create_text_layout {
			state.current_text = utf16_lossy(&call.wide)
			return state.with_handle(17)
		}
		.resolve_family { return NativeReply{ text: call.text.clone() } }
		.font_weight { return NativeReply{ integer: 400 } }
		.font_style { return NativeReply{ integer: 0 } }
		.font_metrics {
			return NativeReply{ metrics: NativeFontMetrics{ units_per_em: 1000, ascent: 800, descent: 200, line_gap: 20, glyph_left: -10, glyph_bottom: -200, glyph_right: 900, glyph_top: 800 } }
		}
		.glyph_metrics {
			return NativeReply{ glyph_metrics: NativeGlyphMetrics{ advance_width: 700, advance_height: 1000, left_side_bearing: 10, right_side_bearing: 20, top_side_bearing: 100, bottom_side_bearing: 200, vertical_origin_y: 800 } }
		}
		.line_metrics {
			return NativeReply{ line_metrics: [NativeLineMetrics{ baseline: 8, height: 10 }] }
		}
		.draw_layout { return NativeReply{ glyph_runs: state.draws() } }
		.recommended_rendering {
			return NativeReply{ rendering: RenderingMode{ rendering: .outline, grid_fit: .enabled } }
		}
		.glyph_analysis {
			id := if call.run.glyph_ids.len > 0 && call.run.glyph_ids[0] == 20 {
				u64(21)
			} else if call.run.glyph_ids.len > 0 && call.run.glyph_ids[0] == 21 {
				u64(22)
			} else {
				u64(18)
			}
			return state.with_handle(id)
		}
		.translate_color_run {
			if !state.color_enabled {
				return error_with_code('no color', int(NativeErrorCode.no_color))
			}
			state.color_index = 0
			return state.with_handle(19)
		}
		.color_move_next {
			state.color_index++
			return NativeReply{ boolean: state.color_index <= state.color_runs.len }
		}
		.color_current {
			return NativeReply{ color_runs: [state.color_runs[state.color_index - 1].clone()] }
		}
		.alpha_texture_bounds {
			return NativeReply{ bounds: state.texture_bounds[call.target] or { DeviceBounds{ size: DeviceSize{ width: 2, height: 1 } } } }
		}
		.alpha_texture {
			return NativeReply{ bytes: state.bytes(call.target, call.count, call.texture) }
		}
		.glyph_indices { return NativeReply{ count: if call.index == 32 { u32(3) } else { u32(7) } } }
		.is_color_font { return NativeReply{ boolean: state.color_font } }
		.cast_face3 { return state.with_handle(call.target) }
		.family_names, .family { return state.with_handle(20) }
		.family_count { return NativeReply{ count: 1 } }
		.find_locale_name { return NativeReply{ boolean: call.text == 'en-US', count: 0 } }
		.string_length { return NativeReply{ count: 8 } }
		.get_string {
			text := 'TestFont'
			mut wide := encode_utf16(&text)
			wide << u16(0)
			return NativeReply{ wide: wide }
		}
		.hit_test_text_position { return NativeReply{ number: 8 } }
		.renderer_font_info { return NativeReply{} }
		.add_fallback_mapping, .add_fallback_mappings, .add_font_feature, .builder_add_font_file,
		.set_font_fallback, .set_typography, .set_font_collection, .set_font_family,
		.set_font_size,
		.set_font_style, .set_font_weight {
		}
	}
	return NativeReply{}
}

fn select_test_font(system &DirectWriteTextSystem) FontId {
	return system.font_id(&Font{ family: 'TestFont' }) or { panic(err) }
}

fn callback_run(state &FakeState, face u64, ids []u16, advances []f32, clusters []u16, position u32) NativeGlyphRun {
	return NativeGlyphRun{ face: state.handle(face), glyph_count: ids.len, glyph_ids: ids, advances: advances, offsets: []GlyphOffset{len: ids.len}, cluster_map: clusters, text_length: clusters.len, text_position: position }
}

fn test_unicode_indices_clusters_and_nullable_arrays() {
	text := 'a😀éz'
	mut converter := new_string_index_converter(&text)
	converter.advance_to_utf16_ix(1)
	assert converter.utf8_ix == 1 && converter.utf16_ix == 1
	converter.advance_to_utf16_ix(3)
	assert converter.utf8_ix == 5 && converter.utf16_ix == 3
	converter.advance_to_utf8_ix(7)
	assert converter.utf8_ix == 7 && converter.utf16_ix == 4
	converter.advance_to_utf16_ix(99)
	assert converter.utf8_ix == text.len && converter.utf16_ix == 5
	clusters := [u16(0), 0, 2, 3, 3]
	mut analyzer := new_cluster_analyzer(&clusters, 5)
	assert analyzer.next() == ?Cluster(Cluster{ utf16_len: 2, glyph_count: 2 })
	assert analyzer.next() == ?Cluster(Cluster{ utf16_len: 1, glyph_count: 1 })
	assert analyzer.next() == ?Cluster(Cluster{ utf16_len: 2, glyph_count: 2 })
	assert analyzer.next() == none
	message := 'null data'
	assert slice_from_nullable(true, 0, 0, &message) or { panic(err) } == 0
	mut failed := false
	slice_from_nullable(true, 1, 0, &message) or {
		failed = true
		assert err.code() == int(NativeErrorCode.invalid_argument)
		0
	}
	assert failed
	assert utf16_lossy(&[u16(0xd800), 65, 0xdc00]) == '�A�'
}

fn test_color_compositing_clipping_and_gamma() {
	mut bitmap := new_color_bitmap(DeviceSize{ width: 2, height: 1 })
	coverage := [u8(255), 255]
	correction := FontCorrection{}
	assert bitmap.composite(Color{ b: 1, a: 1 }, DeviceBounds{ size: DeviceSize{ width: 2, height: 1 } }, &coverage, &correction)
	assert bitmap.composite(Color{ r: 1, a: 0.5 }, DeviceBounds{ origin: DevicePoint{ x: -1 }, size: DeviceSize{ width: 2, height: 1 } }, &coverage, &correction)
	assert bitmap.into_straight_bgra() == [u8(128), 0, 128, 255, 255, 0, 0, 255]
	assert to_unorm8(-1) == 0 && to_unorm8(2) == 255 && to_unorm8(0.5) == 128
	assert math.abs(enhance_contrast(0.5, 1) - f32(2.0 / 3)) < 0.00001
	assert apply_alpha_correction(0.5, 0.5, [f32(0), 0, 0, 0]!) == 0.5
	mut invalid := new_color_bitmap(DeviceSize{ width: 2, height: 1 })
	short := [u8(255)]
	assert !invalid.composite(Color{ a: 1 }, DeviceBounds{ size: DeviceSize{ width: 2, height: 1 } }, &short, &correction)
}

fn test_font_cache_features_fallbacks_and_exact_owner_release() {
	state := new_fake()
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	monitor := state.get().counters[9].clone()
	assert state.get().handles[9].strong_count() == 1
	font := Font{ family: '.SystemUIFont', features: [Feature{ tag: 'liga', value: 0 },
		Feature{ tag: 'ss01', value: 1 }], fallbacks: FontFallbacks{ families: [
		'missing',
		'empty',
		'Fallback',
	] } }
	id := system.font_id(&font) or { panic(err) }
	assert id.value == 0 && state.get().handles[9].strong_count() == 2
	count := state.get().calls.len
	assert system.font_id(&font) or { panic(err) } == id
	assert state.get().calls.len == count
	mut features := []NativeFeature{}
	mut mappings := 0
	mut used_ui_family := false
	for i in 0 .. state.get().calls.len {
		call := &state.get().calls[i]
		if call.op == .add_font_feature { features << call.feature }
		if call.op == .add_fallback_mapping {
			mappings++
			assert call.ranges.len == 2 && call.number == 1
		}
		if call.op == .matching_fonts && call.text == 'UI Face' { used_ui_family = true }
	}
	liga := 'liga'
	assert features.len == 4 && features[1] == make_direct_write_feature(&liga, 0) or { panic(err) }
	assert mappings == 1 && used_ui_family
	drop_owned(system)
	assert state.get().unregistered == 1 && state.get().backend_released == 1
	for i in 0 .. state.get().handles.len {
		assert state.get().handles[i].strong_count() == 1
	}
	assert monitor.get().count == 0
	drop_owned(state)
	assert monitor.get().count == 1
}

fn test_font_refresh_loading_names_and_metrics() {
	state := new_fake()
	{
		mut data := unsafe { state.get() }
		data.matching_failures = 2
	}
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	id := select_test_font(&system)
	mut refreshed := false
	for i in 0 .. state.get().calls.len {
		if state.get().calls[i].op == .system_font_collection && state.get().calls[i].update {
			refreshed = true
		}
	}
	assert refreshed
	system.add_fonts([[u8(1), 2], [u8(3)]]) or { panic(err) }
	assert system.all_font_names() == ['TestFont', 'TestFont']
	metrics := system.font_metrics(id) or { panic(err) }
	assert metrics.units_per_em == 1000 && metrics.descent == -200 && metrics.bounding_box.size.width == 910
	bounds := system.typographic_bounds(id, GlyphId{}) or { panic(err) }
	assert bounds == Bounds{ origin: Point{ x: 10, y: 0 }, size: Size{ width: 670, height: 700 } }
	assert system.advance(id, GlyphId{}) or { panic(err) } == Size{ width: 700 }
	assert system.glyph_for_char(id, `a`) == ?GlyphId(GlyphId{ value: 7 })
	assert system.recommended_rendering_mode(id, 12) == .subpixel
}

fn test_separator_layout_merging_and_ligature_boundaries() {
	state := new_fake()
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	id := select_test_font(&system)
	{
		mut data := unsafe { state.get() }
		data.draw_runs['a\u2028'] = [callback_run(data, 10, [u16(1)], [f32(5)], [u16(0), 1], 0)]
		data.draw_runs['b'] = [callback_run(data, 10, [u16(2)], [f32(7)], [u16(0)], 0)]
	}
	text := 'a\u2028b'
	runs := [FontRun{ len: 4, font_id: id }, FontRun{ len: 1, font_id: id }]
	layout := system.layout_line(&text, 10, &runs)
	assert layout.width == 12 && layout.len == 5 && layout.ascent == 8 && layout.descent == 2
	assert layout.runs.len == 1 && layout.runs[0].glyphs.len == 2
	assert layout.runs[0].glyphs[1].index == 4 && layout.runs[0].glyphs[1].position.x == 5
	second := 'abcd'
	split := [FontRun{ len: 1, font_id: id }, FontRun{ len: 1, font_id: id },
		FontRun{ len: 1, font_id: id }, FontRun{ len: 1, font_id: id }]
	_ := system.layout_line(&second, 10, &split)
	mut sizes := []f32{}
	for i in 0 .. state.get().calls.len {
		if state.get().calls[i].op == .set_font_size { sizes << state.get().calls[i].number }
	}
	assert sizes == [math.nextafter32(10, f32(math.inf(1))), f32(10),
		math.nextafter32(10, f32(math.inf(1)))]
}

fn test_glyph_clusters_tabs_and_native_fallback_face_cache() {
	state := new_fake()
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	id := select_test_font(&system)
	text := 'a😀\t'
	{
		mut data := unsafe { state.get() }
		data.draw_runs[text] = [
			NativeGlyphRun{ face: data.handle(99), glyph_count: 2, glyph_ids: [
				u16(10),
				11,
			], advances: [
				f32(3),
				4,
			], offsets: [
				GlyphOffset{ advance: 1, ascender: 2 },
				GlyphOffset{},
			], cluster_map: [
				u16(0),
				1,
				1,
			], text_length: 3 },
			NativeGlyphRun{ face: data.handle(99), glyph_count: 0, text: [u16(9)], text_length: 1, text_position: 3 },
		]
	}
	runs := [FontRun{ len: text.len, font_id: id }]
	layout := system.layout_line(&text, 12, &runs)
	assert layout.width == 15 && layout.runs.len == 2
	assert layout.runs[0].glyphs[0].position == Point{ x: 1, y: -2 }
	assert layout.runs[0].glyphs[1].index == 1
	assert layout.runs[1].glyphs[0].index == 5 && layout.runs[1].glyphs[0].id.value == 3 && layout.runs[1].glyphs[0].position.x == 7
	guard := system.state.get().borrow_mut()
	assert guard.data.face_ids[u64(99)] == id
	drop_owned(guard)
}

fn test_monochrome_subpixel_and_emoji_fallback_rasterization() {
	state := new_fake()
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	id := select_test_font(&system)
	params := RenderGlyphParams{ font_id: id, glyph_id: GlyphId{ value: 7 }, font_size: 10, subpixel_rendering: true, subpixel_x: 2 }
	bounds := system.glyph_raster_bounds(&params) or { panic(err) }
	pixels := system.rasterize_glyph(&params, bounds) or { panic(err) }
	assert pixels.data == [u8(10), 20, 30, 0, 40, 50, 60, 0]
	emoji := RenderGlyphParams{ font_id: id, glyph_id: GlyphId{ value: 7 }, font_size: 10, is_emoji: true }
	fallback := system.rasterize_glyph(&emoji, bounds) or { panic(err) }
	assert fallback.data == [u8(0), 0, 0, 10, 0, 0, 0, 20]
	mut normalized := false
	for i in 0 .. state.get().calls.len {
		call := &state.get().calls[i]
		if call.op == .glyph_analysis && call.antialias == .cleartype {
			assert call.rendering.rendering == .natural_symmetric && call.run.origin.x == 0.5
			normalized = true
		}
	}
	assert normalized
}

fn test_color_layer_filter_union_and_bgra_composition() {
	state := new_fake()
	system := new_text_system(fake_backend(&state)) or { panic(err) }
	id := select_test_font(&system)
	{
		mut data := unsafe { state.get() }
		data.color_enabled = true
		data.color_runs = [
			NativeColorRun{ run: callback_run(data, 10, [u16(20)], [f32(0)], [u16(0)], 0), formats: [.truetype] },
			NativeColorRun{ run: callback_run(data, 10, [u16(20)], [f32(0)], [u16(0)], 0), formats: [.truetype,
				.colr], color: Color{ b: 1, a: 1 } },
			NativeColorRun{ run: callback_run(data, 10, [u16(21)], [f32(0)], [u16(0)], 0), formats: [.colr], color: Color{ r: 1, a: 0.5 } },
		]
		data.texture_bounds[21] = DeviceBounds{ size: DeviceSize{ width: 2, height: 1 } }
		data.texture_bounds[22] = DeviceBounds{ origin: DevicePoint{ x: 1 }, size: DeviceSize{ width: 1, height: 1 } }
		data.texture_bytes[21] = [u8(255), 255]
		data.texture_bytes[22] = [u8(255)]
	}
	params := RenderGlyphParams{ font_id: id, glyph_id: GlyphId{ value: 7 }, font_size: 10, is_emoji: true }
	bounds := system.glyph_raster_bounds(&params) or { panic(err) }
	assert bounds == DeviceBounds{ size: DeviceSize{ width: 2, height: 1 } }
	pixels := system.rasterize_glyph(&params, bounds) or { panic(err) }
	assert pixels.data == [u8(255), 0, 0, 255, 128, 0, 128, 255]
	assert state.get().handles[20].strong_count() == 1 && state.get().handles[21].strong_count() == 1
}

fn test_constructor_error_unregisters_loader_and_missing_dependency_is_explicit() {
	state := new_fake()
	{
		mut data := unsafe { state.get() }
		data.fail_system = true
	}
	if created := new_text_system(fake_backend(&state)) {
		drop_owned(created)
		panic('expected failed initialization')
	} else {
		assert err.msg().contains('Failed to get system font collection')
	}
	assert state.get().unregistered == 1 && state.get().backend_released == 1
	for i in 0 .. state.get().handles.len {
		assert state.get().handles[i].strong_count() == 1
	}
	if created := new_text_system(Backend{}) {
		drop_owned(created)
		panic('expected missing dependency')
	} else {
		assert err.msg().contains('create_factory')
	}
}
