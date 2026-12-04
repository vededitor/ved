// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

struct ReleaseCount {
mut:
	count int
}

fn release_native(id u64) {
	mut counter := unsafe { &ReleaseCount(voidptr(id)) }
	counter.count++
}

struct FakeState {
mut:
	handles               []arc.Arc[directxrenderer.NativeHandle]
	counters              []arc.Arc[directxrenderer.ReleaseCount]
	calls                 []NativeCall
	logs                  []string
	next_id               u64 = 4
	backend_releases      int
	fail_ops              []NativeOp
	fail_ordinal          int  = -1
	annotation_enabled    bool = true
	atlas_missing         bool
	context1_missing      bool
	optional_view_missing bool
	batch_buffer_missing  bool
	depth_view_missing    bool
	shader_failed         bool
	shader_error_blob     bool = true
	shader_warning        bool
	shader_pairs          []int
	retries               int
	depth_inputs          []u32
	vendor                u32   = 0x10de
	adapter_flags         u32   = 2
	description           []u16 = [u16(0), u16(78), u16(86), u16(0)]
	version               u64   = (u64(1) << 48) | (u64(2) << 32) | (u64(3) << 16) | 4
	read_pitch            u64   = 12
	read_bytes            []u8  = [u8(1), 2, 3, 4, 5, 6, 7, 8, 99, 99, 99, 99, 9, 10, 11, 12, 13,
		14, 15, 16, 99, 99, 99, 99]
}

fn new_fake() arc.Arc[directxrenderer.FakeState] {
	mut handles := []arc.Arc[directxrenderer.NativeHandle]{}
	mut counters := []arc.Arc[directxrenderer.ReleaseCount]{}
	for id in 1 .. 513 {
		counter := arc.new(ReleaseCount{})
		handles << arc.new(NativeHandle{ raw: u64(id), resource: NativeResource{ id: unsafe { u64(voidptr(counter.get())) }, release: release_native } })
		counters << counter
	}
	return arc.new(FakeState{ handles: handles, counters: counters })
}

fn state_ref(resource &NativeResource) &FakeState {
	return unsafe { &FakeState(voidptr(resource.id)) }
}

fn release_backend(id u64) {
	mut state := unsafe { &FakeState(voidptr(id)) }
	state.backend_releases++
}

fn fake_log(resource &NativeResource, _ LogLevel, text &string) {
	mut state := unsafe { state_ref(resource) }
	state.logs << text.clone()
}

fn (state &FakeState) handle(id u64) arc.Arc[directxrenderer.NativeHandle] {
	return state.handles[int(id) - 1].clone()
}

fn (mut state FakeState) allocate() NativeReply {
	state.next_id++
	assert state.next_id <= u64(state.handles.len)
	return NativeReply{ handles: [state.handle(state.next_id)] }
}

fn fake_backend(state &arc.Arc[directxrenderer.FakeState], debug bool) Backend {
	return Backend{
		resource:          NativeResource{ id: unsafe { u64(voidptr(state.get())) }, release: release_backend }
		debug:             debug
		call:              fake_call
		shader_bytes:      fake_shader_bytes
		append_path:       fake_append
		quad_depth_scale:  fake_depth_scale
		quad_depth:        fake_depth
		gamma_ratios:      fake_gamma
		recovery_decision: fake_recovery
		log:               fake_log
	}
}

fn source_devices(state &arc.Arc[directxrenderer.FakeState]) DirectXDevices {
	return DirectXDevices{ adapter: state.get().handle(1), dxgi_factory: state.get().handle(2), device: state.get().handle(3), device_context: state.get().handle(4) }
}

fn fake_shader_bytes(resource &NativeResource, module_id ShaderModule, target ShaderTarget) !ShaderBytes {
	mut state := unsafe { state_ref(resource) }
	state.shader_pairs << int(module_id) * 2 + int(target)
	return ShaderBytes{ bytes: [u8(68), 88, 66, 67, u8(module_id), u8(target)] }
}

fn fake_append(_ &NativeResource, path &PaintedPath, mut values PathArrays) ! {
	values.paints.bytes << []u8{len: 112, init: 1}
	values.curves.bytes << []u8{len: 40, init: 2}
	values.tiles.bytes << []u8{len: 56 * path.tile_count, init: 3}
}

fn fake_depth_scale(_ &NativeResource, count int) !f32 { return f32(1) / f32(count + 1) }

fn fake_depth(resource &NativeResource, cursor u32, scale f32) !f32 {
	mut state := unsafe { state_ref(resource) }
	state.depth_inputs << cursor
	return f32(cursor) * scale
}

fn fake_gamma(_ &NativeResource, value f32) ![4]f32 { return [value, f32(2), f32(3), f32(4)]! }

fn fake_recovery(resource &NativeResource, attempt int, _ &string) !bool {
	mut state := unsafe { state_ref(resource) }
	if attempt < state.retries {
		state.fail_ops.clear()
		return true
	}
	return false
}

fn fake_call(resource &NativeResource, call &NativeCall) !NativeReply {
	mut state := unsafe { state_ref(resource) }
	state.calls << call.clone()
	if call.op in state.fail_ops || state.calls.len - 1 == state.fail_ordinal {
		return error('fixture ' + call.op.str())
	}
	if call.op == .create_buffer && call.buffer.constant_buffer && call.buffer.byte_width == 16 && state.batch_buffer_missing {
		return NativeReply{}
	}
	if call.op == .create_depth_view && state.depth_view_missing { return NativeReply{} }
	match call.op {
		.cast_dxgi_device, .cast_annotation, .create_atlas,
		.create_swap_chain_composition, .create_swap_chain_window,
		.get_swap_chain_buffer, .create_depth_texture, .create_rasterizer,
		.create_blend, .create_depth_state, .create_buffer, .create_vertex_shader,
		.create_fragment_shader, .create_sampler, .create_composition_device,
		.create_composition_target, .create_composition_visual, .dwrite_factory,
		.dwrite_rendering_params, .cast_debug_device, .create_staging_texture {
			return state.allocate()
		}
		.cast_context1 {
			if state.context1_missing { return error('no context1') }
			return state.allocate()
		}
		.create_buffer_view, .create_render_target_view, .create_depth_view {
			if state.optional_view_missing { return NativeReply{} }
			return state.allocate()
		}
		.atlas_texture {
			if state.atlas_missing { return NativeReply{} }
			return state.allocate()
		}
		.annotation_status { return NativeReply{ boolean: state.annotation_enabled } }
		.adapter_description {
			return NativeReply{ vendor_id: state.vendor, adapter_flags: state.adapter_flags, description: state.description.clone() }
		}
		.adapter_driver_version { return NativeReply{ integer: state.version } }
		.dwrite_font_parameters {
			return NativeReply{ gamma: 1.4, grayscale_contrast: 0.6, subpixel_contrast: 0.8, pixel_geometry_bgr: true }
		}
		.canonicalize_shader_path { return NativeReply{ text: '/fixture/directx/shaders.hlsl' } }
		.compile_shader {
			if state.shader_failed {
				if state.shader_error_blob {
					state.next_id++
					return NativeReply{ compile_failed: true, error_blob: [state.handle(state.next_id)], text: 'syntax error' }
				}
				return NativeReply{ compile_failed: true, text: 'HRESULT failure' }
			}
			state.next_id++
			return NativeReply{
				handles: [state.handle(state.next_id)]
				text:    if state.shader_warning {
					'warning'
				} else {
					''
				}
			}
		}
		.shader_blob_bytes { return NativeReply{ bytes: [u8(68), 88, 66, 67] } }
		.texture_description {
			return NativeReply{ texture: TextureDescriptor{ width: 2, height: 2, format: .bgra8_unorm, bind_render_target: true } }
		}
		.map_read {
			return NativeReply{ row_pitch: state.read_pitch, bytes: state.read_bytes.clone() }
		}
		else { return NativeReply{} }
	}
}

fn reset_font_cache() {
	font_cache.mutex.lock()
	font_cache.initialized = false
	font_cache.value = FontInfo{}
	font_cache.mutex.unlock()
}

fn (state &FakeState) count(op NativeOp) int {
	mut result := 0
	for index in 0 .. state.calls.len { if state.calls[index].op == op { result++ } }
	return result
}

fn (state &FakeState) last(op NativeOp) NativeCall {
	for index := state.calls.len - 1; index >= 0; index-- {
		if state.calls[index].op == op { return state.calls[index].clone() }
	}
	panic('missing native call ' + op.str())
}

fn (state &FakeState) assert_baseline() {
	for index in 0 .. state.handles.len {
		if state.handles[index].strong_count() != 1 {
			eprintln('Leak context: failures=' + state.fail_ops.str() + ', shaders=' + state.shader_pairs.len.str() + ', backends=' + state.backend_releases.str() + ', last=' + state.calls.last().op.str())
		}
		assert state.handles[index].strong_count() == 1, 'native handle ' + (index + 1).str() + ' retained ' + state.handles[index].strong_count().str() + ' times'
		assert state.counters[index].get().count == 0
	}
}

fn (mut state FakeState) finish() {
	state.assert_baseline()
	for state.handles.len > 0 {
		handle := state.handles.pop()
		drop_owned(handle)
	}
	for index in 0 .. state.counters.len {
		assert state.counters[index].get().count == 1
	}
}

fn packed(stride u64, count int) InstanceArray {
	return InstanceArray{ stride: stride, bytes: []u8{len: int(stride) * count, init: 17} }
}

fn expect_invalid_buffer_sizes(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) {
	expect_invalid_structured_size(backend, device)
	unexpected := create_constant_buffer(backend, device, 15) or { return }
	drop_owned(unexpected)
	assert false
}

fn expect_invalid_structured_size(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) {
	unexpected := create_buffer(backend, device, 0xffffffff, 2) or { return }
	drop_owned(unexpected)
	assert false
}

fn expect_capacity_error(mut buffer StructuredBuffer, backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, count u64) {
	buffer.ensure_capacity(backend, device, count) or { return }
	assert false
}

fn expect_write_error(mut buffer StructuredBuffer, backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, context &NativeHandle, values &InstanceArray) {
	buffer.write(backend, device, context, values) or { return }
	assert false
}

fn expect_shader_error(backend &arc.Arc[directxrenderer.Backend], message string) {
	unexpected := new_shader_bytes(backend, .quad, .vertex) or {
		assert err.msg() == message
		return
	}
	drop_owned(unexpected)
	assert false
}

fn expect_draw_error(mut renderer DirectXRenderer, scene &Scene, background BackgroundAppearance, message string) {
	renderer.draw(scene, background) or {
		assert err.msg().contains(message)
		return
	}
	assert false
}

fn expect_resize_error(mut renderer DirectXRenderer, size Size) {
	renderer.resize(size) or { return }
	assert false
}

fn expect_image_error(mut renderer DirectXRenderer, scene &Scene) {
	unexpected := renderer.render_to_image(scene, .opaque) or { return }
	drop_owned(unexpected)
	assert false
}

fn full_scene() Scene {
	return Scene{
		shadows:            packed(112, 1)
		quads:              packed(160, 2)
		paths:              [PaintedPath{ id: 1, tile_count: 2 }, PaintedPath{ id: 2, tile_count: 3 }]
		underlines:         packed(64, 1)
		monochrome_sprites: packed(112, 1)
		subpixel_sprites:   packed(112, 1)
		polychrome_sprites: packed(96, 1)
		surfaces:           [PaintSurface{ id: 5 }]
		native_views:       [u64(99)]
		batches:            [
			PrimitiveBatch{ kind: .shadows, start: 0, end: 1 },
			PrimitiveBatch{ kind: .quads, start: 0, end: 2 },
			PrimitiveBatch{ kind: .paths, start: 0, end: 1 },
			PrimitiveBatch{ kind: .paths, start: 1, end: 2 },
			PrimitiveBatch{ kind: .underlines, start: 0, end: 1 },
			PrimitiveBatch{ kind: .monochrome_sprites, start: 0, end: 1, texture_id: 8 },
			PrimitiveBatch{ kind: .subpixel_sprites, start: 0, end: 1, texture_id: 9 },
			PrimitiveBatch{ kind: .polychrome_sprites, start: 0, end: 1, texture_id: 10 },
			PrimitiveBatch{ kind: .surfaces, start: 0, end: 1 },
			PrimitiveBatch{ kind: .native_views, start: 0, end: 1 },
		]
	}
}

fn test_constructor_descriptors_composition_font_cache_and_exact_release() {
	reset_font_cache()
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		{
			renderer := new_renderer(fake_backend(&state, false), 44, &source, false) or { panic(err) }
			assert renderer.size() == Size{ width: 1, height: 1 }
			assert renderer.font_info.gamma_ratios[0] == f32(1.4)
			assert renderer.font_info.is_bgr
			chain := fake.last(.create_swap_chain_composition)
			assert chain.swap_chain.scaling == .stretch
			assert chain.swap_chain.alpha == .premultiplied
			assert chain.swap_chain.buffer_count == 3
			assert fake.count(.composition_commit) == 1
			assert fake.count(.make_window_association) == 0
			assert fake.count(.dwrite_factory) == 1
			assert fake.shader_pairs.len == 16
			sampler := fake.last(.create_sampler).sampler
			assert sampler.wrap_u && sampler.wrap_v && sampler.wrap_w && sampler.max_anisotropy == 1
			assert sampler.max_lod > f32(3e38)
			assert renderer.pipelines.quad.instances.capacity == 64
			assert renderer.pipelines.monochrome.instances.capacity == 512
			assert renderer.pipelines.path_curves.capacity == 256
			atlas := renderer.sprite_atlas()
			assert atlas.strong_count() == 3
			drop_owned(atlas)
		}
		assert fake.backend_releases == 1
		{
			renderer := new_renderer(fake_backend(&state, false), 44, &source, true) or { panic(err) }
			chain := fake.last(.create_swap_chain_window)
			assert chain.swap_chain.scaling == .none
			assert chain.swap_chain.alpha == .ignore
			assert fake.count(.make_window_association) == 1
			assert fake.count(.dwrite_factory) == 1
			assert renderer.composition.len == 0
		}
	}
	assert fake.backend_releases == 2
	fake.finish()
}

fn test_constructor_error_unwind_and_optional_native_interfaces() {
	for fail in [NativeOp.cast_dxgi_device, .create_atlas, .create_swap_chain_composition,
		.get_swap_chain_buffer, .create_render_target_view, .create_depth_texture, .create_depth_view,
		.create_rasterizer, .set_rasterizer, .create_buffer, .create_sampler, .create_blend,
		.create_vertex_shader, .create_fragment_shader, .create_buffer_view, .create_depth_state,
		.create_composition_device, .create_composition_target, .create_composition_visual,
		.composition_content, .composition_root, .composition_commit] {
		state := new_fake()
		mut fake := unsafe { state.get() }
		fake.fail_ops = [fail]
		{
			source := source_devices(&state)
			if renderer := new_renderer(fake_backend(&state, false), 1, &source, false) {
				drop_owned(renderer)
				assert false, 'constructor unexpectedly accepted ' + fail.str()
			}
		}
		assert fake.backend_releases == 1, fail.str()
		fake.finish()
	}
	state := new_fake()
	mut fake := unsafe { state.get() }
	fake.fail_ops = [.cast_annotation]
	fake.context1_missing = true
	{
		source := source_devices(&state)
		renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		assert renderer.devices[0].annotation.len == 0
		assert renderer.devices[0].context1.len == 0
		assert !(renderer.discard_depth_buffer() or { panic(err) })
	}
	fake.finish()
}

fn test_structured_buffers_growth_overflow_layout_and_failed_replacement() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		backend := arc.new(fake_backend(&state, false))
		device := fake.handle(3)
		context := fake.handle(4)
		mut buffer := new_structured_buffer(&backend, device.get(), 'test', 3, 2) or { panic(err) }
		buffer.ensure_capacity(&backend, device.get(), 5) or { panic(err) }
		assert buffer.capacity() == 8
		assert *buffer.label() == 'test'
		assert fake.last(.create_buffer).buffer.byte_width == 24
		old := buffer.buffer.get().id()
		fake.fail_ops = [.create_buffer_view]
		expect_capacity_error(mut buffer, &backend, device.get(), 20)
		assert buffer.capacity() == 8 && buffer.buffer.get().id() == old
		fake.fail_ops.clear()
		expect_capacity_error(mut buffer, &backend, device.get(), max_instance_buffer_size)
		buffer.ensure_capacity(&backend, device.get(), max_instance_buffer_size / 3) or { panic(err) }
		assert buffer.capacity() == max_instance_buffer_size / 3
		expect_invalid_buffer_sizes(&backend, device.get())
		bad := InstanceArray{ stride: 4, bytes: [u8(1), 2, 3, 4] }
		expect_write_error(mut buffer, &backend, device.get(), context.get(), &bad)
		data := InstanceArray{ stride: 3, bytes: [u8(1), 2, 3, 4, 5, 6] }
		buffer.write(&backend, device.get(), context.get(), &data) or { panic(err) }
		assert fake.last(.write_mapped).bytes == [u8(1), 2, 3, 4, 5, 6]
		assert fake.last(.map_write).write_mode_discard
		assert fake.count(.map_write) == fake.count(.unmap)
	}
	fake.finish()
}

fn test_shader_targets_debug_blob_lifetimes_and_error_paths() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		backend := arc.new(fake_backend(&state, true))
		for module_id in [ShaderModule.quad, .opaque_quad, .shadow, .underline, .path_tile,
			.monochrome_sprite, .subpixel_sprite, .polychrome_sprite] {
			for target in [ShaderTarget.vertex, .fragment] {
				shader := new_shader_bytes(&backend, module_id, target) or { panic(err) }
				assert *shader.as_bytes() == [u8(68), 88, 66, 67]
				call := fake.last(.compile_shader)
				assert call.entry == module_id.as_str() + '_' + (if target == .vertex {
					'vertex'
				} else {
					'fragment'
				}) + '\x00'
				assert call.profile == if target == .vertex { 'vs_4_1\x00' } else { 'ps_4_1\x00' }
				assert call.flags == 5 && call.boolean
			}
		}
		fake.shader_warning = true
		shader := new_shader_bytes(&backend, .quad, .vertex) or { panic(err) }
		drop_owned(shader)
		fake.shader_failed = true
		expect_shader_error(&backend, 'Compile error: syntax error')
		assert fake.logs.last() == 'Shader compile error: syntax error'
		fake.shader_error_blob = false
		before := fake.logs.len
		expect_shader_error(&backend, 'HRESULT failure')
		assert fake.logs.len == before
	}
	fake.finish()
}

fn test_scene_upload_depth_annotations_all_batches_and_noop_surfaces() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		mut renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		scene := full_scene()
		renderer.draw(&scene, .opaque) or { panic(err) }
		assert fake.count(.draw_instanced) == 9
		assert fake.count(.present) == 1
		assert fake.count(.begin_event) == 11
		assert fake.count(.begin_event) == fake.count(.end_event)
		assert fake.count(.discard_view) == 1
		assert fake.last(.clear_render_target).color == [f32(1), 1, 1, 1]!
		assert fake.depth_inputs == [u32(0), 2, 2, 2, 2, 2, 2, 2, 2]
		assert fake.last(.vs_shader_resources).index == 0
		assert fake.last(.draw_instanced).count == 1
		assert fake.last(.begin_event).text == 'native views (1)'
		assert fake.count(.map_write) == fake.count(.unmap)
		mut found := false
		for index in 0 .. fake.calls.len {
			call := &fake.calls[index]
			if call.op == .create_blend && call.blend.source_rgb == .source1_color {
				assert call.blend.write_mask == 7 && call.blend.destination_alpha == .zero
				found = true
			}
		}
		assert found
	}
	fake.finish()
}

fn test_render_errors_close_annotations_and_mappings_and_preserve_context() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		mut renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		scene := full_scene()
		fake.fail_ops = [.draw_instanced]
		expect_draw_error(mut renderer, &scene, .transparent, 'draw_instanced')
		assert fake.count(.begin_event) == fake.count(.end_event)
		assert fake.count(.present) == 0
		fake.fail_ops = [.write_mapped]
		before := fake.count(.unmap)
		expect_draw_error(mut renderer, &scene, .opaque, 'write_mapped')
		assert fake.count(.unmap) == before + 1
		fake.fail_ops.clear()
		bad := Scene{ shadows: packed(112, 1), batches: [PrimitiveBatch{ kind: .shadows, start: 100, end: 101 }] }
		expect_draw_error(mut renderer, &bad, .opaque, 'scene too large:0 paths, 1 shadows')
		assert fake.count(.begin_event) == fake.count(.end_event)
		fake.atlas_missing = true
		before_draws := fake.count(.draw_instanced)
		renderer.draw_monochrome_sprites(7, 0, 1) or { panic(err) }
		assert fake.count(.draw_instanced) == before_draws
		renderer.draw_shadows(0, 0) or { panic(err) }
		assert fake.count(.draw_instanced) == before_draws
	}
	fake.finish()
}

fn test_resize_failure_order_and_clamped_unchanged_size() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		mut renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		renderer.resize(Size{ width: -1, height: 0 }) or { panic(err) }
		assert fake.count(.resize_buffers) == 0
		renderer.resize(Size{ width: 80, height: 60 }) or { panic(err) }
		assert renderer.resources[0].viewport.width == 80
		assert fake.last(.resize_buffers).count == 3
		target_id := renderer.resources[0].render_target[0].get().id()
		depth_id := renderer.resources[0].depth_texture.get().id()
		fake.fail_ops = [.resize_buffers]
		expect_resize_error(mut renderer, Size{ width: 90, height: 70 })
		assert renderer.size() == Size{ width: 90, height: 70 }
		assert renderer.resources[0].render_target.len == 0
		assert renderer.resources[0].render_target_view.len == 0
		assert renderer.resources[0].depth_texture.get().id() == depth_id
		assert fake.handles[int(target_id) - 1].strong_count() == 1
		assert fake.handles[int(depth_id) - 1].strong_count() == 2
		fake.fail_ops.clear()
		renderer.resize(Size{ width: 100, height: 80 }) or { panic(err) }
		assert renderer.resources[0].viewport.width == 100
	}
	fake.finish()
}

fn test_device_loss_retry_skip_frame_mark_drawable_and_old_owner_release() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		mut renderer := new_renderer(fake_backend(&state, false), 1, &source, false) or { panic(err) }
		renderer.resize(Size{ width: 4, height: 3 }) or { panic(err) }
		old_target := renderer.resources[0].render_target[0].get().id()
		old_global := renderer.globals.global_params[0].get().id()
		fake.fail_ops = [.create_swap_chain_composition]
		fake.retries = 1
		renderer.handle_device_lost(&source) or { panic(err) }
		assert renderer.recovering()
		assert fake.handles[int(old_target) - 1].strong_count() == 1
		assert fake.handles[int(old_global) - 1].strong_count() == 1
		assert fake.count(.clear_state) == 1 && fake.count(.flush) == 1
		assert fake.count(.atlas_device_lost) == 1
		assert renderer.resources[0].viewport.width == 4
		empty := Scene{}
		before := fake.calls.len
		renderer.draw(&empty, .opaque) or { panic(err) }
		assert fake.calls.len == before
		expect_image_error(mut renderer, &empty)
		assert fake.calls.len == before
		renderer.mark_drawable()
		renderer.draw(&empty, .transparent) or { panic(err) }
		assert fake.count(.present) == 1
	}
	fake.finish()
}

fn check_gpu_specs(renderer &DirectXRenderer, mut fake FakeState) {
	spec := renderer.gpu_specs() or { panic(err) }
	assert spec.is_software_emulated && spec.device_name == 'NV'
	assert spec.driver_name == 'NVIDIA Corporation' && spec.driver_info == '1.2.3.4'
	fake.vendor = 0x1abc
	fake.adapter_flags = 0
	fake.description = [u16(0), 0xd83d, 0xde00, 0xd800, 0]
	fake.fail_ops = [.adapter_driver_version]
	other := renderer.gpu_specs() or { panic(err) }
	assert other.device_name == '😀�'
	assert other.driver_name == 'Unknown Vendor (ID: 0x1ABC)'
	assert other.driver_info == 'Unknown Driver' && !other.is_software_emulated
	assert fake.logs.last().contains('Failed to get gpu driver info')
}

fn test_gpu_specs_lossy_utf16_vendor_version_and_logged_fallback() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		check_gpu_specs(&renderer, mut fake)
	}
	fake.finish()
}

fn test_headless_readback_bgra_padding_staging_and_unmap_on_error() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		mut renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		empty := Scene{}
		image := renderer.render_to_image(&empty, .transparent) or { panic(err) }
		assert image.width == 2 && image.height == 2
		assert image.pixels == [u8(3), 2, 1, 4, 7, 6, 5, 8, 11, 10, 9, 12, 15, 14, 13, 16]
		assert fake.count(.present) == 0
		staging := fake.last(.create_staging_texture).texture
		assert staging.usage == .staging && staging.cpu_read && !staging.bind_render_target
		assert staging.mip_levels == 1 && staging.sample_count == 1
		fake.read_pitch = 4
		before := fake.count(.unmap)
		expect_image_error(mut renderer, &empty)
		assert fake.count(.unmap) == before + 2
		fake.read_pitch = 12
		fake.fail_ops = [.map_read]
		before_failed := fake.count(.unmap)
		expect_image_error(mut renderer, &empty)
		assert fake.count(.unmap) == before_failed + 1
	}
	fake.finish()
}

fn test_debug_reporting_recovery_and_final_destructor_release() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	{
		source := source_devices(&state)
		{
			mut renderer := new_renderer(fake_backend(&state, true), 1, &source, true) or { panic(err) }
			renderer.handle_device_lost(&source) or { panic(err) }
			assert fake.count(.report_live_objects) == 2
			assert fake.count(.compile_shader) == 32
		}
		assert fake.count(.report_live_objects) == 3
	}
	fake.finish()
}

fn renderer_from_local_devices(state &arc.Arc[directxrenderer.FakeState]) !DirectXRenderer {
	source := source_devices(state)
	defer { drop_owned(source) }
	return new_renderer(fake_backend(state, false), 1, &source, true)
}

fn snapshot_from_local_renderer(state &arc.Arc[directxrenderer.FakeState]) !GpuSpecs {
	renderer := renderer_from_local_devices(state)!
	defer { drop_owned(renderer) }
	return renderer.gpu_specs()
}

fn test_retained_devices_atlas_and_gpu_snapshot_outlive_original_owners() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	mut atlases := []arc.Arc[directxrenderer.NativeHandle]{}
	{
		renderer := renderer_from_local_devices(&state) or { panic(err) }
		assert fake.handles[0].strong_count() == 2
		atlases << renderer.sprite_atlas()
	}
	assert fake.handles[0].strong_count() == 1
	assert fake.backend_releases == 1
	assert atlases[0].strong_count() == 2
	atlas := atlases.pop()
	drop_owned(atlas)
	snapshot := snapshot_from_local_renderer(&state) or { panic(err) }
	assert fake.backend_releases == 2
	assert snapshot.device_name == 'NV' && snapshot.driver_info == '1.2.3.4'
	fake.finish()
}

fn expect_recovery_error(mut renderer DirectXRenderer, source &DirectXDevices, op NativeOp) {
	renderer.handle_device_lost(source) or {
		assert err.msg().contains(op.str())
		return
	}
	assert false
}

fn test_recovery_failure_stages_release_replacement_owners() {
	for fail in [NativeOp.cast_dxgi_device, .create_swap_chain_composition, .get_swap_chain_buffer,
		.create_render_target_view, .create_depth_texture, .create_depth_view, .create_rasterizer,
		.set_rasterizer, .create_buffer, .create_sampler, .create_blend, .create_vertex_shader,
		.create_fragment_shader, .create_buffer_view, .create_depth_state, .create_composition_device,
		.create_composition_target, .create_composition_visual, .composition_content,
		.composition_root, .composition_commit, .atlas_device_lost] {
		state := new_fake()
		mut fake := unsafe { state.get() }
		{
			source := source_devices(&state)
			mut renderer := new_renderer(fake_backend(&state, false), 1, &source, false) or { panic(err) }
			fake.fail_ops = [fail]
			expect_recovery_error(mut renderer, &source, fail)
		}
		assert fake.backend_releases == 1
		fake.finish()
	}
}

fn expect_stride_error(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, count u64, expected string) {
	unexpected := create_buffer(backend, device, u64(0x100000000), count) or {
		assert err.msg() == expected
		return
	}
	drop_owned(unexpected)
	assert false
}

fn expect_missing_depth(renderer &DirectXRenderer) {
	renderer.pre_draw([f32(0), 0, 0, 0]!, 1) or {
		assert err.msg().contains('depth stencil view')
		return
	}
	assert false
}

fn test_optional_bindings_clear_native_slots_and_preserve_error_order() {
	state := new_fake()
	mut fake := unsafe { state.get() }
	fake.batch_buffer_missing = true
	{
		source := source_devices(&state)
		renderer := new_renderer(fake_backend(&state, false), 1, &source, true) or { panic(err) }
		renderer.pre_draw([f32(0), 0, 0, 0]!, 1) or { panic(err) }
		assert fake.last(.vs_constant_buffers).index == 1
		assert fake.last(.vs_constant_buffers).ids == [u64(0)]
		empty := []arc.Arc[directxrenderer.NativeHandle]{}
		pipeline := &renderer.pipelines.quad
		set_pipeline_state(&renderer.backend, source.device_context.get(), &empty, pipeline.vertex.get(), pipeline.fragment.get(), pipeline.blend.get(), pipeline.depth.get()) or { panic(err) }
		assert fake.last(.vs_shader_resources).ids == [u64(0)]
		assert fake.last(.ps_shader_resources).ids == [u64(0)]
		pipeline.draw_range_with_texture(&renderer.backend, source.device_context.get(), &empty, renderer.globals.global_params[0].get().id(), &empty, 0, 1) or { panic(err) }
		assert fake.last(.ps_samplers).ids == [u64(0)]
		expect_stride_error(&renderer.backend, source.device.get(), 0, 'structured buffer stride overflows u32')
		expect_stride_error(&renderer.backend, source.device.get(), 1, 'structured buffer size overflows u32')
	}
	fake.finish()
	depth_state := new_fake()
	mut depth_fake := unsafe { depth_state.get() }
	depth_fake.depth_view_missing = true
	{
		source := source_devices(&depth_state)
		renderer := new_renderer(fake_backend(&depth_state, false), 1, &source, true) or { panic(err) }
		expect_missing_depth(&renderer)
		assert depth_fake.count(.clear_render_target) == 1
		assert depth_fake.count(.clear_depth) == 0
	}
	depth_fake.finish()
}
