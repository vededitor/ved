// vtest vflags: -ownership
module appletext

import sync.arc
import modules.project.lsplogstore as native
import math

struct FaceSpec implements IClone {
	id           u64
	full_name    string
	ps           ?string
	has_m        bool = true
	valid_traits bool = true
	weight       f32  = 400
}

struct RunSpec implements IClone {
	ps        string
	glyphs    []u32
	positions []Point
	indices   []i64
}

struct AttributeCall {
	range Utf16Range
	size  f32
}

struct FakeData {
mut:
	specs                 []FaceSpec
	memory_found          bool
	descriptors_available bool = true
	selected_families     []string
	memory_calls          int
	system_calls          int
	memory_family_calls   int
	best_calls            int
	applied               []FontKey
	added_fonts           int
	bytes                 []arc.Arc[[]u8]
	warnings              []string
	errors                []string
	raster_configs        []RasterConfig
	attribute_length      int
	attribute_calls       []AttributeCall
	runs                  []RunSpec
	drop_initial_bom      bool
	fail_embedded         bool
	fail_load             bool
	preference_calls      int
}

struct SharedFakeData {
mut:
	value shared FakeData
}

struct TestBackend {
	state    arc.Arc[SharedFakeData] @[required]
	released arc.Atomic[u64]         @[required]
}

fn new_backend() TestBackend {
	return TestBackend{ state: arc.new(SharedFakeData{}), released: arc.new_atomic(u64(0)) }
}

fn (backend &TestBackend) clone() TestBackend {
	return TestBackend{ state: backend.state.clone(), released: backend.released.clone() }
}

fn (backend &TestBackend) handle(id u64) native.Entity {
	released := backend.released.clone()
	state_owner := backend.state.clone()
	return native.new_entity(id, fn [released, state_owner] (value u64) {
		released.add(value)
		if value == 1001 {
			state := state_owner.get()
			lock state.value {
				state.value.bytes = []arc.Arc[[]u8]{}
			}
		}
	})
}

fn (backend &TestBackend) new_memory_source() native.Entity { return backend.handle(1001) }

fn (backend &TestBackend) new_system_source() native.Entity { return backend.handle(1002) }

fn (backend &TestBackend) all_families_collection() native.Entity { return backend.handle(2000) }

fn (backend &TestBackend) matching_descriptors(_ &native.Entity) ?DescriptorArray {
	state := backend.state.get()
	rlock state.value {
		if !state.value.descriptors_available { return none }
	}
	return DescriptorArray{
		owner:       backend.handle(2001)
		descriptors: [
			FontDescriptor{ owner: backend.handle(2100) },
			FontDescriptor{ owner: backend.handle(2101) },
		]
	}
}

fn (backend &TestBackend) copy_attribute(descriptor &FontDescriptor, key &string) ?NativeAttribute {
	assert *key == 'kCTFontFamilyNameAttribute'
	if descriptor.owner.id() == 2101 { return none }
	return NativeAttribute{ owner: backend.handle(3000), kind: .string_value, text: 'System family' }
}

fn (backend &TestBackend) memory_families(_ &native.Entity) ![]string {
	state := backend.state.get()
	lock state.value {
		state.value.memory_family_calls++
	}
	return ['Memory family']
}

fn (backend &TestBackend) font_from_embedded(bytes arc.Arc[[]u8]) !FontHandle {
	state := backend.state.get()
	lock state.value {
		if state.value.fail_embedded { return error('invalid embedded bytes') }
		state.value.bytes << bytes
	}
	return FontHandle{ owner: backend.handle(11) }
}

fn (backend &TestBackend) font_from_memory(bytes arc.Arc[[]u8], index u32) !FontHandle {
	assert index == 0
	state := backend.state.get()
	lock state.value {
		state.value.bytes << bytes
	}
	return FontHandle{ owner: backend.handle(12) }
}

fn (backend &TestBackend) add_memory_fonts(_ &native.Entity, fonts []FontHandle) ! {
	state := backend.state.get()
	lock state.value {
		state.value.added_fonts += fonts.len
	}
}

fn (backend &TestBackend) select_memory_family(_ &native.Entity, name &string) ![]FontHandle {
	state := backend.state.get()
	lock state.value {
		state.value.memory_calls++
		state.value.selected_families << name.clone()
		if !state.value.memory_found { return error('not in memory') }
		mut handles := []FontHandle{}
		for spec in state.value.specs { handles << FontHandle{ owner: backend.handle(spec.id) } }
		return handles
	}
}

fn (backend &TestBackend) select_system_family(_ &native.Entity, _ &string) ![]FontHandle {
	state := backend.state.get()
	lock state.value {
		state.value.system_calls++
		mut handles := []FontHandle{}
		for spec in state.value.specs { handles << FontHandle{ owner: backend.handle(spec.id) } }
		return handles
	}
}

fn fixture_metrics() Metrics {
	return Metrics{ units_per_em: 1000, ascent: 800, descent: -200, line_gap: 50, underline_position: -100, underline_thickness: 30, cap_height: 700, x_height: 500, bounding_box: Rect{ x: -2, y: -3, width: 8, height: 10 } }
}

fn (backend &TestBackend) load_font(handle &FontHandle) !FontFace {
	state := backend.state.get()
	rlock state.value {
		if state.value.fail_load { return error('font loading failed') }
		for i in 0 .. state.value.specs.len {
			if state.value.specs[i].id != handle.owner.id() { continue }
			spec := &state.value.specs[i]
			ps := if name := spec.ps { ?string(name.clone()) } else { none }
			return FontFace{
				owner:              backend.handle(spec.id)
				full_name:          spec.full_name.clone()
				postscript_name:    ps
				properties:         FontProperties{ weight: spec.weight }
				metrics:            fixture_metrics()
				traits_are_numbers: [
					spec.valid_traits,
					true,
					true,
					true,
				]!
			}
		}
	}
	return error('font not found')
}

fn (backend &TestBackend) apply_features(font FontFace, features &FontFeatures, fallbacks ?FontFallbacks) !FontFace {
	state := backend.state.get()
	lock state.value {
		state.value.applied << FontKey{ features: features.clone(), fallbacks: fallbacks }
	}
	return font
}

fn (backend &TestBackend) best_match(properties &[]FontProperties, requested FontProperties) !int {
	state := backend.state.get()
	lock state.value {
		state.value.best_calls++
	}
	if properties.len == 0 { return error('no matching fonts') }
	mut best := 0
	for i in 1 .. properties.len {
		if math.abs((*properties)[i].weight - requested.weight) < math.abs((*properties)[best].weight - requested.weight) {
			best = i
		}
	}
	return best
}

fn (_ &TestBackend) typographic_bounds(_ &FontFace, _ u32) !Rect {
	return Rect{ x: -2, y: -3, width: 8, height: 10 }
}

fn (_ &TestBackend) advance(_ &FontFace, _ u32) !Vector2 { return Vector2{ x: 8, y: 0 } }

fn (backend &TestBackend) glyph_for_char(font &FontFace, _ rune) ?u32 {
	state := backend.state.get()
	rlock state.value {
		for spec in state.value.specs {
			if spec.id == font.owner.id() {
				if spec.has_m { return 7 }
				return none
			}
		}
	}
	return 7
}

fn (backend &TestBackend) font_from_native(font &NativeFont) FontFace {
	return FontFace{
		owner:              font.owner.clone()
		full_name:          font.postscript_name.clone()
		postscript_name:    font.postscript_name.clone()
		metrics:            fixture_metrics()
		traits_are_numbers: [
			true,
			true,
			true,
			true,
		]!
	}
}

fn (_ &TestBackend) raster_bounds(_ &FontFace, _ u32, _ f32, scale f32, hinting HintingOptions, rasterization RasterizationOptions) !RectI {
	assert scale > 0 && hinting == .none && rasterization == .grayscale_aa
	return RectI{ x: -2, y: -5, width: 2, height: 3 }
}

fn (backend &TestBackend) draw_glyph(_ &FontFace, config &RasterConfig, mut bytes []u8) ! {
	state := backend.state.get()
	lock state.value {
		state.value.raster_configs << *config
	}
	if config.color_space == .rgb {
		for i := 0; i + 4 <= bytes.len; i += 4 {
			bytes[i] = 32
			bytes[i + 1] = 64
			bytes[i + 2] = 96
			bytes[i + 3] = 128
		}
	} else {
		for i in 0 .. bytes.len { bytes[i] = 7 }
	}
}

fn (backend &TestBackend) new_attributed_string() native.Entity {
	state := backend.state.get()
	lock state.value {
		state.value.attribute_length = 0
		state.value.attribute_calls = []AttributeCall{}
	}
	return backend.handle(4000)
}

fn (backend &TestBackend) attribute_length(_ &native.Entity) int {
	state := backend.state.get()
	rlock state.value {
		return state.value.attribute_length
	}
}

fn (backend &TestBackend) append_text(_ &native.Entity, text &string, range Utf16Range) {
	state := backend.state.get()
	lock state.value {
		assert range.start == state.value.attribute_length && range.len == 0
		for ch in text.runes() {
			if state.value.drop_initial_bom && state.value.attribute_length == 0 && ch == 0xfeff {
				continue
			}
			state.value.attribute_length += if ch > 0xffff { 2 } else { 1 }
		}
	}
}

fn (backend &TestBackend) set_font_attribute(_ &native.Entity, range Utf16Range, _ &FontFace, font_size f32) {
	state := backend.state.get()
	lock state.value {
		state.value.attribute_calls << AttributeCall{ range: range, size: font_size }
	}
}

fn (backend &TestBackend) shape_line(_ &native.Entity) NativeLine {
	state := backend.state.get()
	mut runs := []NativeGlyphRun{}
	rlock state.value {
		for spec in state.value.runs {
			runs << NativeGlyphRun{ font: [NativeFont{ owner: backend.handle(5000), postscript_name: spec.ps.clone() }], glyph_count: i64(spec.glyphs.len), glyphs: spec.glyphs.clone(), positions: spec.positions.clone(), string_indices: spec.indices.clone() }
		}
	}
	return NativeLine{ owner: backend.handle(5001), runs: runs, width: 42.5 }
}

fn (backend &TestBackend) font_smoothing_preference() ?NativeAttribute {
	state := backend.state.get()
	lock state.value {
		state.value.preference_calls++
	}
	return none
}

fn (_ &TestBackend) hsla_to_rgba(color Hsla) Rgba {
	return Rgba{ r: color.l, g: color.l, b: color.l, a: color.a }
}

fn (backend &TestBackend) warn(message &string) {
	state := backend.state.get()
	lock state.value {
		state.value.warnings << message.clone()
	}
}

fn (backend &TestBackend) log_error(message &string) {
	state := backend.state.get()
	lock state.value {
		state.value.errors << message.clone()
	}
}

fn prepare_one_font(backend &TestBackend) {
	state := backend.state.get()
	lock state.value {
		state.value.specs = [FaceSpec{ id: 1, full_name: 'Regular', ps: 'RegularPS' }]
	}
}

fn test_family_filters_duplicates_and_reloads_for_feature_keys() {
	backend := new_backend()
	state := backend.state.get()
	lock state.value {
		state.value.specs = [FaceSpec{ id: 1, full_name: 'Regular', ps: 'Shared' },
			FaceSpec{ id: 2, full_name: 'Duplicate', ps: 'Shared' },
			FaceSpec{ id: 3, full_name: 'Missing m', ps: 'NoM', has_m: false },
			FaceSpec{ id: 4, full_name: 'Segoe Fluent Icons', ps: 'Icons', has_m: false, weight: 900 },
			FaceSpec{ id: 5, full_name: 'Bad traits', ps: 'Bad', valid_traits: false },
			FaceSpec{ id: 6, full_name: 'No name' }]
	}
	system := new_apple_text_system(backend.clone())
	first := Font{ family: '.SystemUIFont' }
	assert system.font_id(&first)!.value == 0
	assert system.font_id(&first)!.value == 0
	bold := Font{ family: '.SystemUIFont', weight: 900 }
	assert system.font_id(&bold)!.value == 1
	variant := Font{ family: '.SystemUIFont', features: FontFeatures{ values: [FontFeature{ tag: 'liga', value: 0 }] }, fallbacks: FontFallbacks{ families: ['Fallback'] } }
	assert system.font_id(&variant)!.value == 2
	rlock state.value {
		assert state.value.memory_calls == 2 && state.value.system_calls == 2
		assert state.value.best_calls == 3
		assert state.value.selected_families == ['.AppleSystemUIFont', '.AppleSystemUIFont']
		assert state.value.warnings.len == 6 && state.value.errors.len == 2
		assert state.value.applied[6].fallbacks?.families == ['Fallback']
		assert state.value.applied[11].fallbacks?.families == ['Fallback']
	}
	// Each family load releases all six input handles and the four rejected faces.
	assert backend.released.load() == 2 * (1 + 2 + 3 + 4 + 5 + 6 + 2 + 3 + 5 + 6)
}

fn test_family_load_error_releases_current_and_unprocessed_handles() {
	backend := new_backend()
	state := backend.state.get()
	lock state.value {
		state.value.specs = [FaceSpec{ id: 10 }, FaceSpec{ id: 20 }, FaceSpec{ id: 30 }]
		state.value.fail_load = true
	}
	system := new_apple_text_system(backend.clone())
	font := Font{ family: 'Failure' }
	if _ := system.font_id(&font) {
		assert false
	} else {
		assert err.msg() == 'font loading failed'
	}
	assert backend.released.load() == 10 + 20 + 30
}

fn test_memory_family_and_lenient_descriptor_enumeration() {
	backend := new_backend()
	prepare_one_font(&backend)
	state := backend.state.get()
	lock state.value {
		state.value.memory_found = true
	}
	system := new_apple_text_system(backend.clone())
	font := Font{ family: '.ZedMono' }
	assert system.font_id(&font)!.value == 0
	before_enumeration := backend.released.load()
	assert system.all_font_names() == ['System family', 'Memory family']
	assert backend.released.load() - before_enumeration == 2000 + 2001 + 2100 + 2101 + 3000
	rlock state.value {
		assert state.value.system_calls == 0 && state.value.selected_families[0] == 'Lilex'
		assert state.value.memory_family_calls == 1
	}
	lock state.value {
		state.value.descriptors_available = false
	}
	assert system.all_font_names().len == 0
	assert backend.released.load() - before_enumeration == 2000 + 2001 + 2100 + 2101 + 3000 + 2000
	rlock state.value {
		assert state.value.memory_family_calls == 1
	}
}

fn rejected_font_scope(backend &TestBackend, rejection int) native.WeakEntity {
	system := new_apple_text_system(backend.clone())
	owner := backend.handle(7000)
	weak := owner.downgrade()
	font := FontFace{
		owner:              owner
		full_name:          'Rejected'
		postscript_name:    if rejection == 2 { none } else { ?string('Repeated'.clone()) }
		traits_are_numbers: [rejection != 1, true, true, true]!
	}
	family := 'Family'
	mut seen := if rejection == 3 { ['Repeated'.clone()] } else { []string{} }
	lock system.state {
		assert system.state.register_family_font(font, &family, mut seen) == none
	}
	return weak
}

fn test_rejected_font_native_owners_are_released() {
	backend := new_backend()
	state := backend.state.get()
	for rejection in 0 .. 4 {
		lock state.value {
			state.value.specs = [FaceSpec{ id: 7000, has_m: rejection != 0 }]
		}
		weak := rejected_font_scope(&backend, rejection)
		assert weak.upgrade() == none
	}
}

fn cached_native_font_scope(backend &TestBackend) native.WeakEntity {
	system := new_apple_text_system(backend.clone())
	owner := backend.handle(7001)
	weak := owner.downgrade()
	lock system.state {
		system.state.font_ids_by_postscript_name['Cached'] = FontId{ value: 7 }
		assert system.state.id_for_native_font(NativeFont{ owner: owner, postscript_name: 'Cached'.clone() }).value == 7
	}
	return weak
}

fn test_cached_native_font_releases_unused_owned_argument() {
	backend := new_backend()
	weak := cached_native_font_scope(&backend)
	assert weak.upgrade() == none
}

fn scoped_font_owners(backend &TestBackend) native.WeakEntity {
	system := new_apple_text_system(backend.clone())
	font := Font{ family: 'Family' }
	id := system.font_id(&font) or { panic(err) }
	system.add_fonts([FontBytes{ embedded: true, bytes: [u8(1), 2] }, FontBytes{
		bytes: [u8(3), 4]
	}]) or { panic(err) }
	rlock system.state {
		return system.state.fonts[id.value].owner.downgrade()
	}
}

fn test_font_memory_and_native_leases_release_with_system() {
	backend := new_backend()
	prepare_one_font(&backend)
	weak := scoped_font_owners(&backend)
	assert weak.upgrade() == none
	state := backend.state.get()
	rlock state.value {
		assert state.value.added_fonts == 2 && state.value.bytes.len == 0
	}
	assert backend.released.load() > 2003
}

fn test_embedded_font_failure_has_source_error_context() {
	backend := new_backend()
	state := backend.state.get()
	lock state.value {
		state.value.fail_embedded = true
	}
	system := new_apple_text_system(backend.clone())
	if _ := system.add_fonts([FontBytes{ embedded: true, bytes: [u8(0)] }]) {
		assert false
	} else {
		assert err.msg() == 'Could not load an embedded font.'
	}
}

fn test_raster_padding_subpixel_configuration_and_alpha_conversion() {
	backend := new_backend()
	prepare_one_font(&backend)
	system := new_apple_text_system_for_platform(backend.clone(), true)
	font := Font{ family: 'Family' }
	id := system.font_id(&font)!
	params := RenderGlyphParams{ font_id: id, glyph_id: GlyphId{ value: 65543 }, font_size: 12, scale_factor: 2, subpixel_variant: PointI{ x: 1, y: 2 }, is_emoji: true, dilation: 3 }
	assert system.glyph_raster_bounds(&params)! == BoundsI{ origin: PointI{ x: -3, y: -6 }, size: SizeI{ width: 4, height: 5 } }
	result := system.rasterize_glyph(&params, BoundsI{ origin: PointI{ x: -2, y: -5 }, size: SizeI{ width: 2, height: 3 } })!
	assert result.size == SizeI{ width: 3, height: 4 } && result.bytes.len == 48
	assert result.bytes[..4] == [u8(191), 127, 63, 128]
	state := backend.state.get()
	rlock state.value {
		config := state.value.raster_configs[0]
		assert config.translation == Point{ x: 2, y: -2 } && config.glyph_position == Point{ x: 0.125, y: 0.25 }
		assert config.bytes_per_row == 12 && config.alpha_mode == 1 && config.glyph_id == 7
		assert config.smooth_fonts && config.gray_fill == 0.75
		assert config.allows_antialiasing && config.should_antialias && config.allows_subpixel_positioning && config.should_subpixel_position
		assert !config.allows_subpixel_quantization && !config.should_subpixel_quantize
	}
	if _ := system.rasterize_glyph(&params, BoundsI{}) {
		assert false
	} else {
		assert err.msg() == 'glyph bounds are empty'
	}
}

fn test_grayscale_raster_metrics_and_rendering_policy() {
	backend := new_backend()
	prepare_one_font(&backend)
	system := new_apple_text_system_for_platform(backend.clone(), false)
	font := Font{ family: 'Family' }
	id := system.font_id(&font)!
	params := RenderGlyphParams{ font_id: id, glyph_id: GlyphId{ value: 7 }, font_size: 12, dilation: 4 }
	result := system.rasterize_glyph(&params, BoundsI{ size: SizeI{ width: 2, height: 3 } })!
	assert result.bytes == [u8(7), 7, 7, 7, 7, 7]
	assert system.font_metrics(id).bounding_box == Bounds{ origin: Point{ x: -2, y: -3 }, size: Size{ width: 8, height: 10 } }
	assert system.advance(id, GlyphId{ value: 7 })! == Size{ width: 8 }
	assert system.glyph_for_char(id, `m`)?.value == 7
	assert system.recommended_rendering_mode(id, 12) == .grayscale
	state := backend.state.get()
	rlock state.value {
		assert state.value.raster_configs[0].alpha_mode == 7 && !state.value.raster_configs[0].smooth_fonts
	}
}

fn test_layout_utf16_ranges_nudges_reverse_indices_and_emoji() {
	backend := new_backend()
	prepare_one_font(&backend)
	state := backend.state.get()
	lock state.value {
		state.value.runs = [
			RunSpec{
				ps:        'RegularPS'
				glyphs:    [u32(1), 2, 3]
				positions: [Point{ x: 1 }, Point{ x: 2 }, Point{ x: 3 }]
				indices:   [i64(3), 1, 0]
			},
			RunSpec{ ps: 'RegularPS', glyphs: [u32(4)], positions: [Point{ x: 4 }], indices: [i64(2)] },
			RunSpec{ ps: 'AppleColorEmoji', glyphs: [u32(5)], positions: [Point{ x: 5 }], indices: [i64(1)] },
		]
	}
	system := new_apple_text_system(backend.clone())
	font := Font{ family: 'Family' }
	id := system.font_id(&font)!
	text := 'A🙂é'
	font_runs := [FontRun{ font_id: id, len: 1 }, FontRun{ font_id: id, len: 0 },
		FontRun{ font_id: id, len: 4 }, FontRun{ font_id: id, len: 2 }]
	before_shaping := backend.released.load()
	line := system.layout_line(&text, 10, &font_runs)
	// Two cached-font run owners, the line, and the attributed string are transient.
	// The emoji run's font remains owned by the newly inserted font-cache entry.
	assert backend.released.load() - before_shaping == 5000 * 2 + 5001 + 4000
	assert line.len == 7 && line.width == 42.5 && line.ascent == 8 && line.descent == 2
	assert line.runs.len == 2 && line.runs[0].glyphs.len == 4
	assert line.runs[0].glyphs.map(it.index) == [5, 1, 0, 5]
	assert line.runs[1].glyphs[0].is_emoji && line.runs[1].glyphs[0].index == 1
	rlock state.value {
		assert state.value.attribute_calls.map(it.range) == [
			Utf16Range{ start: 0, len: 1 },
			Utf16Range{ start: 1, len: 0 },
			Utf16Range{ start: 1, len: 2 },
			Utf16Range{ start: 3, len: 1 },
		]
		assert state.value.attribute_calls[0].size == 10 && state.value.attribute_calls[3].size == 10
		assert state.value.attribute_calls[1].size == math.nextafter32(10, f32(math.inf(1))) && state.value.attribute_calls[2].size == state.value.attribute_calls[1].size
	}
}

fn test_ignored_bom_does_not_toggle_ligature_break_size() {
	backend := new_backend()
	prepare_one_font(&backend)
	state := backend.state.get()
	lock state.value {
		state.value.drop_initial_bom = true
	}
	system := new_apple_text_system(backend.clone())
	font := Font{ family: 'Family' }
	id := system.font_id(&font)!
	text := '\ufeffX'
	runs := [FontRun{ font_id: id, len: 3 }, FontRun{ font_id: id, len: 1 }]
	before_shaping := backend.released.load()
	_ = system.layout_line(&text, 11, &runs)
	assert backend.released.load() - before_shaping == 5001 + 4000
	rlock state.value {
		assert state.value.attribute_calls[0].range.len == 0 && state.value.attribute_calls[1].size == 11
	}
}

fn test_string_index_converter_surrogates_combining_marks_and_clone() {
	text := 'a😀e\u0301'
	mut converter := new_string_index_converter(&text)
	converter.advance_to_utf16_ix(1)
	assert converter.utf8_ix == 1
	copy := converter.clone()
	converter.advance_to_utf16_ix(2)
	assert converter.utf8_ix == 5 && converter.utf16_ix == 3
	converter.advance_to_utf16_ix(3)
	assert converter.utf8_ix == 5
	converter.advance_to_utf16_ix(4)
	assert converter.utf8_ix == 6
	converter.advance_to_utf16_ix(100)
	assert converter.utf8_ix == text.len && converter.utf16_ix == 5
	assert copy.utf8_ix == 1 && copy.utf16_ix == 1
}

fn test_smoothing_preferences_and_luminance_levels() {
	backend := new_backend()
	system := new_apple_text_system(backend.clone())
	assert system.glyph_dilation_for_color(Hsla{ l: 0 }) == 0
	assert system.glyph_dilation_for_color(Hsla{ l: 0.5 }) == 2
	assert system.glyph_dilation_for_color(Hsla{ l: 1 }) == 4
	assert !preference_allows_smoothing(&NativeAttribute{ owner: backend.handle(6100), kind: .number, number: 0 })
	assert preference_allows_smoothing(&NativeAttribute{ owner: backend.handle(6101), kind: .number, number: 1 })
	assert preference_allows_smoothing(&NativeAttribute{ owner: backend.handle(6102), kind: .number })
	assert preference_allows_smoothing(&NativeAttribute{ owner: backend.handle(6103), kind: .other })
}
