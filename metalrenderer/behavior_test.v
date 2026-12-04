module metalrenderer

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
	handles          []arc.Arc[metalrenderer.NativeHandle]
	calls            []NativeCall
	logs             []string
	completions      []FrameCompletion
	command_ids      []u64
	texture_sizes    map[u64]Size
	backend_releases int
	next_id          u64 = 32
	apple            bool
	unified          bool
	no_devices       bool
	no_p3            bool
	no_drawable      bool
	pixel_format     u64 = 0x34323066
	fail_plane       int = -1
	fail_cache       bool
	fail_op          []NativeOp
	empty_assets     bool
	atlas_missing    bool
	counters         []arc.Arc[metalrenderer.ReleaseCounter]
}

fn new_fake() arc.Arc[metalrenderer.FakeState] {
	mut handles := []arc.Arc[metalrenderer.NativeHandle]{}
	mut counters := []arc.Arc[metalrenderer.ReleaseCounter]{}
	for id in 1 .. 257 {
		counter := arc.new(ReleaseCounter{})
		handles << arc.new(NativeHandle{ raw: u64(id), resource: NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: native_release } })
		counters << counter
	}
	return arc.new(FakeState{ handles: handles, counters: counters, texture_sizes: {
		u64(9):  Size{ width: 20, height: 10 }
		u64(10): Size{ width: 32, height: 16 }
	} })
}

fn state_ref(resource &NativeResource) &FakeState {
	return unsafe { &FakeState(voidptr(resource.id)) }
}

fn backend_release(id u64) {
	mut state := unsafe { &FakeState(voidptr(id)) }
	state.backend_releases++
}

fn fake_log(resource &NativeResource, _ LogLevel, text &string) {
	mut state := unsafe { state_ref(resource) }
	state.logs << text.clone()
}

fn fake_assets(resource &NativeResource) !ShaderAssets {
	if state_ref(resource).empty_assets { return ShaderAssets{} }
	return ShaderAssets{ scene_header: '// fixture generated ABI header', metallib: [
		u8(77),
		84,
		76,
		66,
	] }
}

fn fake_append_path(_ &NativeResource, path &PaintedPath, mut arrays PathArrays) ! {
	arrays.paints.bytes << []u8{len: int(arrays.paints.stride), init: 1}
	arrays.curves.bytes << []u8{len: int(arrays.curves.stride), init: 2}
	arrays.tiles.bytes << []u8{len: int(arrays.tiles.stride) * path.tile_count, init: 3}
}

fn fake_depth_scale(_ &NativeResource, count int) !f32 { return f32(1) / f32(count + 1) }

fn fake_depth(_ &NativeResource, cursor u32, scale f32) !f32 { return f32(cursor) * scale }

fn fake_completed(resource &NativeResource, command u64, completion FrameCompletion) ! {
	mut state := unsafe { state_ref(resource) }
	state.command_ids << command
	state.completions << completion
}

fn fake_backend(state &arc.Arc[metalrenderer.FakeState]) Backend {
	return Backend{ resource: NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: backend_release }, call: fake_call, shader_assets: fake_assets, append_path: fake_append_path, quad_depth_scale: fake_depth_scale, quad_depth: fake_depth, completed: fake_completed, log: fake_log }
}

fn (state &FakeState) handle(id u64) arc.Arc[metalrenderer.NativeHandle] {
	return state.handles[int(id) - 1].clone()
}

fn (state &FakeState) reply_handle(id u64) NativeReply {
	return NativeReply{ handles: [state.handle(id)] }
}

fn (mut state FakeState) allocated() NativeReply {
	state.next_id++
	return state.reply_handle(state.next_id)
}

fn (mut state FakeState) complete_all() {
	for state.completions.len > 0 {
		completion := state.completions.pop()
		completion.complete()
		completion.complete()
		drop_owned(completion)
	}
	state.command_ids.clear()
}

fn (state &FakeState) count(op NativeOp) int {
	mut n := 0
	for index in 0 .. state.calls.len { if state.calls[index].op == op { n++ } }
	return n
}

fn (state &FakeState) last(op NativeOp) NativeCall {
	for index := state.calls.len - 1; index >= 0; index-- {
		if state.calls[index].op == op { return state.calls[index].clone() }
	}
	panic('missing call ${op}')
}

fn (state &FakeState) assert_baseline() {
	for index in 0 .. state.handles.len {
		assert state.handles[index].strong_count() == 1, 'handle ${index + 1} has ${state.handles[index].strong_count()} owners'
	}
}

fn fake_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { state_ref(resource) }
	state.calls << call.clone()
	if call.op in state.fail_op { return error('fixture ${call.op} failure') }
	match call.op {
		.all_devices {
			if state.no_devices { return NativeReply{} }
			return NativeReply{ devices: [
				DeviceInfo{ device: state.handle(1), removable: true, low_power: true },
				DeviceInfo{ device: state.handle(2) },
				DeviceInfo{ device: state.handle(3), low_power: true },
			] }
		}
		.system_default_device { return state.reply_handle(4) }
		.device_properties {
			return NativeReply{ unified_memory: state.unified, apple_gpu: state.apple }
		}
		.new_layer { return state.reply_handle(5) }
		.display_p3_space { return if state.no_p3 { NativeReply{} } else { state.reply_handle(6) } }
		.new_library_data, .new_library_source { return state.reply_handle(7) }
		.library_function, .new_pipeline, .new_depth_state, .new_command_queue, .new_atlas,
		.new_buffer, .new_command_buffer, .new_render_encoder, .new_blit_encoder {
			return state.allocated()
		}
		.new_cv_cache {
			if state.fail_cache { return NativeReply{ integer: -1 } }
			return state.reply_handle(8)
		}
		.new_texture {
			state.next_id++
			state.texture_sizes[state.next_id] = call.texture.size
			return state.reply_handle(state.next_id)
		}
		.texture_size {
			return NativeReply{ size: state.texture_sizes[call.target] or { Size{ width: 20, height: 10 } } }
		}
		.layer_size { return NativeReply{ float_size: FloatSize{ width: 100.2, height: 50.7 } } }
		.next_drawable {
			return if state.no_drawable { NativeReply{} } else { state.reply_handle(11) }
		}
		.drawable_texture { return state.reply_handle(9) }
		.atlas_texture {
			return if state.atlas_missing { NativeReply{} } else { state.reply_handle(10) }
		}
		.pixel_buffer_size { return NativeReply{ size: Size{ width: 64, height: 32 } } }
		.pixel_buffer_format { return NativeReply{ count: state.pixel_format } }
		.pixel_plane_size {
			return NativeReply{ size: if call.plane == 0 {
				Size{ width: 64, height: 32 }
			} else {
				Size{ width: 32, height: 16 }
			} }
		}
		.new_plane_texture {
			if int(call.plane) == state.fail_plane { return NativeReply{ integer: -7 } }
			return state.reply_handle(12 + call.plane)
		}
		.cv_metal_texture { return state.reply_handle(call.target + 2) }
		.read_texture {
			return NativeReply{ bytes: []u8{len: int(call.count), init: u8((index % 4) + 1)} }
		}
		.autorelease_pool_begin { return NativeReply{ count: 55 } }
		.wait_completed { state.complete_all() }
		.layer_device, .layer_format, .layer_colorspace, .layer_opaque, .layer_maximum_drawables,
		.layer_framebuffer_only, .layer_needs_display, .layer_autoresizing, .layer_transaction,
		.layer_drawable_size, .write_buffer, .did_modify_range, .set_viewport, .set_vertex_bytes,
		.set_vertex_buffer, .set_fragment_buffer, .set_fragment_texture, .set_pipeline,
		.set_depth_state,
		.draw_instances, .end_encoding, .commit, .wait_scheduled, .present_drawable, .present,
		.synchronize_resource, .autorelease_pool_end {
		}
	}
	return NativeReply{}
}

fn test_device_configuration_pipeline_descriptors_and_constructor_cleanup() {
	state := new_fake()
	backend := Backend{ ...fake_backend(&state), runtime_shaders: true, debug_test_support: true }
	context := new_context()
	mut renderer := new_renderer(backend, context.clone(), false, true) or { panic(err) }
	assert renderer.device.get().id() == 3
	assert renderer.layer_ptr() == 5
	assert renderer.layer() or { panic('missing layer') }.id() == 5
	assert renderer.sprite_atlas().strong_count() == 2
	assert state.get().count(.new_library_source) == 1
	assert state.get().last(.new_library_source).text.contains('fixture generated ABI header')
	assert state.get().last(.new_library_source).text.contains('opaque_quad_fragment')
	assert state.get().count(.new_pipeline) == 9
	for index in 0 .. state.get().calls.len {
		if state.get().calls[index].op != .new_pipeline { continue }
		pipeline := &state.get().calls[index].pipeline
		assert pipeline.blending == (pipeline.label != 'opaque_quads' && pipeline.label != 'native_views')
		assert pipeline.depth_format == .depth32_float
		assert pipeline.source_rgb == .source_alpha && pipeline.source_alpha == .one
		assert pipeline.destination_rgb == .one_minus_source_alpha
	}
	assert state.get().last(.layer_maximum_drawables).count == 3
	assert !state.get().last(.layer_framebuffer_only).boolean
	assert state.get().last(.layer_opaque).boolean
	assert state.get().count(.layer_colorspace) == 1 && state.get().count(.layer_autoresizing) == 1
	renderer.update_drawable_size(Size{ width: 30, height: 40 }) or { panic(err) }
	assert state.get().last(.layer_drawable_size).float_size == FloatSize{ width: 30, height: 40 }
	renderer.update_transparency(true) or { panic(err) }
	assert !state.get().last(.layer_opaque).boolean
	renderer.destroy()
	drop_owned(renderer)
	drop_owned(context)
	assert state.get().backend_releases == 1
	state.get().assert_baseline()
}

fn test_device_fallback_ios_and_missing_asset_errors() {
	state := new_fake()
	{
		mut inner := unsafe { state.get() }
		inner.no_devices = true
		inner.no_p3 = true
	}
	mut renderer := new_renderer(fake_backend(&state), new_context(), true, true) or { panic(err) }
	assert renderer.device.get().id() == 4
	assert state.get().logs.len == 2
	drop_owned(renderer)
	{
		mut inner := unsafe { state.get() }
		inner.no_devices = false
	}
	ios_backend := Backend{ ...fake_backend(&state), platform: .ios }
	headless := new_headless(ios_backend, new_context()) or { panic(err) }
	assert headless.is_unified_memory
	assert state.get().last(.new_atlas).boolean
	assert headless.layer_ptr() == 0
	drop_owned(headless)
	{
		mut inner := unsafe { state.get() }
		inner.empty_assets = true
	}
	if invalid := new_headless(fake_backend(&state), new_context()) {
		drop_owned(invalid)
		panic('expected missing asset error')
	} else {
		assert err.msg().contains('metallib')
	}
	{
		mut inner := unsafe { state.get() }
		inner.empty_assets = false
		inner.fail_cache = true
	}
	if invalid := new_headless(fake_backend(&state), new_context()) {
		drop_owned(invalid)
		panic('expected cache error')
	} else {
		assert err.msg().contains('cache: status -1')
	}
	state.get().assert_baseline()
	assert state.get().backend_releases == 4
	if invalid := new_headless(Backend{}, new_context()) {
		drop_owned(invalid)
		panic('expected missing native dependency')
	} else {
		assert err.msg().contains('missing metalrenderer native dependency')
	}
}

fn test_pool_alignment_growth_publication_and_completion_once() {
	assert aligned_instance_offset(0) == 0 && aligned_instance_offset(1) == 256 && aligned_instance_offset(256) == 256 && aligned_instance_offset(257) == 512
	state := new_fake()
	backend := arc.new(fake_backend(&state))
	device := state.get().handle(3)
	pool := new_context()
	pool.reset(512)
	mut writer := new_instance_writer(&backend, &device, &pool, false) or { panic(err) }
	first := writer.write(&InstanceArray{ stride: 1, bytes: [u8(1), 2, 3] }) or { panic(err) }
	second := writer.write(&InstanceArray{ stride: 1, bytes: [u8(4)] }) or { panic(err) }
	assert first.offset == 0 && second.offset == 256
	third := writer.write(&InstanceArray{ stride: 1, bytes: []u8{len: 513} }) or { panic(err) }
	assert third.offset == 0
	assert pool.buffer_size() == 1024
	assert !arc.ptr_eq(&first.buffer, &third.buffer)
	buffer := writer.finish() or { panic(err) }
	assert state.get().count(.did_modify_range) == 2
	assert state.get().last(.did_modify_range).count == 513
	if invalid := writer.finish() {
		drop_owned(invalid)
		panic('writer finished twice')
	} else {
		assert err.msg().contains('already finished')
	}
	completion := new_completion(pool.clone(), FrameResources{ buffers: [buffer], textures: [
		state.get().handle(12),
		state.get().handle(13),
	] })
	assert state.get().handles[11].strong_count() == 2
	completion.complete()
	completion.complete()
	assert state.get().handles[11].strong_count() == 1
	{
		guard := pool.owner.get().borrow_mut()
		assert guard.data.buffers.len == 1
		drop_owned(guard)
	}
	drop_owned(completion)
	drop_owned(writer)
	drop_owned(first)
	drop_owned(second)
	drop_owned(third)
	pool.reset(256)
	{
		guard := pool.owner.get().borrow_mut()
		assert guard.data.buffers.len == 0
		drop_owned(guard)
	}
	drop_owned(pool)
	drop_owned(device)
	drop_owned(backend)
	state.get().assert_baseline()
	assert state.get().backend_releases == 1
}

fn test_pool_limit_zero_writes_cancellation_and_old_size_rejection() {
	state := new_fake()
	backend := arc.new(fake_backend(&state))
	device := state.get().handle(3)
	pool := new_context()
	pool.reset(512)
	mut writer := new_instance_writer(&backend, &device, &pool, true) or { panic(err) }
	if invalid := writer.allocate(1, max_instance_buffer_size + 1) {
		drop_owned(invalid)
		panic('expected maximum error')
	} else {
		assert err.msg().contains('maximum')
	}
	empty := writer.write(&InstanceArray{ stride: 4 }) or { panic(err) }
	buffer := writer.finish() or { panic(err) }
	assert state.get().count(.did_modify_range) == 0 && state.get().count(.write_buffer) == 0
	completion := new_completion(pool.clone(), FrameResources{ buffers: [buffer], textures: [state.get().handle(12)] })
	assert state.get().handles[11].strong_count() == 2
	drop_owned(completion)
	assert state.get().handles[11].strong_count() == 1
	{
		guard := pool.owner.get().borrow_mut()
		assert guard.data.buffers.len == 0
		drop_owned(guard)
	}
	drop_owned(empty)
	drop_owned(writer)
	mut old_writer := new_instance_writer(&backend, &device, &pool, true) or { panic(err) }
	old := old_writer.finish() or { panic(err) }
	pool.reset(1024)
	{
		mut guard := pool.owner.get().borrow_mut()
		guard.data.release(old)
		assert guard.data.buffers.len == 0
		drop_owned(guard)
	}
	drop_owned(old_writer)
	drop_owned(pool)
	drop_owned(device)
	drop_owned(backend)
	state.get().assert_baseline()
}

fn rich_scene(state &FakeState) Scene {
	return Scene{
		quads:              InstanceArray{ stride: 160, bytes: []u8{len: 320} }
		paths:              [PaintedPath{ id: 1, tile_count: 2 }, PaintedPath{ id: 2, tile_count: 3 }]
		shadows:            InstanceArray{ stride: 112, bytes: []u8{len: 112} }
		underlines:         InstanceArray{ stride: 64, bytes: []u8{len: 64} }
		monochrome_sprites: InstanceArray{ stride: 112, bytes: []u8{len: 112} }
		polychrome_sprites: InstanceArray{ stride: 96, bytes: []u8{len: 96} }
		surfaces:           [PaintSurface{ image_buffer: state.handle(16) }]
		native_views:       [NativeView{}]
		batches:            [PrimitiveBatch{ kind: .shadows, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .quads, range: Range{ end: 2 } },
			PrimitiveBatch{ kind: .paths, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .paths, range: Range{ start: 1, end: 2 } },
			PrimitiveBatch{ kind: .underlines, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .monochrome_sprites, texture_id: 4, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .polychrome_sprites, texture_id: 5, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .surfaces, range: Range{ end: 1 } },
			PrimitiveBatch{ kind: .native_views, range: Range{ end: 1 } }]
	}
}

fn test_complete_scene_batching_depth_slots_and_native_view_transparency() {
	state := new_fake()
	{
		mut inner := unsafe { state.get() }
		inner.apple = true
		inner.unified = true
	}
	pool := new_context()
	mut renderer := new_renderer(fake_backend(&state), pool.clone(), false, false) or { panic(err) }
	scene := rich_scene(state.get())
	renderer.draw(&scene)
	assert state.get().logs.len == 0
	assert !state.get().last(.layer_opaque).boolean
	assert state.get().last(.set_viewport).viewport.width == 20
	assert state.get().last(.set_viewport).viewport.height == 10
	assert state.get().last(.set_viewport).viewport.near == f64(f32(2) / f32(3))
	assert state.get().count(.draw_instances) == 10
	assert state.get().count(.new_plane_texture) == 2
	assert state.get().last(.new_plane_texture).plane == 1
	assert state.get().last(.new_plane_texture).format == .rg8_unorm
	assert state.get().last(.set_fragment_texture).index == 5
	assert state.get().last(.new_texture).texture.storage == .memoryless
	assert state.get().last(.new_render_encoder).pass.depth_clear == 0
	assert state.get().last(.new_render_encoder).pass.depth_store == .dont_care
	assert state.get().last(.new_render_encoder).pass.clear_color.alpha == 1
	assert state.get().count(.present_drawable) == 1 && state.get().count(.wait_scheduled) == 0
	assert state.get().completions.len == 1
	assert state.get().handles[11].strong_count() == 2 && state.get().handles[12].strong_count() == 2
	mut draws := []Range{}
	for index in 0 .. state.get().calls.len {
		if state.get().calls[index].op == .draw_instances {
			draws << Range{ start: int(state.get().calls[index].base_instance), end: int(state.get().calls[index].base_instance + state.get().calls[index].count) }
		}
	}
	assert draws[3] == Range{ end: 2 } && draws[4] == Range{ start: 2, end: 5 }
	{
		mut inner := unsafe { state.get() }
		inner.complete_all()
	}
	assert state.get().handles[11].strong_count() == 1 && state.get().handles[12].strong_count() == 1
	renderer.set_presents_with_transaction(true) or { panic(err) }
	assert renderer.presents_with_transaction()
	renderer.draw(&Scene{})
	assert state.get().last(.layer_opaque).boolean
	assert state.get().count(.wait_scheduled) == 1 && state.get().count(.present) == 1
	assert state.get().count(.new_texture) == 1
	{
		mut inner := unsafe { state.get() }
		inner.complete_all()
	}
	drop_owned(scene)
	drop_owned(renderer)
	drop_owned(pool)
	state.get().assert_baseline()
}

fn test_surface_failure_ends_encoder_and_releases_partial_planes() {
	state := new_fake()
	mut renderer := new_headless(fake_backend(&state), new_context()) or { panic(err) }
	scene := Scene{ surfaces: [PaintSurface{ image_buffer: state.get().handle(16) }], batches: [PrimitiveBatch{ kind: .surfaces, range: Range{ end: 1 } }] }
	{
		mut inner := unsafe { state.get() }
		inner.fail_plane = 1
	}
	if _ := renderer.render_scene_to_image(&scene, Size{ width: 1, height: 1 }) {
		panic('expected plane error')
	} else {
		assert err.msg().contains('plane 1: status -7')
	}
	assert state.get().count(.end_encoding) == 1 && state.get().count(.commit) == 0
	assert state.get().count(.autorelease_pool_end) == 1 && state.get().completions.len == 0
	assert state.get().handles[11].strong_count() == 1
	{
		mut inner := unsafe { state.get() }
		inner.fail_plane = -1
		inner.pixel_format = 7
	}
	if _ := renderer.render_scene_to_image(&scene, Size{ width: 1, height: 1 }) {
		panic('expected format error')
	} else {
		assert err.msg().contains('unsupported surface pixel format: 0x7')
	}
	assert state.get().count(.end_encoding) == 2
	drop_owned(scene)
	drop_owned(renderer)
	state.get().assert_baseline()
}

fn test_headless_readback_cache_storage_and_nonblocking_submission() {
	state := new_fake()
	{
		mut inner := unsafe { state.get() }
		inner.unified = true
	}
	mut headless := new_metal_headless_renderer(fake_backend(&state)) or { panic(err) }
	image := headless.render_scene_to_image(&Scene{}, Size{ width: 2, height: 1 }) or { panic(err) }
	assert image.size == Size{ width: 2, height: 1 }
	assert image.pixels == [u8(3), 2, 1, 4, 3, 2, 1, 4]
	assert state.get().count(.synchronize_resource) == 1
	assert state.get().count(.wait_completed) == 1
	assert state.get().count(.autorelease_pool_begin) == 1 && state.get().count(.autorelease_pool_end) == 1
	assert state.get().last(.read_texture).bytes_per_row == 8
	headless.render_scene(&Scene{}, Size{ width: 2, height: 1 }) or { panic(err) }
	target_id := headless.renderer.headless_target[0].get().id()
	assert state.get().last(.new_texture).texture.storage == .private_storage
	count := state.get().count(.new_texture)
	headless.render_scene(&Scene{}, Size{ width: 2, height: 1 }) or { panic(err) }
	assert state.get().count(.new_texture) == count
	assert headless.renderer.headless_target[0].get().id() == target_id
	headless.render_scene(&Scene{}, Size{ width: 3, height: 1 }) or { panic(err) }
	assert state.get().count(.new_texture) == count + 2
	assert state.get().count(.wait_completed) == 1
	atlas := headless.sprite_atlas()
	assert atlas.strong_count() == 3
	drop_owned(atlas)
	mut invalid_size := false
	headless.render_scene(&Scene{}, Size{}) or {
		invalid_size = true
		assert err.msg().contains('Invalid size')
	}
	assert invalid_size
	{
		mut inner := unsafe { state.get() }
		inner.complete_all()
	}
	drop_owned(image)
	drop_owned(headless)
	state.get().assert_baseline()
}

fn test_layer_image_ceil_drawable_failure_missing_sprite_and_final_release() {
	state := new_fake()
	{
		mut inner := unsafe { state.get() }
		inner.apple = true
		inner.atlas_missing = true
	}
	mut renderer := new_renderer(fake_backend(&state), new_context(), true, false) or { panic(err) }
	scene := Scene{ monochrome_sprites: InstanceArray{ stride: 112, bytes: []u8{len: 112} }, batches: [PrimitiveBatch{ kind: .monochrome_sprites, range: Range{ end: 1 } }] }
	image := renderer.render_to_image(&scene) or { panic(err) }
	assert image.size == Size{ width: 101, height: 51 }
	assert state.get().count(.next_drawable) == 0 && state.get().count(.draw_instances) == 0
	assert state.get().count(.synchronize_resource) == 0
	assert state.get().last(.new_render_encoder).pass.clear_color.alpha == 0
	{
		mut inner := unsafe { state.get() }
		inner.no_drawable = true
	}
	renderer.draw(&Scene{})
	assert state.get().logs[0].contains('failed to retrieve next drawable')
	drop_owned(image)
	drop_owned(scene)
	drop_owned(renderer)
	state.get().assert_baseline()
	{
		mut inner := unsafe { state.get() }
		for inner.handles.len > 0 {
			handle := inner.handles.pop()
			drop_owned(handle)
		}
	}
	for index in 0 .. state.get().counters.len {
		assert state.get().counters[index].get().count == 1
	}
	assert state.get().backend_releases == 1
}
