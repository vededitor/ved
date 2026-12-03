// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals
module wgpurenderer

import math

struct Call implements IClone {
	name  string
	id    u64
	a     u64
	b     u64
	c     u64
	low   f32
	high  f32
	bytes []u8
}

struct MockState {
mut:
	next              u64 = 100
	refs              map[u64]int
	labels            map[u64]string
	drops             []u64
	calls             []Call
	pipelines         []PipelineDescriptor
	bindings          []BindGroupDescriptor
	layouts           []BindGroupLayoutDescriptor
	textures          []TextureDescriptor
	buffers           []BufferDescriptor
	caps              SurfaceCapabilities
	limits            Limits
	configurations    []SurfaceConfiguration
	frames            []FrameSnapshot
	frame_size        Size = Size{ width: 7, height: 3 }
	slots             map[u64]ContextIds
	lost              bool
	error_count       int
	atlas_generations map[u64]u64
	atlas_clears      int
	atlas_id          u64
	texture_transport bool
	dual_requested    bool
	dual_enabled      bool
	transient         bool
	closes            int
	api_drops         int
	gamma             f32
	readback          []u8
	poll_error        bool
	receive_error     bool
	map_error         bool
}

__global wgpu_mock MockState

struct ApiWitness implements Drop {}

@[markused]
fn (mut witness ApiWitness) drop() { wgpu_mock.api_drops++ }

struct RecordingApi {
	MissingNativeApi
	witness ApiWitness
}

fn reset_mock() {
	// Every prior scenario has left scope, including its frame, readback, growth,
	// recovery and error-path temporaries. Native reference counts must be empty.
	assert_no_native_refs()
	wgpu_mock = MockState{
		caps: SurfaceCapabilities{
			formats:       [rgba8_unorm, bgra8_unorm]
			alpha_modes:   [.opaque, .pre_multiplied, .inherit]
			present_modes: [.fifo, .mailbox]
		}
	}
}

fn assert_no_native_refs() {
	for id, count in wgpu_mock.refs {
		assert count == 0, 'leaked native reference ${id}: ${count}'
	}
	if wgpu_mock.refs.len > 0 {
		assert wgpu_mock.closes == 1 && wgpu_mock.api_drops == 1
	}
}

fn allocate() u64 {
	wgpu_mock.next++
	wgpu_mock.refs[wgpu_mock.next] = 1
	return wgpu_mock.next
}

fn retain_ids(ids ContextIds) {
	for id in [ids.instance, ids.adapter, ids.device, ids.queue, ids.errors] {
		wgpu_mock.refs[id]++
	}
}

fn release_id(id u64) {
	assert wgpu_mock.refs[id] > 0, 'duplicate native release ${id}'
	wgpu_mock.refs[id]--
	if wgpu_mock.refs[id] == 0 { wgpu_mock.drops << id }
}

fn release_ids(ids ContextIds) {
	for id in [ids.instance, ids.adapter, ids.device, ids.queue, ids.errors] { release_id(id) }
}

fn mock_context_snapshot(ids ContextIds) ContextSnapshot {
	return ContextSnapshot{
		instance:                    ids.instance
		adapter:                     ids.adapter
		device:                      ids.device
		queue:                       ids.queue
		errors:                      ids.errors
		limits:                      wgpu_mock.limits
		adapter_info:                AdapterInfo{ name: 'test GPU', driver: 'driver', driver_info: 'info' }
		uses_texture_instance_data:  wgpu_mock.texture_transport
		dual_source_blending:        wgpu_mock.dual_requested
		device_dual_source_blending: wgpu_mock.dual_enabled
		transient_attachments:       wgpu_mock.transient
		headless_format:             bgra8_unorm
	}
}

fn fresh_context(host &Host) WgpuContext {
	return adopt_context(host, mock_context_snapshot(ContextIds{ instance: allocate(), adapter: allocate(), device: allocate(), queue: allocate(), errors: allocate() }))
}

fn matching_calls(name string) []Call {
	mut out := []Call{}
	for call in wgpu_mock.calls { if call.name == name { out << call.clone() } }
	return out
}

fn (api &RecordingApi) close() { wgpu_mock.closes++ }

fn (api &RecordingApi) create_resource(_ u64, descriptor &ResourceDescriptor) u64 {
	id := allocate()
	match descriptor {
		BufferDescriptor {
			wgpu_mock.buffers << BufferDescriptor{ label: descriptor.label.clone(), size: descriptor.size, uniform: descriptor.uniform, storage: descriptor.storage, copy_dst: descriptor.copy_dst, map_read: descriptor.map_read }
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		TextureDescriptor {
			wgpu_mock.textures << TextureDescriptor{ label: descriptor.label.clone(), width: descriptor.width, height: descriptor.height, format: descriptor.format, texture_binding: descriptor.texture_binding, copy_dst: descriptor.copy_dst, copy_src: descriptor.copy_src, render_attachment: descriptor.render_attachment, transient_attachment: descriptor.transient_attachment }
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		BindGroupLayoutDescriptor {
			wgpu_mock.layouts << BindGroupLayoutDescriptor{ label: descriptor.label.clone(), entries: descriptor.entries.clone() }
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		BindGroupDescriptor {
			wgpu_mock.bindings << BindGroupDescriptor{ label: descriptor.label.clone(), layout: descriptor.layout, entries: descriptor.entries.clone() }
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		PipelineDescriptor {
			wgpu_mock.pipelines << PipelineDescriptor{ label: descriptor.label.clone(), layout: descriptor.layout, shader: descriptor.shader, vertex_entry: descriptor.vertex_entry.clone(), fragment_entry: descriptor.fragment_entry.clone(), format: descriptor.format, blend: descriptor.blend, color_only: descriptor.color_only, depth_write: descriptor.depth_write, depth_format: descriptor.depth_format, depth_compare_greater: descriptor.depth_compare_greater, triangle_strip: descriptor.triangle_strip }
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		ShaderDescriptor {
			assert descriptor.source.contains('fn ')
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		PipelineLayoutDescriptor { wgpu_mock.labels[id] = descriptor.label.clone() }
		SamplerDescriptor {
			assert descriptor.linear_mag && descriptor.linear_min
			wgpu_mock.labels[id] = descriptor.label.clone()
		}
		EncoderDescriptor { wgpu_mock.labels[id] = descriptor.label.clone() }
		TextureViewDescriptor {
			assert wgpu_mock.refs[descriptor.texture] > 0
		}
	}
	return id
}

fn (api &RecordingApi) release_resource(kind ResourceKind, id u64) {
	if kind == .context_slot {
		if current := wgpu_mock.slots[id] {
			release_ids(current)
			wgpu_mock.slots.delete(id)
		}
	}
	release_id(id)
	wgpu_mock.calls << Call{ name: 'release', id: id, a: u64(kind) }
}

fn (api &RecordingApi) window_handle(window u64) !u64 { return window }

fn (api &RecordingApi) new_instance(_ ?u64) u64 { return allocate() }

fn (api &RecordingApi) create_surface(instance u64, _ u64, _ bool) !u64 {
	assert wgpu_mock.refs[instance] > 0
	return allocate()
}

fn (api &RecordingApi) context_snapshot(slot u64) ?ContextSnapshot {
	if current := wgpu_mock.slots[slot] {
		retain_ids(current)
		return mock_context_snapshot(current)
	}
	return none
}

fn (api &RecordingApi) store_context(slot u64, ids ContextIds) {
	if current := wgpu_mock.slots[slot] { release_ids(current) }
	retain_ids(ids)
	wgpu_mock.slots[slot] = ids
}

fn (api &RecordingApi) clear_context(slot u64) {
	if current := wgpu_mock.slots[slot] {
		release_ids(current)
		wgpu_mock.slots.delete(slot)
	}
	wgpu_mock.calls << Call{ name: 'clear_context', id: slot }
}

fn (api &RecordingApi) new_context(instance u64, _ u64, _ &SurfaceOptions, _ ?u64, reject_software bool) !ContextSnapshot {
	wgpu_mock.refs[instance]++
	wgpu_mock.calls << Call{ name: 'new_context', a: u64(reject_software) }
	wgpu_mock.lost = false
	return mock_context_snapshot(ContextIds{ instance: instance, adapter: allocate(), device: allocate(), queue: allocate(), errors: allocate() })
}

fn (api &RecordingApi) new_headless_context() !ContextSnapshot {
	return mock_context_snapshot(ContextIds{ instance: allocate(), adapter: allocate(), device: allocate(), queue: allocate(), errors: allocate() })
}

fn (api &RecordingApi) check_surface_compatible(_ ContextIds, _ u64) ! {}

fn (api &RecordingApi) surface_capabilities(_ u64, _ u64) SurfaceCapabilities {
	return wgpu_mock.caps.clone()
}

fn (api &RecordingApi) configure_surface(id u64, _ u64, config &SurfaceConfiguration) {
	wgpu_mock.calls << Call{ name: 'configure', id: id, a: config.width, b: config.height }
	wgpu_mock.configurations << SurfaceConfiguration{ format: config.format, width: config.width, height: config.height, present_mode: config.present_mode, alpha_mode: config.alpha_mode }
}

fn (api &RecordingApi) acquire_frame(_ u64) FrameSnapshot {
	if wgpu_mock.frames.len > 0 {
		frame := wgpu_mock.frames[0]
		wgpu_mock.frames.delete(0)
		return frame
	}
	return FrameSnapshot{ status: .success, id: allocate(), width: u32(wgpu_mock.frame_size.width), height: u32(wgpu_mock.frame_size.height) }
}

fn (api &RecordingApi) present(_ u64, frame u64) {
	wgpu_mock.calls << Call{ name: 'present', id: frame }
}

fn (api &RecordingApi) device_lost(_ u64) bool { return wgpu_mock.lost }

fn (api &RecordingApi) error_generation(_ u64) u64 { return 40 }

fn (api &RecordingApi) observe_error(_ u64, generation u64) ErrorObservation {
	if wgpu_mock.error_count > 0 {
		wgpu_mock.error_count--
		return ErrorObservation{ generation: generation + 1, message: 'GPU error' }
	}
	return ErrorObservation{ generation: generation }
}

fn (api &RecordingApi) new_atlas(_ ContextIds) u64 {
	wgpu_mock.atlas_id = allocate()
	return wgpu_mock.atlas_id
}

fn (api &RecordingApi) atlas_before_frame(id u64) {
	wgpu_mock.calls << Call{ name: 'before_frame', id: id }
}

fn (api &RecordingApi) atlas_clear(_ u64) { wgpu_mock.atlas_clears++ }

fn (api &RecordingApi) atlas_device_lost(atlas u64, _ ContextIds) {
	wgpu_mock.calls << Call{ name: 'atlas_recover', id: atlas }
}

fn (api &RecordingApi) atlas_texture_info(_ u64, id u64) ?TextureInfoSnapshot {
	if generation := wgpu_mock.atlas_generations[id] {
		return TextureInfoSnapshot{ view: allocate(), generation: generation }
	}
	return none
}

fn (api &RecordingApi) append_path(_ u64, mut arrays PathArrays) {
	arrays.paints.bytes << []u8{len: 112}
	arrays.curves.bytes << []u8{len: 40}
	arrays.tiles.bytes << []u8{len: 112}
}

fn (api &RecordingApi) quad_depth_scale(count int) f32 { return f32(1) / f32(count + 1) }

fn (api &RecordingApi) quad_depth(cursor u32, scale f32) f32 { return f32(cursor) * scale }

fn (api &RecordingApi) gamma_correction_ratios(gamma f32) [4]f32 {
	wgpu_mock.gamma = gamma
	return [gamma, 2, 3, 4]!
}

fn (api &RecordingApi) write_buffer(_ u64, id u64, offset u64, bytes &[]u8) {
	wgpu_mock.calls << Call{ name: 'write_buffer', id: id, a: offset, bytes: bytes.clone() }
}

fn (api &RecordingApi) write_texture(_ u64, id u64, x u32, y u32, width u32, bytes &[]u8, row u32) {
	wgpu_mock.calls << Call{ name: 'write_texture', id: id, a: x, b: y, c: width, bytes: bytes.clone() }
	assert row == u32(bytes.len)
}

fn (api &RecordingApi) begin_pass(encoder u64, _ u64, _ u64, color [4]f64) {
	wgpu_mock.calls << Call{ name: 'begin', id: encoder, a: u64(color[3]) }
}

fn (api &RecordingApi) end_pass(id u64) { wgpu_mock.calls << Call{ name: 'end', id: id } }

fn (api &RecordingApi) set_pipeline(_ u64, pipeline u64) {
	wgpu_mock.calls << Call{ name: 'pipeline', id: pipeline }
}

fn (api &RecordingApi) set_bind_group(_ u64, index u32, id u64) {
	wgpu_mock.calls << Call{ name: 'bind', id: id, a: index }
}

fn (api &RecordingApi) set_viewport(_ u64, width f32, height f32, low f32, high f32) {
	wgpu_mock.calls << Call{ name: 'viewport', a: u64(width), b: u64(height), low: low, high: high }
}

fn (api &RecordingApi) draw(_ u64, vertices Range, instances Range) {
	assert vertices.start == 0 && vertices.end == 4
	wgpu_mock.calls << Call{ name: 'draw', a: instances.start, b: instances.end }
}

fn (api &RecordingApi) submit(_ u64, encoder ?u64) u64 {
	wgpu_mock.calls << Call{ name: 'submit', id: encoder or { 0 } }
	return 7
}

fn (api &RecordingApi) copy_texture_to_buffer(_ u64, _ u64, buffer u64, width u32, height u32, row u32) {
	wgpu_mock.calls << Call{ name: 'copy', id: buffer, a: width, b: height, c: row }
}

fn (api &RecordingApi) start_mapping(buffer u64) u64 {
	wgpu_mock.calls << Call{ name: 'map', id: buffer }
	return allocate()
}

fn (api &RecordingApi) poll(_ u64, submission u64, timeout u64) ! {
	assert submission == 7 && timeout == 30
	if wgpu_mock.poll_error { return error('poll failed') }
}

fn (api &RecordingApi) await_mapping(_ u64, timeout u64) !MappingResult {
	assert timeout == 30
	if wgpu_mock.receive_error { return error('receive failed') }
	if wgpu_mock.map_error { return MappingResult{ map_error: 'map failed' } }
	return MappingResult{}
}

fn (api &RecordingApi) mapped_bytes(_ u64) ![]u8 { return wgpu_mock.readback.clone() }

fn (api &RecordingApi) unmap(buffer u64) { wgpu_mock.calls << Call{ name: 'unmap', id: buffer } }

fn (api &RecordingApi) sleep_millis(delay u64) {
	assert delay == 350
	wgpu_mock.calls << Call{ name: 'sleep', a: delay }
}

fn (api &RecordingApi) log(_ string, _ &string) {}

fn test_surface_configuration_preferences_and_fallbacks() {
	caps := SurfaceCapabilities{ formats: [rgba8_unorm_srgb, rgba8_unorm, bgra8_unorm], alpha_modes: [
		.inherit,
		.opaque,
		.pre_multiplied,
	], present_modes: [.fifo, .mailbox] }
	name := 'GPU'
	options := SurfaceOptions{ size: Size{ width: -1, height: 0 }, transparent: true, preferred_present_mode: .mailbox }
	config, transparent, opaque := choose_surface_configuration(&caps, 64, &options, &name) or { panic(err) }
	assert config.format == bgra8_unorm && config.width == 64 && config.height == 1
	assert transparent == .pre_multiplied && opaque == .opaque && config.alpha_mode == .pre_multiplied
	assert config.present_mode == .mailbox && config.desired_maximum_frame_latency == 2
	fallback := SurfaceCapabilities{ formats: [native_texture_format(72, true),
		native_texture_format(71, false)], alpha_modes: [.post_multiplied], present_modes: [.fifo] }
	request := SurfaceOptions{ size: Size{ width: 5, height: 6 }, preferred_present_mode: .immediate }
	chosen, _, _ := choose_surface_configuration(&fallback, 64, &request, &name) or { panic(err) }
	assert chosen.format == native_texture_format(71, false) && chosen.alpha_mode == .post_multiplied && chosen.present_mode == .fifo
	if _, _, _ := choose_surface_configuration(&SurfaceCapabilities{}, 64, &request, &name) {
		assert false
	}
}

fn test_shader_variants_layouts_pipelines_and_environment() {
	reset_mock()
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	layouts := create_bind_group_layouts(&context.device, false)
	pipelines := create_pipelines(&context.device, &layouts, rgba8_unorm, .pre_multiplied, true, true, false)
	assert pipelines.premultiplied_alpha && pipelines.subpixel_sprites.len == 1
	assert wgpu_mock.layouts[0].entries[0].min_binding_size == 32 && wgpu_mock.layouts[0].entries[1].visibility == .fragment
	assert wgpu_mock.layouts[2].entries.len == 3
	for pipeline in wgpu_mock.pipelines {
		assert pipeline.depth_compare_greater && pipeline.triangle_strip && pipeline.depth_format == depth32_float
		if pipeline.label == 'opaque_quads' {
			assert pipeline.depth_write && pipeline.blend == .none
		} else if pipeline.label == 'subpixel_sprites' {
			assert pipeline.color_only && pipeline.blend == .subpixel && !pipeline.depth_write
		} else {
			assert pipeline.blend == .premultiplied && !pipeline.depth_write
		}
	}
	fallback := create_pipelines(&context.device, &layouts, rgba8_unorm, .opaque, true, false, false)
	assert fallback.subpixel_sprites.len == 0
	assert shader_source(true, true).starts_with('enable dual_source_blending;\n')
	assert shader_source(true, false).contains('textureLoad')
	params := rendering_parameters_from_values(&host, '2.8', '-3', '0.75')
	assert wgpu_mock.gamma == f32(2.2) && params.grayscale_enhanced_contrast == 0 && params.subpixel_enhanced_contrast == f32(0.75)
	nan_params := rendering_parameters_from_values(&host, 'NaN', 'NaN', 'bad')
	assert math.is_nan(f64(wgpu_mock.gamma)) && nan_params.grayscale_enhanced_contrast == 0 && nan_params.subpixel_enhanced_contrast == f32(0.5)
	invalid := rendering_parameters_from_values(&host, ' 2', '1trailing', '1_0')
	assert wgpu_mock.gamma == f32(1.8) && invalid.grayscale_enhanced_contrast == 1 && invalid.subpixel_enhanced_contrast == f32(0.5)
}

fn test_storage_growth_retains_old_allocation_until_binding_is_dropped() {
	reset_mock()
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	mut core := new_renderer_core(&context, new_atlas(&context), rgba8_unorm, .opaque)
	core.instance_data_capacity = 32
	mut cursor := InstanceCursor{}
	data := InstanceArray{ stride: 16, bytes: []u8{len: 16, init: 9} }
	first := core.write_instance_binding('first', mut cursor, &data) or { panic(err) }
	old_id := core.res.instance_data.resource.id()
	assert first.first_instance == 0
	second := core.write_instance_binding('second', mut cursor, &data) or { panic(err) }
	assert second.first_instance == 0 && core.res.instance_data.resource.id() != old_id
	assert wgpu_mock.refs[old_id] == 1
	// The binding's Arc is released explicitly to observe the native lifetime.
	mut binding_owner := first.bind_group.clone()
	assert binding_owner.strong_count() == 2
	binding_owner.drop()
	assert wgpu_mock.refs[old_id] == 1
	assert core.instance_data_capacity == 64
}

fn test_texture_alignment_padding_rows_and_limits() {
	reset_mock()
	wgpu_mock.texture_transport = true
	wgpu_mock.limits = Limits{ max_texture_dimension_2d: 4 }
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	mut core := new_renderer_core(&context, new_atlas(&context), rgba8_unorm, .opaque)
	alignment, bytes := core.instance_allocation_layout(56, 57)
	assert alignment == 112 && bytes == 64
	mut cursor := InstanceCursor{ offset: 1 }
	data := InstanceArray{ stride: 40, bytes: []u8{len: 80, init: u8(index)} }
	allocation := core.write_instance_data(mut cursor, &data) or { panic(err) }
	assert allocation.offset == 80 && allocation.first_instance == 2 && cursor.offset == 160
	wgpu_mock.calls.clear()
	payload := []u8{len: 50, init: u8(index + 1)}
	write_instance_texture(&core.res, 48, &payload)
	writes := matching_calls('write_texture')
	assert writes.len == 3 && writes[0].a == 3 && writes[0].b == 0 && writes[0].c == 1
	assert writes[1].a == 0 && writes[1].b == 1 && writes[1].c == 2
	assert writes[2].a == 2 && writes[2].bytes.len == 16
	assert writes[2].bytes[..2] == [u8(49), 50] && writes[2].bytes[2..] == []u8{len: 14}
	mut refused := false
	core.grow_instance_data(257) or {
		refused = true
		assert err.msg().contains('above the maximum')
	}
	assert refused
}

fn test_render_order_depth_atlas_generations_and_real_frame_dimensions() {
	reset_mock()
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	surface := adopt_resource(host.clone(), .surface, allocate())
	mut renderer := new_renderer_from_surface(&context, surface, SurfaceOptions{ size: Size{ width: 80, height: 60 } }) or { panic(err) }
	wgpu_mock.atlas_generations[10] = 1
	scene := Scene{
		quads:              InstanceArray{ stride: 160, bytes: []u8{len: 320} }
		monochrome_sprites: InstanceArray{ stride: 112, bytes: []u8{len: 112} }
		batches:            [
			PrimitiveBatch{ kind: .quads, start: 0, end: 1 },
			PrimitiveBatch{ kind: .monochrome_sprites, texture_id: 10, start: 0, end: 1 },
			PrimitiveBatch{ kind: .quads, start: 1, end: 2 },
			PrimitiveBatch{ kind: .native_views },
			PrimitiveBatch{ kind: .surfaces },
		]
	}
	assert renderer.draw(&scene)
	viewports := matching_calls('viewport')
	assert viewports[0].a == 7 && viewports[0].b == 3 && viewports[0].low == 0 && viewports[0].high == 1
	assert viewports[1].low == f32(1) / 3 && viewports[1].high == viewports[1].low
	draws := matching_calls('draw')
	assert draws.len == 4 && draws[0].a == 0 && draws[0].b == 2
	cached_id := renderer.cores[0].res.atlas_texture_bind_groups[10].bind_group.id()
	renderer.cores[0].prepare_texture_bind_groups(&scene)
	assert renderer.cores[0].res.atlas_texture_bind_groups[10].bind_group.id() == cached_id
	wgpu_mock.atlas_generations[10] = 2
	renderer.cores[0].prepare_texture_bind_groups(&scene)
	assert renderer.cores[0].res.atlas_texture_bind_groups[10].bind_group.id() != cached_id
	wgpu_mock.atlas_generations.delete(10)
	wgpu_mock.calls.clear()
	assert renderer.draw(&scene)
	assert matching_calls('draw').len == 3
	assert matching_calls('present').len == 1
	assert matching_calls('end').len == 1
}

fn test_surface_state_drop_order_errors_and_recovery() {
	reset_mock()
	host := new_host(RecordingApi{})
	slot := GpuContext{ slot: adopt_resource(host.clone(), .context_slot, allocate()) }
	mut renderer := new_renderer(slot, 1, SurfaceOptions{ size: Size{ width: 50, height: 60 } }, none) or { panic(err) }
	atlas_id := renderer.atlas.id()
	renderer.set_subpixel_layout(true)
	frame_id := allocate()
	wgpu_mock.frames << FrameSnapshot{ status: .suboptimal, id: frame_id }
	wgpu_mock.calls.clear()
	assert !renderer.draw(&Scene{})
	assert wgpu_mock.calls[0].name == 'release' && wgpu_mock.calls[0].id == frame_id
	assert wgpu_mock.calls[1].name == 'configure'
	core_device := renderer.cores[0].res.device.id()
	renderer.unconfigure_surface()
	assert renderer.state == .unconfigured && wgpu_mock.refs[core_device] > 0
	assert !renderer.draw(&Scene{})
	renderer.update_drawable_size(Size{ width: 100, height: 90 })
	context := renderer.context[0].current() or { panic('missing shared context') }
	renderer.replace_surface(2, SurfaceOptions{ size: Size{ width: 20000, height: 0 }, preferred_present_mode: .immediate }, &context.instance) or { panic(err) }
	assert renderer.viewport_size() == Size{ width: 20000, height: 1 }
	assert renderer.surface_config.present_mode == .immediate
	wgpu_mock.error_count = 6
	for _ in 0 .. 5 { renderer.draw(&Scene{}) }
	assert !renderer.draw(&Scene{}) && wgpu_mock.atlas_clears == 1
	assert renderer.needs_redraw() && !renderer.needs_redraw()
	wgpu_mock.lost = true
	renderer.recover(3) or { panic(err) }
	assert renderer.state == .ready && renderer.is_bgr && renderer.cores[0].is_bgr
	assert renderer.atlas.id() == atlas_id && matching_calls('sleep').len == 1
	assert matching_calls('new_context').last().a == 1
	renderer.destroy()
	assert renderer.state == .released && renderer.gpu_specs() == none
	renderer.update_drawable_size(Size{ width: 12, height: 8 })
	assert renderer.viewport_size() == Size{ width: 12, height: 8 }
}

fn test_headless_readback_padding_bgra_reuse_and_error_propagation() {
	reset_mock()
	host := new_host(RecordingApi{})
	mut renderer := new_headless_renderer(&host) or { panic(err) }
	renderer.ensure_render_target(Size{ width: 2, height: 2 }) or { panic(err) }
	original := renderer.render_target[0].texture.id()
	renderer.ensure_render_target(Size{ width: 2, height: 2 }) or { panic(err) }
	assert original == renderer.render_target[0].texture.id()
	wgpu_mock.readback = []u8{len: 512, init: 255}
	for i, byte in [u8(1), 2, 3, 4, 5, 6, 7, 8] {
		wgpu_mock.readback[i] = byte
		wgpu_mock.readback[256 + i] = byte + 8
	}
	image := renderer.read_image() or { panic(err) }
	assert image.width == 2 && image.height == 2
	assert image.pixels == [u8(3), 2, 1, 4, 7, 6, 5, 8, 11, 10, 9, 12, 15, 14, 13, 16]
	copies := matching_calls('copy')
	assert copies[0].a == 2 && copies[0].b == 2 && copies[0].c == 256
	assert matching_calls('unmap').len == 1
	mut invalid_target := false
	renderer.ensure_render_target(Size{ width: 0, height: 5 }) or { invalid_target = true }
	assert invalid_target
	if _ := readback_layout(0xffffffff, 1, ~u64(0)) {
		assert false
	} else {
		assert err.msg().contains('row size overflowed')
	}
	if _ := readback_layout(1, 2, 100) {
		assert false
	} else {
		assert err.msg().contains('exceeds maximum')
	}
	wgpu_mock.poll_error = true
	if _ := renderer.read_image() {
		assert false
	} else {
		assert err.msg().contains('Failed to wait')
	}
	wgpu_mock.poll_error = false
	wgpu_mock.map_error = true
	if _ := renderer.read_image() {
		assert false
	} else {
		assert err.msg().contains('Failed to map')
	}
}

fn test_failed_frame_flushes_staged_queue_writes() {
	reset_mock()
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	mut core := new_renderer_core(&context, new_atlas(&context), rgba8_unorm, .opaque)
	core.instance_data_capacity = 16
	core.max_instance_data_size = 16
	target := adopt_resource(host.clone(), .texture_view, allocate())
	wgpu_mock.calls.clear()
	if _ := core.render_frame(&Scene{}, &target, Size{ width: 1, height: 1 }, [f64(0), 0, 0, 0]!) {
		assert false
	}
	assert matching_calls('write_buffer').len == 1
	submits := matching_calls('submit')
	assert submits.len == 1 && submits[0].id == 0
}

fn release_renderer_scope() (u64, u64) {
	host := new_host(RecordingApi{})
	context := fresh_context(&host)
	surface_id := allocate()
	device_id := context.device.id()
	surface := adopt_resource(host.clone(), .surface, surface_id)
	mut renderer := new_renderer_from_surface(&context, surface, SurfaceOptions{ size: Size{ width: 1, height: 1 } }) or { panic(err) }
	assert renderer.state == .ready
	renderer.draw(&Scene{})
	return surface_id, device_id
}

fn test_final_owners_release_every_native_reference_once() {
	reset_mock()
	surface_id, device_id := release_renderer_scope()
	assert_no_native_refs()
	assert wgpu_mock.closes == 1 && wgpu_mock.api_drops == 1
	assert wgpu_mock.drops.index(surface_id) < wgpu_mock.drops.index(device_id)
}
