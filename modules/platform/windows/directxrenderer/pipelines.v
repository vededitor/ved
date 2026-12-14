// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

fn new_pipeline(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, label string, module_id ShaderModule, stride u64, capacity u64, blend arc.Arc[directxrenderer.NativeHandle]) !PipelineState {
	vertex_bytes := new_shader_bytes(backend, module_id, .vertex)!
	defer { drop_owned(vertex_bytes) }
	vertex := create_vertex_shader(backend, device, vertex_bytes.as_bytes())!
	fragment_bytes := new_shader_bytes(backend, module_id, .fragment)!
	defer { drop_owned(fragment_bytes) }
	fragment := create_fragment_shader(backend, device, fragment_bytes.as_bytes())!
	instances := new_structured_buffer(backend, device, label, stride, capacity)!
	depth := create_depth_stencil_state(backend, device, .zero)!
	return PipelineState{ vertex: vertex, fragment: fragment, instances: instances, blend: blend, depth: depth }
}

fn new_opaque_pipeline(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !OpaqueQuadPipeline {
	vertex_bytes := new_shader_bytes(backend, .opaque_quad, .vertex)!
	defer { drop_owned(vertex_bytes) }
	vertex := create_vertex_shader(backend, device, vertex_bytes.as_bytes())!
	fragment_bytes := new_shader_bytes(backend, .opaque_quad, .fragment)!
	defer { drop_owned(fragment_bytes) }
	fragment := create_fragment_shader(backend, device, fragment_bytes.as_bytes())!
	blend := create_opaque_blend_state(backend, device)!
	depth := create_depth_stencil_state(backend, device, .all)!
	return OpaqueQuadPipeline{ vertex: vertex, fragment: fragment, blend: blend, depth: depth }
}

fn new_pipelines(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !RenderPipelines {
	shadow := new_pipeline(backend, device, 'shadow_pipeline', .shadow, 112, 4, create_blend_state(backend, device)!)!
	quad := new_pipeline(backend, device, 'quad_pipeline', .quad, 160, 64, create_blend_state(backend, device)!)!
	tiles := new_pipeline(backend, device, 'path_tile_pipeline', .path_tile, 56, 64, create_blend_state(backend, device)!)!
	curves := new_structured_buffer(backend, device, 'path_curves', 40, 256)!
	paints := new_structured_buffer(backend, device, 'path_paints', 112, 64)!
	underline := new_pipeline(backend, device, 'underline_pipeline', .underline, 64, 4, create_blend_state(backend, device)!)!
	mono := new_pipeline(backend, device, 'monochrome_sprite_pipeline', .monochrome_sprite, 112, 512, create_blend_state(backend, device)!)!
	subpixel := new_pipeline(backend, device, 'subpixel_sprite_pipeline', .subpixel_sprite, 112, 512, create_blend_state_for_subpixel_rendering(backend, device)!)!
	poly := new_pipeline(backend, device, 'polychrome_sprite_pipeline', .polychrome_sprite, 96, 16, create_blend_state(backend, device)!)!
	opaque := new_opaque_pipeline(backend, device)!
	return RenderPipelines{ shadow: shadow, quad: quad, path_tiles: tiles, path_curves: curves, path_paints: paints, underline: underline, monochrome: mono, subpixel: subpixel, polychrome: poly, opaque: opaque }
}

fn (mut pipeline PipelineState) update_buffer(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, context &NativeHandle, data &InstanceArray) ! {
	pipeline.instances.write(backend, device, context, data)!
}

fn (pipeline &PipelineState) ensure_range(first u32, count u32) ! {
	if u64(first) + u64(count) > pipeline.instances.capacity {
		return error('DirectX instance range exceeds the ' + pipeline.instances.label + ' buffer')
	}
}

fn set_pipeline_state(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, views &[]arc.Arc[directxrenderer.NativeHandle], vertex &NativeHandle, fragment &NativeHandle, blend &NativeHandle, depth &NativeHandle) ! {
	_ := native_call(backend, NativeCall{ op: .vs_shader_resources, target: context.id(), index: 1, ids: optional_binding_ids(views) })!
	_ := native_call(backend, NativeCall{ op: .ps_shader_resources, target: context.id(), index: 1, ids: optional_binding_ids(views) })!
	_ := native_call(backend, NativeCall{ op: .set_topology, target: context.id(), boolean: true })!
	_ := native_call(backend, NativeCall{ op: .set_vertex_shader, target: context.id(), other: vertex.id() })!
	_ := native_call(backend, NativeCall{ op: .set_fragment_shader, target: context.id(), other: fragment.id() })!
	_ := native_call(backend, NativeCall{ op: .set_blend_state, target: context.id(), other: blend.id(), flags: 0xffffffff })!
	_ := native_call(backend, NativeCall{ op: .set_depth_state, target: context.id(), other: depth.id(), index: 0 })!
}

fn (pipeline &PipelineState) draw_range(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, batch_buffer u64, first u32, count u32) ! {
	pipeline.ensure_range(first, count)!
	update_batch_start(backend, context, batch_buffer, first)!
	set_pipeline_state(backend, context, &pipeline.instances.view, pipeline.vertex.get(), pipeline.fragment.get(), pipeline.blend.get(), pipeline.depth.get())!
	_ := native_call(backend, NativeCall{ op: .draw_instanced, target: context.id(), first: 0, count: u64(count), index: 4 })!
}

fn (pipeline &PipelineState) draw_range_with_texture(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, texture &[]arc.Arc[directxrenderer.NativeHandle], batch_buffer u64, sampler &[]arc.Arc[directxrenderer.NativeHandle], first u32, count u32) ! {
	pipeline.ensure_range(first, count)!
	update_batch_start(backend, context, batch_buffer, first)!
	set_pipeline_state(backend, context, &pipeline.instances.view, pipeline.vertex.get(), pipeline.fragment.get(), pipeline.blend.get(), pipeline.depth.get())!
	_ := native_call(backend, NativeCall{ op: .ps_samplers, target: context.id(), index: 0, ids: optional_binding_ids(sampler) })!
	_ := native_call(backend, NativeCall{ op: .vs_shader_resources, target: context.id(), index: 0, ids: ids(texture) })!
	_ := native_call(backend, NativeCall{ op: .ps_shader_resources, target: context.id(), index: 0, ids: ids(texture) })!
	_ := native_call(backend, NativeCall{ op: .draw_instanced, target: context.id(), first: 0, count: u64(count), index: 4 })!
}

fn (pipeline &OpaqueQuadPipeline) draw(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, quads &PipelineState, batch_buffer u64, count u32) ! {
	if count == 0 { return }
	quads.ensure_range(0, count)!
	update_batch_start(backend, context, batch_buffer, count - 1)!
	set_pipeline_state(backend, context, &quads.instances.view, pipeline.vertex.get(), pipeline.fragment.get(), pipeline.blend.get(), pipeline.depth.get())!
	_ := native_call(backend, NativeCall{ op: .draw_instanced, target: context.id(), first: 0, count: u64(count), index: 4 })!
}
