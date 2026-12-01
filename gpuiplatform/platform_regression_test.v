// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module gpuiplatform

import math

__global platform_releases int

fn counted_release() { platform_releases++ }

fn counted_native_release(id u64) { platform_releases += int(id) }

fn scope_guard() {
	guard := activity_guard(once_callback(CallbackCapture{}, unsafe { static_dispatch[Unit, Unit](release_guard_dispatch) }))
	assert !isnil(&guard)
}

fn scope_native() {
	owner := native_lease(2, unsafe { static_native_release(counted_native_release) })
	clone := clone_native_lease(&owner)
	assert native_lease_count(&owner) == 2
	assert clone.id == 2
}

fn test_activity_guards_and_native_leases_release_exactly_once() {
	platform_releases = 0
	scope_guard()
	assert platform_releases == 1
	scope_native()
	assert platform_releases == 3
}

fn test_refresh_interval_rejects_unknown_and_retains_large_durations() {
	assert refresh_interval_from_hz(50) or { panic('missing') } == Duration{ nanoseconds: 20000000 }
	assert refresh_interval_from_hz(120) or { panic('missing') } == Duration{ nanoseconds: 8333333 }
	assert refresh_interval_from_hz(1e-12) or { panic('missing') } == Duration{ seconds: 1000000000000 }
	for value in [f64(0), -1, math.nan(), math.inf(1)] {
		assert refresh_interval_from_hz(value) == none
	}
	assert duration_from_secs_f64(0.5) == Duration{ nanoseconds: 500000000 }
	assert duration_from_secs_f64(1.9999999999) == Duration{ seconds: 2 }
}

fn test_window_layout_deduplicates_across_sides_and_preserves_empty_layouts() {
	input := ' close,close : maximize,close,minimize,unknown '
	layout := parse_button_layout(&input) or { panic(err) }
	assert layout.left[0].button == .close
	assert !layout.left[1].present
	assert layout.right[0].button == .maximize
	assert layout.right[1].button == .minimize
	assert !layout.right[2].present
	blank := ':'
	empty := parse_button_layout(&blank) or { panic(err) }
	assert !empty.left[0].present && !empty.right[0].present
	invalid := '\"bad\n'
	if _ := parse_button_layout(&invalid) {
		assert false
	} else {
		assert err.msg().contains('"\\"bad\\n"')
	}
	fallback := linux_default_button_layout()
	assert fallback.right[2].button == .close
}

fn test_environment_removes_old_display_values_without_touching_activation() {
	environment := GraphicalEnvironment{ wayland_display: 'wl', current_desktop: 'ubuntu:GNOME' }
	mut command := CommandEnvironment{
		variables: {
			'DISPLAY':              ':0'
			'XDG_ACTIVATION_TOKEN': 'keep'
			'XDG_CURRENT_DESKTOP':  'keep-desktop'
		}
	}
	apply_graphical_environment(&environment, mut command)
	assert command.variables['WAYLAND_DISPLAY'] == 'wl'
	assert 'DISPLAY' !in command.variables
	assert command.variables['XDG_ACTIVATION_TOKEN'] == 'keep'
	assert command.variables['XDG_CURRENT_DESKTOP'] == 'keep-desktop'
	assert environment.desktop_environment() or { '' } == 'ubuntu:GNOME'
	assert environment_compositor(&environment, CompositorFeatures{ wayland: true, x11: true }) == 'Wayland'
	assert environment_compositor(&environment, CompositorFeatures{ x11: true }) == 'headless'
}

fn test_clipboard_metadata_and_paths_keep_source_semantics() {
	item := clipboard_string_with_metadata('hello', '{"language":"V"}')
	assert clipboard_text(&item) or { '' } == 'hello'
	metadata := copy_clipboard_metadata(&item) or { panic('missing metadata') }
	assert metadata == '{"language":"V"}'
	multi := ClipboardItem{
		entries: [ClipboardEntry(ClipboardString{ text: '' }),
			ClipboardEntry(ExternalPaths{ paths: ['a', 'b'] })]
	}
	assert clipboard_text(&multi) or { '' } == 'ab'
	assert copy_clipboard_metadata(&multi) == none
	clone := clone_clipboard_item(&item)
	assert clipboard_text(&clone) or { '' } == 'hello'
	assert clipboard_text(&item) or { '' } == 'hello'
	text := clipboard_string_into_text(new_clipboard_string('owned'.to_owned()))
	assert text == 'owned'
}

fn test_mime_aliases_cursor_wire_names_and_gamma() {
	jpg := 'image/jpg'
	tif := 'image/tif'
	bad := 'image/PNG'
	assert image_format_from_mime_type(&jpg) or { panic('jpg') } == .jpeg
	assert image_format_from_mime_type(&tif) or { panic('tif') } == .tiff
	assert image_format_from_mime_type(&bad) == none
	assert ImageFormat.ico.mime_type() == 'image/ico'
	for style in cursor_styles() {
		wire := cursor_style_to_json(style)
		assert cursor_style_from_json(&wire) or { panic(err) } == style
	}
	assert cursor_style_to_json(.i_beam) == '"IBeam"'
	assert get_gamma_correction_ratios(0) == [f32(0), 0, 0, 0]!
	assert get_gamma_correction_ratios(99) == get_gamma_correction_ratios(2.2)
}

fn test_noop_text_tracks_utf8_offsets_and_utf16_glyph_widths() {
	system := NoopTextSystem{}
	text := 'a😀é'
	runs := []FontRun{}
	layout := system.layout_line(&text, 10, &runs)
	assert layout.len == 7
	assert layout.width == 24
	assert layout.runs.len == 1
	assert layout.runs[0].glyphs[0].index == 0
	assert layout.runs[0].glyphs[1].index == 1
	assert layout.runs[0].glyphs[2].index == 5
	assert layout.runs[0].glyphs[1].is_emoji
	assert !layout.runs[0].glyphs[2].is_emoji
}

struct FixtureBuilder {
mut:
	calls int
	empty bool
	fail  bool
}

fn (mut builder FixtureBuilder) build() ![]AtlasBuild {
	builder.calls++
	if builder.fail { return error('fixture builder failed') }
	if builder.empty { return []AtlasBuild{} }
	return [AtlasBuild{ size: DeviceSize{ width: 1, height: 1 }, bytes: [u8(1), 2, 3, 4] }]
}

struct FixtureBackend {
mut:
	inserted int
	removed  int
	fail     bool
}

fn (mut backend FixtureBackend) insert(kind AtlasTextureKind, size DeviceSize, bytes &[]u8) !AtlasTile {
	backend.inserted++
	if backend.fail { return error('fixture backend failed') }
	return AtlasTile{ texture_id: AtlasTextureId{ kind: kind, index: u32(backend.inserted) }, bounds: DeviceBounds{ size: size } }
}

fn (mut backend FixtureBackend) remove(tile AtlasTile) { backend.removed++ }

fn test_atlas_only_caches_success_and_removes_once() {
	mut state := new_atlas_state(FixtureBackend{})
	mut builder := FixtureBuilder{ empty: true }
	key := atlas_image_key(RenderImageParams{ image_id: 1 })
	assert atlas_get_or_insert(mut state, clone_atlas_key(&key), mut builder) or { panic(err) } == []AtlasTile{}
	builder.empty = false
	builder.fail = true
	if _ := atlas_get_or_insert(mut state, clone_atlas_key(&key), mut builder) {
		assert false
	}
	assert !atlas_contains(&state, &key)
	builder.fail = false
	state.backend.fail = true
	if _ := atlas_get_or_insert(mut state, clone_atlas_key(&key), mut builder) {
		assert false
	}
	assert !atlas_contains(&state, &key)
	state.backend.fail = false
	tiles := atlas_get_or_insert(mut state, clone_atlas_key(&key), mut builder) or { panic(err) }
	assert tiles.len == 1 && tiles[0].texture_id.kind == .polychrome
	calls := builder.calls
	builder.fail = true
	cached := atlas_get_or_insert(mut state, clone_atlas_key(&key), mut builder) or { panic(err) }
	assert cached == tiles && builder.calls == calls
	atlas_remove(mut state, &key)
	atlas_remove(mut state, &key)
	assert state.backend.removed == 1
}

fn test_headless_atlas_clones_share_state_and_allocate_distinct_ids() {
	atlas := new_headless_atlas()
	other := clone_headless_atlas(&atlas)
	mut builder := FixtureBuilder{}
	first := headless_get_or_insert(&atlas, atlas_image_key(RenderImageParams{ image_id: 1 }), mut builder) or { panic(err) }
	key := atlas_image_key(RenderImageParams{ image_id: 1 })
	assert headless_contains(&other, &key)
	second := headless_get_or_insert(&other, atlas_image_key(RenderImageParams{ image_id: 2 }), mut builder) or { panic(err) }
	assert first[0].texture_id.index == 1 && first[0].tile_id.value == 2
	assert second[0].texture_id.index == 3 && second[0].tile_id.value == 4
}

struct FixtureDecoder {
mut:
	stage int
}

fn (mut decoder FixtureDecoder) orientation() !ImageOrientation {
	assert decoder.stage == 0
	decoder.stage = 1
	return .rotate90
}

fn (mut decoder FixtureDecoder) decode_rgba() !Frame {
	assert decoder.stage == 1
	return Frame{ width: 2, height: 1, bytes: [u8(255), 0, 0, 255, 0, 0, 255, 255] }
}

struct FixtureAnimation {
mut:
	index       int
	only_errors bool
}

fn (mut decoder FixtureAnimation) next_frame() ?FrameResult {
	decoder.index++
	if decoder.index == 1 { return FrameResult{ error_message: 'bad frame' } }
	if decoder.index == 2 && !decoder.only_errors {
		return FrameResult{
			frames: [Frame{
				width:           1
				height:          1
				delay_numerator: 100
				bytes:           [
					u8(1),
					2,
					3,
					4,
				]
			}]
		}
	}
	return none
}

fn test_image_orientation_bgra_and_skipped_animation_errors() {
	mut decoder := FixtureDecoder{}
	frames := decode_static_image_from_decoder(mut decoder) or { panic(err) }
	assert frames[0].width == 1 && frames[0].height == 2
	assert frames[0].bytes == [u8(0), 0, 255, 255, 255, 0, 0, 255]
	mut animation := FixtureAnimation{}
	name := 'GIF'
	decoded := decode_animated_frames(mut animation, &name, fn (s &string) {
		assert s.contains('Skipping GIF'), *s
	}) or { panic(err) }
	assert decoded.len == 1 && decoded[0].delay_numerator == 100
	assert decoded[0].bytes == [u8(3), 2, 1, 4]
	mut errors := FixtureAnimation{ only_errors: true }
	if _ := decode_animated_frames(mut errors, &name, fn (_ &string) {}) {
		assert false
	} else {
		assert err.msg() == 'GIF could not be decoded: all frames failed'
	}
}

fn test_frame_signal_feature_gates_and_earliest_packed_time() {
	signal := new_frame_signal_at(Instant{ nanoseconds: 100 })
	$if profiler ? {
		assert capture_frame_signal(owned_callback[Unit, Instant](CallbackCapture{}, unsafe { static_dispatch[Unit, Instant](capture_103_dispatch) })) or { panic('capture') } == Instant{ nanoseconds: 103 }
		record_frame_signal(&signal, Instant{ nanoseconds: 120 }, .local_schedule)
		record_frame_signal(&signal, Instant{ nanoseconds: 110 }, .local_schedule)
		record_frame_signal(&signal, Instant{ nanoseconds: 110 }, .native_callback)
		result := take_frame_signal(&signal) or { panic('signal') }
		assert result.at.nanoseconds == 110 && result.source == .native_callback
	} $else {
		assert capture_frame_signal(owned_callback[Unit, Instant](CallbackCapture{}, unsafe { static_dispatch[Unit, Instant](capture_disabled_dispatch) })) == none
		record_frame_signal(&signal, Instant{ nanoseconds: 120 }, .local_schedule)
	}
	assert take_frame_signal(&signal) == none
}

__global platform_input_drops int
__global platform_input_replacements int

struct FixtureInput implements Drop {
	InputHandlerDefaults
mut:
	accepting  bool           = true
	preferring bool           = true
	marked     ?Range         = Range{ start: 1, end: 8 }
	selection  Utf16Selection = Utf16Selection{ range: Range{ start: 1, end: 8 } }
}

@[markused]
fn (mut input FixtureInput) drop() { platform_input_drops++ }

fn (mut input FixtureInput) selected_text_range(ignore_disabled bool, mut window InputWindow, mut app InputApp) ?Utf16Selection {
	if !ignore_disabled && !input.accepting { return none }
	return input.selection
}

fn (mut input FixtureInput) marked_text_range(mut window InputWindow, mut app InputApp) ?Range {
	return input.marked
}

fn (mut input FixtureInput) text_for_range(range Range, mut adjusted OptionalRange, mut window InputWindow, mut app InputApp) ?string {
	adjusted.value = range
	return 'slice'.to_owned()
}

fn (mut input FixtureInput) replace_text_in_range(range ?Range, text &string, mut window InputWindow, mut app InputApp) {
	assert text.len > 0
	platform_input_replacements++
}

fn (mut input FixtureInput) replace_and_mark_text_in_range(range ?Range, text &string, selection ?Range, mut window InputWindow, mut app InputApp) {
	input.marked = range
	platform_input_replacements++
}

fn (mut input FixtureInput) unmark_text(mut window InputWindow, mut app InputApp) {
	input.marked = none
}

fn (mut input FixtureInput) paste(item ClipboardItem, mut window InputWindow, mut app InputApp) {
	default_input_paste(mut input, item, mut window, mut app)
}

fn (mut input FixtureInput) bounds_for_range(range Range, mut window InputWindow, mut app InputApp) ?Bounds {
	return Bounds{ origin: Point{ x: f32(range.start), y: f32(range.start / 3) * 10 } }
}

fn (mut input FixtureInput) character_index_for_point(point Point, mut window InputWindow, mut app InputApp) ?int {
	return int(point.x)
}

fn (mut input FixtureInput) accepts_text_input(mut window InputWindow, mut app InputApp) bool {
	return input.accepting
}

fn (mut input FixtureInput) prefers_ime_for_printable_keys(mut window InputWindow, mut app InputApp) bool {
	return input.preferring
}

fn make_expired_input() PlatformInputHandler {
	owner := new_input_context(InputWindow{ focus: u64(7) }, InputApp{})
	mut handler := platform_input_with_focus(new_platform_input_handler(async_input_context(&owner), FixtureInput{ marked: Range{ start: 1, end: 8 }, selection: Utf16Selection{ range: Range{ start: 1, end: 8 } } }), 7)
	assert handler.query_accepts_focused_text_input()
	assert handler.marked_text_range() != none
	assert owner.core.strong_count() == 1
	return handler
}

fn exercise_input_context() {
	owner := new_input_context(InputWindow{ focus: u64(7) }, InputApp{})
	mut fixture := FixtureInput{ marked: Range{ start: 1, end: 8 }, selection: Utf16Selection{ range: Range{ start: 1, end: 8 } } }
	assert (fixture.marked or { panic('fixture') }).end == 8
	mut direct := InputHandler(fixture)
	mut direct_window := InputWindow{}
	mut direct_app := InputApp{}
	assert (direct.marked_text_range(mut direct_window, mut direct_app) or { panic('interface') }).end == 8
	mut handler := platform_input_with_focus(new_platform_input_handler(async_input_context(&owner), direct), 7)
	assert platform_input_drops == 0, 'early handler drop'
	assert handler.marked_text_range() != none, 'marked after construction'
	assert (handler.selected_text_range(true) or { panic('selection initial') }).range.end == 8
	assert handler.focus_id() or { 0 } == 7
	assert handler.query_accepts_focused_text_input()
	assert handler.query_prefers_ime_for_printable_keys()
	set_input_context_state(&owner, true, u64(7), true)
	assert !handler.query_prefers_ime_for_printable_keys()
	set_input_context_state(&owner, true, u64(8), false)
	assert !handler.query_accepts_focused_text_input()
	set_input_context_state(&owner, true, none, false)
	assert !handler.query_accepts_focused_text_input()
	set_input_context_state(&owner, true, u64(7), false)
	marked_probe := handler.marked_text_range() or { panic('marked') }
	assert marked_probe.start == 1 && marked_probe.end == 8, marked_probe.str()
	selection_probe := handler.selected_text_range(true) or { panic('selection') }
	assert selection_probe.range.start == 1 && selection_probe.range.end == 8, selection_probe.str()
	bounds_probe := handler.bounds_for_range(Range{ start: 8, end: 8 }) or { panic('bounds') }
	assert bounds_probe.origin.x == 8 && bounds_probe.origin.y == 20, bounds_probe.str()
	candidate := handler.ime_candidate_bounds() or { panic('candidate') }
	assert candidate.origin.x == 6 && candidate.origin.y == 20, candidate.str()
	handler.paste(clipboard_string('paste'))
	assert platform_input_replacements == 1
	set_input_context_state(&owner, false, u64(7), false)
	assert handler.query_accepts_text_input()
	assert !handler.query_accepts_focused_text_input()
	assert !handler.query_prefers_ime_for_printable_keys()
	assert handler.selected_text_range(true) == none
	handler.paste(clipboard_string('not delivered'))
	assert platform_input_replacements == 1
	assert owner.core.strong_count() == 1
}

fn exercise_expired_context() {
	mut handler := make_expired_input()
	assert handler.query_accepts_text_input()
	assert !handler.query_accepts_focused_text_input()
	assert !handler.query_prefers_ime_for_printable_keys()
	assert handler.ime_candidate_bounds() == none
	handler.paste(clipboard_string('not delivered'))
	assert platform_input_replacements == 1
}

fn test_input_weak_lifecycle_focus_chord_policy_and_composition_geometry() {
	platform_input_drops = 0
	platform_input_replacements = 0
	exercise_input_context()
	assert platform_input_drops == 1
	exercise_expired_context()
	assert platform_input_drops == 2
}

fn scope_owned_callback() {
	owner := native_lease(3, unsafe { static_native_release(counted_native_release) })
	callback := once_with_capture(capture_native(owner), unsafe { static_dispatch[Unit, Unit](check_lease_dispatch) })
	run_once(callback)
}

fn test_once_callback_releases_its_owned_capture() {
	platform_releases = 0
	scope_owned_callback()
	assert platform_releases == 3
}

struct FixtureWebp {
	animated bool
mut:
	transparent bool
	step        int
}

fn (value &FixtureWebp) has_animation() bool { return value.animated }

fn (mut value FixtureWebp) set_background_color(r u8, g u8, b u8, a u8) ! {
	assert r == 0 && g == 0 && b == 0 && a == 0
	value.transparent = true
}

fn (mut value FixtureWebp) orientation() !ImageOrientation { return .no_transforms }

fn (mut value FixtureWebp) decode_rgba() !Frame {
	return Frame{ width: 1, height: 1, bytes: [u8(9), 8, 7, 6] }
}

fn (mut value FixtureWebp) next_frame() ?FrameResult {
	assert value.transparent
	value.step++
	if value.step > 1 { return none }
	return FrameResult{
		frames: [Frame{
			width:           1
			height:          1
			delay_numerator: 25
			bytes:           [
				u8(9),
				8,
				7,
				6,
			]
		}]
	}
}

struct FixtureFactory {}

fn (mut value FixtureFactory) static_decoder(bytes &[]u8, format ImageFormat) !ImageDecoder {
	return FixtureDecoder{}
}

fn (mut value FixtureFactory) gif_decoder(bytes &[]u8) !AnimationDecoder {
	return FixtureAnimation{}
}

fn (mut value FixtureFactory) webp_decoder(bytes &[]u8) !WebpDecoder {
	return FixtureWebp{ animated: bytes.len > 0 && bytes[0] == 1 }
}

struct FixtureSvg {}

fn (value &FixtureSvg) render_single_frame(bytes &[]u8, scale f32) !SharedRenderImage {
	assert scale == 1
	return share_render_image(RenderImage{
		frames: [Frame{
			width:  1
			height: 1
			bytes:  [
				u8(30),
				20,
				10,
				255,
			]
		}]
	})
}

fn test_image_dispatcher_uses_typed_codecs_and_preserves_webp_and_svg_policy() {
	mut factory := FixtureFactory{}
	svg := SvgRenderer(FixtureSvg{})
	for format in [ImageFormat.png, .jpeg, .gif, .webp, .svg, .bmp, .tiff, .ico, .pnm] {
		image := image_from_bytes(format, [u8(1)])
		rendered := image_to_data(&image, mut factory, &svg, fn (_ &string) {}) or { panic(err) }
		data := copy_render_image(&rendered)
		assert data.frames.len == 1
		if format == .webp {
			assert data.frames[0].delay_numerator == 25
		}
		if format == .svg {
			assert data.frames[0].bytes == [u8(30), 20, 10, 255]
		}
	}
	bytes := [u8(0)]
	static_webp := decode_webp_image(&bytes, mut factory, fn (_ &string) {}) or { panic(err) }
	assert static_webp[0].bytes == [u8(7), 8, 9, 6]
	mut missing := MissingImageDecoderFactory{}
	if _ := decode_static_image(&bytes, .jpeg, mut missing) {
		assert false
	} else {
		assert err.msg().starts_with('creating image decoder:')
	}
}

__global platform_callback_calls int

fn callback_counter(mut capture CallbackCapture, _ Unit) Unit {
	platform_callback_calls += int(capture.leases[0].id)
	return Unit{}
}

fn scope_cancelled_once() {
	callback := once_callback(capture_native(native_lease(2, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Unit](callback_counter) })
	cancel_once(callback)
}

fn scope_ignored_registration() {
	callback := owned_callback[Unit, Unit](capture_native(native_lease(3, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Unit](callback_counter) })
	default_platform_on_memory_warning(callback)
}

fn scope_retained_callback_replacement() {
	mut callback := owned_callback[Unit, Unit](capture_native(native_lease(5, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Unit](callback_counter) })
	call_callback(mut callback, Unit{})
	call_callback(mut callback, Unit{})
	assert platform_callback_calls == 10
	callback = owned_callback[Unit, Unit](capture_native(native_lease(7, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Unit](callback_counter) })
	assert platform_releases == 10
	call_callback(mut callback, Unit{})
	assert platform_callback_calls == 17
}

fn scope_shared_callback() {
	callback := shared_callback[Unit, Unit](capture_native(native_lease(11, unsafe { static_native_release(counted_native_release) })), unsafe { static_shared_dispatch[Unit, Unit](shared_counter_dispatch) })
	clone := callback.clone()
	call_shared_callback(&callback, Unit{})
	call_shared_callback(&clone, Unit{})
	assert platform_callback_calls == 39
	assert platform_releases == 17
}

fn test_callback_cancellation_default_replacement_and_shared_final_release() {
	platform_releases = 0
	platform_callback_calls = 0
	scope_cancelled_once()
	assert platform_releases == 2 && platform_callback_calls == 0
	scope_ignored_registration()
	assert platform_releases == 5 && platform_callback_calls == 0
	scope_retained_callback_replacement()
	assert platform_releases == 17
	scope_shared_callback()
	assert platform_releases == 28
}

fn test_borrowed_action_callback_and_optional_result_callbacks() {
	mut callback := owned_callback[&Action, bool](CallbackCapture{ strings: ['name'] }, unsafe { static_dispatch[&Action, bool](action_dispatch) })
	action := Action{ name: 'name' }
	assert call_callback(mut callback, &action)
	mut optional := owned_callback[Point, NativeViewHit](CallbackCapture{}, unsafe { static_dispatch[Point, NativeViewHit](view_dispatch) })
	assert call_callback(mut optional, Point{ x: -1 }).value == none
	assert (call_callback(mut optional, Point{ x: 5 }).value or { panic('view') }).value == 5
}

fn test_profile_capture_drops_without_evaluation_when_disabled() {
	platform_releases = 0
	callback := owned_callback[Unit, Instant](capture_native(native_lease(13, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Instant](profile_capture_dispatch) })
	result := capture_frame_signal(callback)
	$if profiler ? {
		assert result or { panic('time') } == Instant{ nanoseconds: 13 }
	} $else {
		assert result == none
	}
	assert platform_releases == 13
}

fn release_guard_dispatch(mut _ CallbackCapture, _ Unit) Unit {
	counted_release()
	return Unit{}
}

fn check_lease_dispatch(mut capture CallbackCapture, _ Unit) Unit {
	assert capture.leases[0].id == 3
	return Unit{}
}

fn capture_103_dispatch(mut _ CallbackCapture, _ Unit) Instant {
	return Instant{ nanoseconds: 103 }
}

fn capture_disabled_dispatch(mut _ CallbackCapture, _ Unit) Instant {
	panic('must not evaluate disabled capture')
}

fn shared_counter_dispatch(capture &CallbackCapture, _ Unit) Unit {
	platform_callback_calls += int(capture.leases[0].id)
	return Unit{}
}

fn action_dispatch(mut capture CallbackCapture, arg &Action) bool {
	return arg.name == capture.strings[0]
}

fn view_dispatch(mut _ CallbackCapture, p Point) NativeViewHit {
	if p.x < 0 { return NativeViewHit{} }
	return NativeViewHit{ value: NativeViewId{ value: u64(p.x) } }
}

fn profile_capture_dispatch(mut capture CallbackCapture, _ Unit) Instant {
	$if profiler ? {
		return Instant{ nanoseconds: capture.leases[0].id }
	} $else {
		panic('disabled capture was evaluated')
	}
}

fn scope_dropped_once() {
	callback := once_callback(capture_native(native_lease(19, unsafe { static_native_release(counted_native_release) })), unsafe { static_dispatch[Unit, Unit](callback_counter) })
	assert !isnil(&callback)
}

fn test_dropping_uninvoked_callback_releases_capture() {
	platform_releases = 0
	platform_callback_calls = 0
	scope_dropped_once()
	assert platform_releases == 19
	assert platform_callback_calls == 0
}

struct ImageByteCount {
mut:
	value int
}

fn (mut reader ImageByteCount) read(image &Image) { reader.value = image.bytes.len }

struct FixtureTexture {
mut:
	value int
}

struct TextureRead {
mut:
	value int
}

fn (mut reader TextureRead) read(slot &TextureSlot[FixtureTexture]) {
	reader.value = slot.value[0].value
}

struct TextureUpdate {
mut:
	order []int
}

fn (mut visitor TextureUpdate) visit(mut value FixtureTexture) {
	visitor.order << value.value
	value.value += 1
}

fn test_scoped_shared_reads_and_texture_iteration_keep_owners_local() {
	image := share_image(image_from_bytes(.png, [u8(1), 2, 3]))
	mut reader := ImageByteCount{}
	read_shared_image(&image, mut reader)
	assert reader.value == 3
	copy := copy_shared_image(&image)
	assert copy.bytes == [u8(1), 2, 3]
	mut list := AtlasTextureList[FixtureTexture]{
		textures:  [TextureSlot[FixtureTexture]{ value: [FixtureTexture{ value: 1 }] },
			TextureSlot[FixtureTexture]{},
			TextureSlot[FixtureTexture]{ value: [FixtureTexture{ value: 3 }] }]
		free_list: [1]
	}
	mut slot_reader := TextureRead{}
	texture_at(&list, 0, mut slot_reader)
	assert slot_reader.value == 1
	mut visitor := TextureUpdate{}
	for_each_texture_mut(mut list, true, mut visitor)
	assert visitor.order == [3, 1]
	drained := drain_textures(mut list)
	assert drained[0].value[0].value == 2 && drained[2].value[0].value == 4
	assert list.textures.len == 0 && list.free_list.len == 0
}
