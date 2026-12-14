module gpuiimage

import sync.arc

#include "@VMODROOT/modules/gpui/gpuiimage/fixture.h"

fn C.ig_reset()
fn C.ig_get(int) int
fn C.ig_set(int, int)
fn C.ig_inc(int)

fn ig_release(id u64) { if id < 80 { C.ig_inc(int(id)) } }

fn ig_frames(count int) RenderImage {
	mut frames := []Frame{}
	for i in 0 .. count {
		frames << Frame{ size: Size{40, 20}, display_size: Size{20, 10}, delay_ms: 100 + i * 50, pixels: [u8(i)] }
	}
	return RenderImage{frames}
}

fn ig_response() ImageResponse {
	return match C.ig_get(0) {
		1 { ready(arc.new(ig_frames(C.ig_get(1)))) }
		2 { failed(error_other('bad')) }
		else { pending() }
	}
}

fn ig_resource(_ &Handle, _ &Resource, cache ?u64, watch bool) ImageResponse {
	C.ig_set(2, if watch { 1 } else { 0 })
	C.ig_set(3, int(cache or { 0 }))
	return ig_response()
}

fn ig_image(_ &Handle, _ &Image, watch bool) ImageResponse {
	C.ig_set(2, if watch { 1 } else { 0 })
	C.ig_inc(4)
	return ig_response()
}

fn ig_remove_resource(_ &Handle, _ &Resource) { C.ig_inc(5) }

fn ig_remove_image(_ &Handle, _ &Image) { C.ig_inc(6) }

fn ig_decode(_ &Handle, _ &Image) !arc.Arc[RenderImage] {
	if C.ig_get(7) == 1 { return error('decode') }
	return arc.new(ig_frames(1))
}

fn ig_read(_ &Handle, path &string) ![]u8 {
	if *path == 'bad' { return error('disk') }
	return [u8(1)]
}

fn ig_fetch(_ &Handle, uri &string, redirect bool) !HttpResponse {
	assert redirect
	if *uri == 'network' { return error('offline') }
	if *uri == 'body' { return HttpResponse{ status: 200, body_error: 'body failed' } }
	return HttpResponse{ status: C.ig_get(8), body: '  bad\u2003\r\nsecond'.bytes() }
}

fn ig_embedded(_ &Handle, path &string) !EmbeddedBytes {
	if *path == 'error' { return error('asset') }
	return EmbeddedBytes{ found: *path != 'missing', bytes: [u8(1)] }
}

fn ig_lossy(bytes &[]u8) string { return bytes.bytestr() }

fn ig_guess(_ &[]u8) ?RasterFormat {
	return match C.ig_get(9) {
		1 { RasterFormat.gif }
		2 { RasterFormat.webp }
		3 { RasterFormat.png }
		else { none }
	}
}

fn ig_gif(_ &[]u8) !RenderImage {
	C.ig_inc(10)
	return ig_frames(1)
}

fn ig_webp(_ &[]u8) !RenderImage {
	C.ig_inc(11)
	return ig_frames(2)
}

fn ig_static(_ &[]u8, format RasterFormat) !RenderImage {
	assert format == .png
	C.ig_inc(12)
	return ig_frames(1)
}

fn ig_svg(_ &Handle, _ &[]u8, scale f32) !arc.Arc[RenderImage] {
	assert scale == 1
	C.ig_inc(13)
	return arc.new(ig_frames(1))
}

fn ig_style(_ &Handle, interaction &Interactivity, _ ?u64, _ ?u64) Style {
	C.ig_inc(14)
	return interaction.base_style
}

fn ig_layout(_ &Handle, _ &Style, replacement ?u64) u64 {
	C.ig_set(15, int(replacement or { 0 }))
	return 42
}

fn ig_prepaint(_ &Handle, _ &Interactivity, _ ?u64, _ ?u64, _ &Bounds) ?u64 {
	C.ig_inc(16)
	return 9
}

fn ig_paint(_ &Handle, command &PaintImage, image &RenderImage) ! {
	assert image.frame_count() > 0
	C.ig_inc(17)
	C.ig_set(18, int(command.fitted.width))
	C.ig_set(19, int(command.fitted.height))
	C.ig_set(20, if command.grayscale { 1 } else { 0 })
	if C.ig_get(21) == 1 { return error('paint failed') }
}

fn ig_animation(_ &Handle) { C.ig_inc(22) }

fn ig_notify(_ &Handle, view u64, delay i64) Handle {
	assert view == 55
	assert delay == 200
	C.ig_inc(23)
	return handle(24, ig_release)
}

fn ig_finish_layout(_ &Handle) { C.ig_inc(25) }

fn ig_finish_prepaint(_ &Handle) { C.ig_inc(26) }

fn ig_paint_style(_ &Handle, interaction &Interactivity, _ ?u64, _ ?u64, _ &Bounds, _ ?u64) ?Style {
	C.ig_inc(27)
	if C.ig_get(28) == 1 { return none }
	return interaction.base_style
}

fn ig_finish_paint(_ &Handle) { C.ig_inc(29) }

fn ig_custom(_ &Handle, _ &Handle) ImageResponse {
	C.ig_inc(30)
	return ig_response()
}

fn ig_element_layout(_ &Handle, _ &Handle) u64 {
	C.ig_inc(31)
	return 77
}

fn ig_element_prepaint(_ &Handle, _ &Handle) { C.ig_inc(32) }

fn ig_element_paint(_ &Handle, _ &Handle) { C.ig_inc(33) }

fn ig_element(_ &Handle) Element {
	return Element{ owner: handle(34, ig_release), request_layout_fn: ig_element_layout, prepaint_fn: ig_element_prepaint, paint_fn: ig_element_paint }
}

fn ig_factory() ElementFactory {
	return ElementFactory{ owner: handle(35, ig_release), create_fn: ig_element }
}

fn ig_bindings() arc.Arc[ImageBindings] {
	return arc.new(ImageBindings{ owner: handle(36, ig_release), resource_fn: ig_resource, image_fn: ig_image, remove_resource_fn: ig_remove_resource, remove_image_fn: ig_remove_image, decode_image_fn: ig_decode, read_file_fn: ig_read, fetch_fn: ig_fetch, embedded_fn: ig_embedded, lossy_utf8_fn: ig_lossy, guess_format_fn: ig_guess, decode_gif_fn: ig_gif, decode_webp_fn: ig_webp, decode_static_fn: ig_static, svg_fn: ig_svg, effective_style_fn: ig_style, layout_fn: ig_layout, prepaint_fn: ig_prepaint, paint_fn: ig_paint, animation_frame_fn: ig_animation, notify_after_fn: ig_notify, finish_layout_fn: ig_finish_layout, finish_prepaint_fn: ig_finish_prepaint, paint_style_fn: ig_paint_style, finish_paint_fn: ig_finish_paint })
}

fn ig_window() Window { return Window{ bindings: ig_bindings(), current_view: 55 } }

fn ig_uri(value &string) bool { return value.starts_with('https:') }

fn test_sources_caches_and_decoders_are_distinct() {
	C.ig_reset()
	bindings := ig_bindings()
	uri_value := 'https:a'
	path_value := 'x'
	source := source_str(&uri_value, ig_uri)
	assert source.resource.kind == .uri
	assert source_string('asset'.clone(), ig_uri).resource.kind == .embedded
	assert source_shared_string(&uri_value, ig_uri).resource.kind == .uri
	assert source_path_ref(&path_value).resource.kind == .path
	assert source_shared_path(arc.new('owned'.clone())).resource.value == 'owned'
	source.get_data(none, bindings.get())
	assert C.ig_get(2) == 0
	source.get_data(u64(70), bindings.get())
	assert C.ig_get(2) == 1
	assert C.ig_get(3) == 70
	source.use_data(none, bindings.get())
	assert C.ig_get(2) == 1
	source.remove_asset(bindings.get())
	assert C.ig_get(5) == 1
	render := source_render(arc.new(ig_frames(2)))
	assert render.use_data(none, bindings.get()).images[0].get().frame_count() == 2
	encoded := source_image(arc.new(Image{ id: 1, bytes: [u8(8)] }))
	encoded.get_data(none, bindings.get())
	assert C.ig_get(2) == 0
	assert C.ig_get(4) == 1
	encoded.remove_asset(bindings.get())
	assert C.ig_get(6) == 1
	custom := source_custom(CustomLoader{ owner: handle(37, ig_release), load_fn: ig_custom })
	custom.get_data(none, bindings.get())
	assert C.ig_get(30) == 1
	render.remove_asset(bindings.get())
	custom.remove_asset(bindings.get())
	assert C.ig_get(5) == 1
}

fn test_animation_clamps_and_preserves_elapsed_remainder() {
	C.ig_reset()
	C.ig_set(0, 1)
	C.ig_set(1, 3)
	mut window := ig_window()
	mut value := img(source_uri('a'))
	mut state := ImgState{ frame_index: 8 }
	first := value.request_layout(u64(1), none, mut state, mut window)
	assert first.state.frame_index == 2
	assert (state.last_frame_ms or { panic('missing') }) == i64(0)
	window.now_ms = 500
	next := value.request_layout(u64(1), none, mut state, mut window)
	assert next.state.frame_index == 0
	assert (state.last_frame_ms or { panic('missing') }) == i64(200)
	assert C.ig_get(22) == 2
	window.active = false
	value.request_layout(u64(1), none, mut state, mut window)
	assert state.last_frame_ms == none
	window.active = true
	window.reduce_motion = true
	value.request_layout(u64(1), none, mut state, mut window)
	assert state.last_frame_ms == none
	assert C.ig_get(22) == 2
	window.reduce_motion = false
	state.frame_index = 2
	last := value.request_layout(none, none, mut state, mut window)
	assert last.state.frame_index == 0
	assert state.frame_index == 2
	assert C.ig_get(22) == 2
	assert C.ig_get(14) == 5
	assert C.ig_get(25) == 5
}

fn test_intrinsic_dimensions_absolute_lengths_and_cache_precedence() {
	C.ig_reset()
	C.ig_set(0, 1)
	C.ig_set(1, 1)
	mut window := ig_window()
	window.cache_stack << handle(62, ig_release)
	mut value := img(source_uri('a'))
	mut state := ImgState{}
	value.interaction.base_style.height = Length{.rems, 2}
	sized := value.request_layout(none, none, mut state, mut window)
	assert sized.computed_style.width.value == 64
	assert sized.computed_style.height.value == 2
	assert (sized.computed_style.aspect_ratio or { panic('missing') }) == f32(2)
	assert C.ig_get(3) == 62
	chosen := handle(63, ig_release)
	value.image_cache(&chosen)
	value.interaction.base_style = Style{ width: Length{.relative, 0.5}, aspect_ratio: f32(3) }
	relative := value.request_layout(none, none, mut state, mut window)
	assert relative.computed_style.height.value == 10
	assert (relative.computed_style.aspect_ratio or { panic('missing') }) == f32(3)
	assert C.ig_get(3) == 63
	value.interaction.base_style = Style{ width: Length{.pixels, 80} }
	wide := value.request_layout(none, none, mut state, mut window)
	assert wide.computed_style.height.value == 40
}

fn test_loading_delay_replacement_and_cancellation() {
	C.ig_reset()
	mut window := ig_window()
	mut value := img(source_uri('a'))
	value.with_loading(ig_factory())
	value.with_fallback(ig_factory())
	mut state := ImgState{}
	first := value.request_layout(u64(1), none, mut state, mut window)
	assert first.state.replacement.len == 0
	assert C.ig_get(23) == 1
	window.now_ms = 200
	boundary := value.request_layout(u64(1), none, mut state, mut window)
	assert boundary.state.replacement.len == 0
	window.now_ms = 201
	mut loading := value.request_layout(u64(1), none, mut state, mut window)
	assert loading.state.replacement.len == 1
	assert C.ig_get(15) == 77
	hit := value.prepaint(u64(1), none, Bounds{}, mut loading.state, &window)
	assert (hit or { panic('missing') }) == u64(9)
	assert C.ig_get(32) == 1
	value.paint(u64(1), none, Bounds{}, &loading.state, hit, mut window)
	assert C.ig_get(33) == 1
	assert C.ig_get(26) == 1
	assert C.ig_get(29) == 1
	C.ig_set(0, 2)
	failed_layout := value.request_layout(u64(1), none, mut state, mut window)
	assert failed_layout.state.replacement.len == 1
	assert state.started_loading.len == 0
	assert C.ig_get(24) == 1
	C.ig_set(0, 0)
	value.request_layout(none, none, mut state, mut window)
	assert C.ig_get(23) == 1
	value.request_layout(u64(1), none, mut state, mut window)
	C.ig_set(0, 1)
	C.ig_set(1, 1)
	value.request_layout(u64(1), none, mut state, mut window)
	assert C.ig_get(24) == 2
}

fn test_paint_fit_empty_frames_errors_and_phase_skip() {
	C.ig_reset()
	C.ig_set(0, 1)
	C.ig_set(1, 1)
	mut window := ig_window()
	mut value := img(source_uri('a'))
	value.grayscale(true)
	layout := ImgLayoutState{}
	value.paint(none, none, Bounds{0, 0, 100, 100}, &layout, none, mut window)
	assert C.ig_get(18) == 100
	assert C.ig_get(19) == 50
	assert C.ig_get(20) == 1
	value.object_fit(.cover)
	C.ig_set(21, 1)
	value.paint(none, none, Bounds{0, 0, 100, 100}, &layout, none, mut window)
	assert C.ig_get(18) == 200
	assert window.errors == ['paint failed']
	C.ig_set(1, 0)
	value.paint(none, none, Bounds{}, &layout, none, mut window)
	assert C.ig_get(17) == 2
	assert C.ig_get(29) == 3
	C.ig_set(28, 1)
	value.paint(none, none, Bounds{}, &layout, none, mut window)
	assert C.ig_get(29) == 3
	assert ObjectFit.none.get_bounds(Bounds{2, 3, 100, 100}, Size{4, 5}) == Bounds{2, 3, 4, 5}
	assert ObjectFit.scale_down.get_bounds(Bounds{0, 0, 10, 10}, Size{4, 2}) == Bounds{3, 4, 4, 2}
}

fn test_asset_load_routes_formats_and_preserves_error_context() {
	C.ig_reset()
	bindings := ig_bindings()
	for format in 1 .. 4 {
		C.ig_set(9, format)
		result := load_asset(Resource{.path, 'ok'}, bindings.get()) or { panic(err) }
		assert result.get().frame_count() > 0
	}
	assert C.ig_get(10) == 1
	assert C.ig_get(11) == 1
	assert C.ig_get(12) == 1
	C.ig_set(9, 0)
	load_asset(Resource{.embedded, 'ok'}, bindings.get()) or { panic(err) }
	assert C.ig_get(13) == 1
	C.ig_set(8, 403)
	load_asset(Resource{.uri, 'https:a'}, bindings.get()) or { assert err.msg() == 'unexpected http status for https:a: 403, body:   bad' }
	load_asset(Resource{.uri, 'network'}, bindings.get()) or { assert err.msg() == 'error: loading image asset from "network": offline' }
	load_asset(Resource{.uri, 'body'}, bindings.get()) or { assert err.msg() == 'IO error: body failed' }
	load_asset(Resource{.path, 'bad'}, bindings.get()) or { assert err.msg() == 'IO error: disk' }
	for path in ['missing', 'error'] {
		load_asset(Resource{.embedded, path.clone()}, bindings.get()) or { assert err.msg() == 'asset error: Embedded resource not found: ${path}' }
	}
	C.ig_set(7, 1)
	decode_image(arc.new(Image{}), bindings.get()) or { assert err.msg() == 'error: decode' }
}

fn test_owned_handles_and_style_factories_drop_once() {
	C.ig_reset()
	{
		owner := handle(60, ig_release)
		copy := owner.clone()
		assert copy.id() == 60
		assert C.ig_get(60) == 0
	}
	assert C.ig_get(60) == 1
	{
		mut value := img(source_path('owned'.clone()))
		value.with_fallback(ig_factory())
		value.with_fallback(ig_factory())
		assert C.ig_get(35) == 1
		value.interaction.element_id = 7
		value.interaction.source_location = 'caller'
		assert (value.id() or { panic('missing') }) == u64(7)
		assert (value.source_location() or { panic('missing') }) == 'caller'
	}
	assert C.ig_get(35) == 2
	assert extensions().len == 22
}
